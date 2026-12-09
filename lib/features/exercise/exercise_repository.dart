import 'package:flutter/material.dart' show IconData, Icons;

import '../../data/app_database.dart';

enum Intensity {
  easy('轻松', '能正常说话'),
  medium('适中', '能说话但有点喘'),
  hard('吃力', '说不了完整的句子');

  const Intensity(this.label, this.detail);
  final String label;
  final String detail;
}

/// 常见运动及其 MET 值。数值取自 Compendium of Physical Activities 的近似档位，
/// 按强度给三档。只用于估算，界面上必须标“估算”。
enum ExerciseType {
  walk('步行', Icons.directions_walk_rounded, [2.8, 3.5, 5.0]),
  run('跑步', Icons.directions_run_rounded, [7.0, 9.0, 11.5]),
  cycle('骑行', Icons.directions_bike_rounded, [4.0, 6.8, 10.0]),
  swim('游泳', Icons.pool_rounded, [5.0, 7.0, 9.8]),
  strength('力量训练', Icons.fitness_center_rounded, [3.5, 5.0, 6.0]),
  ball('球类', Icons.sports_basketball_rounded, [4.5, 6.5, 8.0]),
  yoga('瑜伽 / 拉伸', Icons.self_improvement_rounded, [2.3, 2.8, 4.0]),
  rope('跳绳', Icons.sports_gymnastics_rounded, [8.8, 11.0, 12.3]),
  other('其他', Icons.sports_rounded, [3.0, 5.0, 7.0]);

  const ExerciseType(this.label, this.icon, this.mets);
  final String label;
  final IconData icon;
  final List<double> mets;

  double met(Intensity i) => mets[i.index];
}

class ExerciseRecord {
  const ExerciseRecord({
    required this.id,
    required this.type,
    required this.minutes,
    required this.intensity,
    required this.startedAt,
    this.kcal,
    this.note,
    this.customId,
    this.customName,
    this.kcalManual = false,
  });

  final int id;
  final ExerciseType type;
  final int minutes;
  final Intensity intensity;
  final DateTime startedAt;

  /// 保存时按当时体重算好；没有体重记录时为 null，不拿默认体重凑数。
  final int? kcal;
  final String? note;

  /// 用的是自定义运动时非空；customName 由查询时关联出来
  final int? customId;
  final String? customName;

  /// 热量是用户手填的（不是公式或自定义运动算出来的）
  final bool kcalManual;

  /// “其他”类型有备注时用备注当名字
  String get title {
    if (customName != null) return customName!;
    if (type == ExerciseType.other && (note?.isNotEmpty ?? false)) return note!;
    return type.label;
  }
}

enum KcalMode {
  perMinute('per_minute', '按分钟', '每分钟'),
  perSession('per_session', '按次', '每次');

  const KcalMode(this.db, this.label, this.unitLabel);
  final String db;
  final String label;
  final String unitLabel;
}

/// 用户自己保存的运动，例如“羽毛球双打 6 kcal/分钟”“公司健身课 300 kcal/次”。
class CustomExercise {
  const CustomExercise({
    required this.id,
    required this.name,
    required this.mode,
    required this.value,
  });

  final int id;
  final String name;
  final KcalMode mode;
  final double value;

  int kcalFor(int minutes) =>
      mode == KcalMode.perMinute ? (value * minutes).round() : value.round();

  String get rateLabel {
    final v = value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1);
    return '$v kcal/${mode == KcalMode.perMinute ? '分钟' : '次'}';
  }
}

abstract final class ExerciseLimits {
  static const minMinutes = 1;
  static const maxMinutes = 600;
  static const maxKcal = 5000;
  static const maxKcalPerMinute = 30.0;
}

/// 估算消耗：MET × 体重(kg) × 小时。返回整数千卡。
int? estimateKcal(ExerciseType type, Intensity i, int minutes, int? weightG) {
  if (weightG == null) return null;
  return (type.met(i) * weightG / 1000 * minutes / 60).round();
}

String formatMinutes(int m) {
  if (m < 60) return '$m 分钟';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '$h 小时' : '$h 小时 $r 分';
}

class ExerciseRepository {
  const ExerciseRepository();

  Future<int> add({
    required ExerciseType type,
    required int minutes,
    required Intensity intensity,
    required DateTime startedAt,
    int? kcal,
    String? note,
    int? customId,
    bool kcalManual = false,
  }) async {
    _check(minutes, kcal);
    final db = await AppDatabase.instance.database;
    return db.insert('exercise_records', {
      'type': type.name,
      'minutes': minutes,
      'intensity': intensity.name,
      'started_at_ms': startedAt.millisecondsSinceEpoch,
      'kcal': kcal,
      'note': _clean(note),
      'custom_id': customId,
      'kcal_manual': kcalManual ? 1 : 0,
    });
  }

  Future<void> update(
    int id, {
    required ExerciseType type,
    required int minutes,
    required Intensity intensity,
    required DateTime startedAt,
    int? kcal,
    String? note,
    int? customId,
    bool kcalManual = false,
  }) async {
    _check(minutes, kcal);
    final db = await AppDatabase.instance.database;
    await db.update(
      'exercise_records',
      {
        'type': type.name,
        'minutes': minutes,
        'intensity': intensity.name,
        'started_at_ms': startedAt.millisecondsSinceEpoch,
        'kcal': kcal,
        'note': _clean(note),
        'custom_id': customId,
        'kcal_manual': kcalManual ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('exercise_records', where: 'id = ?', whereArgs: [id]);
  }

  Future<ExerciseRecord?> byId(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('$_select WHERE r.id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  static const _select = '''
    SELECT r.*, c.name AS custom_name FROM exercise_records r
    LEFT JOIN custom_exercises c ON c.id = r.custom_id
  ''';

  Future<List<ExerciseRecord>> recent({int limit = 50}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery(
      '$_select ORDER BY r.started_at_ms DESC, r.id DESC LIMIT ?',
      [limit],
    );
    return rows.map(_fromRow).toList();
  }

  /// [start, end) 之间开始的运动，趋势页用
  Future<List<ExerciseRecord>> between(DateTime start, DateTime end) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery(
      '$_select WHERE r.started_at_ms >= ? AND r.started_at_ms < ?',
      [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
    );
    return rows.map(_fromRow).toList();
  }

  Future<List<ExerciseRecord>> forDay(DateTime day) async {
    final db = await AppDatabase.instance.database;
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final rows = await db.rawQuery(
      '$_select WHERE r.started_at_ms >= ? AND r.started_at_ms < ? '
      'ORDER BY r.started_at_ms DESC, r.id DESC',
      [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
    );
    return rows.map(_fromRow).toList();
  }

  static void _check(int minutes, int? kcal) {
    if (minutes < ExerciseLimits.minMinutes ||
        minutes > ExerciseLimits.maxMinutes) {
      throw ArgumentError.value(minutes, 'minutes', '时长应在 1–600 分钟');
    }
    if (kcal != null && (kcal < 0 || kcal > ExerciseLimits.maxKcal)) {
      throw ArgumentError.value(kcal, 'kcal', '消耗应在 0–5000 kcal');
    }
  }

  // ---- 自定义运动 ----

  Future<List<CustomExercise>> customs() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'custom_exercises',
      where: 'archived = 0',
      orderBy: 'created_at_ms DESC, id DESC',
    );
    return rows
        .map(
          (r) => CustomExercise(
            id: r['id'] as int,
            name: r['name'] as String,
            mode: r['kcal_mode'] == KcalMode.perSession.db
                ? KcalMode.perSession
                : KcalMode.perMinute,
            value: (r['kcal_value'] as num).toDouble(),
          ),
        )
        .toList();
  }

  Future<CustomExercise?> customById(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'custom_exercises',
      where: 'id = ? AND archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return CustomExercise(
      id: r['id'] as int,
      name: r['name'] as String,
      mode: r['kcal_mode'] == KcalMode.perSession.db
          ? KcalMode.perSession
          : KcalMode.perMinute,
      value: (r['kcal_value'] as num).toDouble(),
    );
  }

  Future<int> addCustom(String name, KcalMode mode, double value) async {
    final n = name.trim();
    if (n.isEmpty || n.length > 20) {
      throw ArgumentError.value(name, 'name', '名称 1–20 个字');
    }
    final max = mode == KcalMode.perMinute
        ? ExerciseLimits.maxKcalPerMinute
        : ExerciseLimits.maxKcal.toDouble();
    if (!value.isFinite || value <= 0 || value > max) {
      throw ArgumentError.value(value, 'value', '热量超出合理范围');
    }
    final db = await AppDatabase.instance.database;
    return db.insert('custom_exercises', {
      'name': n,
      'kcal_mode': mode.db,
      'kcal_value': value,
      'created_at_ms': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 不真正删除：旧记录还要显示它的名字。只是不再出现在选择列表里。
  Future<void> archiveCustom(int id) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'custom_exercises',
      {'archived': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> restoreCustom(int id) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'custom_exercises',
      {'archived': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static String? _clean(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }

  static ExerciseRecord _fromRow(Map<String, Object?> r) => ExerciseRecord(
    id: r['id'] as int,
    type:
        ExerciseType.values.where((e) => e.name == r['type']).firstOrNull ??
        ExerciseType.other,
    minutes: r['minutes'] as int,
    intensity:
        Intensity.values.where((e) => e.name == r['intensity']).firstOrNull ??
        Intensity.medium,
    startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at_ms'] as int),
    kcal: r['kcal'] as int?,
    note: r['note'] as String?,
    customId: r['custom_id'] as int?,
    customName: r['custom_name'] as String?,
    kcalManual: (r['kcal_manual'] as int? ?? 0) == 1,
  );
}
