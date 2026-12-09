import 'package:flutter/material.dart' show TimeOfDay;

import '../../data/app_database.dart';
import '../../ui/tokens.dart';

class SleepRecord {
  const SleepRecord({
    required this.id,
    required this.bedAt,
    required this.wakeAt,
  });

  final int id;
  final DateTime bedAt;
  final DateTime wakeAt;

  Duration get duration => wakeAt.difference(bedAt);

  /// 一段睡眠算在“醒来那天”，和大多数人说“昨晚睡了几小时”的习惯一致。
  DateTime get day => DateTime(wakeAt.year, wakeAt.month, wakeAt.day);
}

/// “7 小时 45 分”“40 分钟”
String formatSleep(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  if (h == 0) return '$m 分钟';
  if (m == 0) return '$h 小时';
  return '$h 小时 $m 分';
}

abstract final class SleepLimits {
  static const minDuration = Duration(minutes: 10);
  static const maxDuration = Duration(hours: 20);
}

class SleepRepository {
  const SleepRepository();

  /// 用户只选“哪天醒来 + 入睡时刻 + 起床时刻”。
  /// 入睡时刻不早于起床时刻时，说明是前一天晚上睡的（跨过了午夜）。
  static ({DateTime bed, DateTime wake}) resolve(
    DateTime wakeDay,
    TimeOfDay bed,
    TimeOfDay wake,
  ) {
    final y = wakeDay.year, mo = wakeDay.month, d = wakeDay.day;
    final wakeAt = DateTime(y, mo, d, wake.hour, wake.minute);
    var bedAt = DateTime(y, mo, d, bed.hour, bed.minute);
    if (!bedAt.isBefore(wakeAt)) {
      bedAt = DateTime(y, mo, d - 1, bed.hour, bed.minute);
    }
    return (bed: bedAt, wake: wakeAt);
  }

  /// 不依赖数据库的校验，返回给用户看的提示，或 null 表示没问题。
  static String? validate(DateTime bed, DateTime wake, {DateTime? now}) {
    final d = wake.difference(bed);
    if (d <= Duration.zero) return '起床时间要晚于入睡时间';
    if (d < SleepLimits.minDuration) return '不到 10 分钟，检查一下时间';
    if (d > SleepLimits.maxDuration) return '超过 20 小时，检查一下时间';
    final n = now ?? DateTime.now();
    if (wake.isAfter(n.add(const Duration(minutes: 5)))) return '起床时间还没到';
    return null;
  }

  /// 和已有记录时间重叠时返回提示。编辑时用 excludeId 排除自己。
  Future<String?> conflict(
    DateTime bed,
    DateTime wake, {
    int excludeId = -1,
  }) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'sleep_records',
      where: 'bed_at_ms < ? AND wake_at_ms > ? AND id != ?',
      whereArgs: [
        wake.millisecondsSinceEpoch,
        bed.millisecondsSinceEpoch,
        excludeId,
      ],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final other = _fromRow(rows.first);
    return '和 ${relativeDay(other.wakeAt)} ${hhmm(other.bedAt)}–${hhmm(other.wakeAt)} 那段重叠了';
  }

  Future<int> add(DateTime bed, DateTime wake) async {
    _check(bed, wake);
    final db = await AppDatabase.instance.database;
    return db.insert('sleep_records', {
      'bed_at_ms': bed.millisecondsSinceEpoch,
      'wake_at_ms': wake.millisecondsSinceEpoch,
    });
  }

  Future<void> update(int id, DateTime bed, DateTime wake) async {
    _check(bed, wake);
    final db = await AppDatabase.instance.database;
    await db.update(
      'sleep_records',
      {
        'bed_at_ms': bed.millisecondsSinceEpoch,
        'wake_at_ms': wake.millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('sleep_records', where: 'id = ?', whereArgs: [id]);
  }

  Future<SleepRecord?> byId(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'sleep_records',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  /// 醒来时间在 [start, end) 之间的睡眠，趋势页用
  Future<List<SleepRecord>> wokeBetween(DateTime start, DateTime end) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'sleep_records',
      where: 'wake_at_ms >= ? AND wake_at_ms < ?',
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
    );
    return rows.map(_fromRow).toList();
  }

  Future<List<SleepRecord>> recent({int limit = 30}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'sleep_records',
      orderBy: 'wake_at_ms DESC, id DESC',
      limit: limit,
    );
    return rows.map(_fromRow).toList();
  }

  /// 写入前的最后一道检查，页面已经校验过，这里防止其他调用方（比如将来的 AI 工具）绕过。
  static void _check(DateTime bed, DateTime wake) {
    final d = wake.difference(bed);
    if (d < SleepLimits.minDuration || d > SleepLimits.maxDuration) {
      throw ArgumentError('睡眠时长应在 10 分钟到 20 小时之间');
    }
  }

  static SleepRecord _fromRow(Map<String, Object?> row) => SleepRecord(
    id: row['id'] as int,
    bedAt: DateTime.fromMillisecondsSinceEpoch(row['bed_at_ms'] as int),
    wakeAt: DateTime.fromMillisecondsSinceEpoch(row['wake_at_ms'] as int),
  );
}

/// 最近 7 天（按醒来那天算）的平均时长；不足 2 条时返回 null，避免一条就叫“平均”。
Duration? weeklyAverage(List<SleepRecord> records, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final from = DateTime(n.year, n.month, n.day - 6);
  final week = records.where((r) => !r.day.isBefore(from)).toList();
  if (week.length < 2) return null;
  final total = week.fold<int>(0, (s, r) => s + r.duration.inMinutes);
  return Duration(minutes: (total / week.length).round());
}
