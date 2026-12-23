import 'dart:convert';
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../data/app_database.dart';

enum MemoryCategory {
  preference('preference', '饮食偏好'),
  habit('habit', '生活习惯'),
  healthNote('health_note', '健康备注'),
  goalContext('goal_context', '目标背景');

  const MemoryCategory(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static MemoryCategory? fromDb(String? v) => values
      .where((category) => category.dbValue == v || category.label == v)
      .firstOrNull;
}

/// 记忆层级：长期稳定特质 vs 带时间衰减的近期情景状态。
enum MemoryTier {
  longTerm('long_term', '长期特质'),
  episodic('episodic', '近期情景');

  const MemoryTier(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static MemoryTier? fromDb(String? v) =>
      values.where((t) => t.dbValue == v || t.label == v).firstOrNull;
}

class MemoryItem {
  const MemoryItem({
    required this.id,
    required this.category,
    required this.content,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
    this.tier = MemoryTier.longTerm,
    this.importance = 2,
    this.expiresAt,
  });

  final int id;
  final MemoryCategory category;
  final String content;
  final String source;
  final DateTime createdAt;
  final DateTime updatedAt;
  final MemoryTier tier;

  /// 重要度 1（低）– 3（高，如过敏、核心忌口）。
  final int importance;

  /// 近期情景记忆的到期时间；长期特质为 null。
  final DateTime? expiresAt;

  /// 线性时间新鲜度衰减公式（答辩可现场代入验算）：
  /// - 长期特质恒为 `w = 1.0`；
  /// - 近期情景 `w = max(0, 1 - elapsed / ttl)`，到期后返回 `0.0` 自动跳过。
  double freshnessWeight(DateTime now) {
    if (tier == MemoryTier.longTerm || expiresAt == null) return 1.0;
    final totalMs = expiresAt!.difference(updatedAt).inMilliseconds;
    if (totalMs <= 0) return now.isBefore(expiresAt!) ? 1.0 : 0.0;
    final elapsedMs = now.difference(updatedAt).inMilliseconds;
    if (elapsedMs <= 0) return 1.0;
    final ratio = elapsedMs / totalMs;
    return math.max(0.0, 1.0 - ratio);
  }

  bool isExpired(DateTime now) => freshnessWeight(now) <= 0;

  /// 剩余有效天数（向上取整），供 UI 展示“还剩 X 天”。
  int? remainingDays(DateTime now) {
    if (expiresAt == null) return null;
    final diff = expiresAt!.difference(now);
    if (diff.inMilliseconds <= 0) return 0;
    return (diff.inHours / 24).ceil().clamp(1, 365);
  }

  factory MemoryItem._fromRow(
    Map<String, Object?> row,
    Map<String, dynamic>? meta,
  ) {
    final tier =
        MemoryTier.fromDb(meta?['tier'] as String?) ?? MemoryTier.longTerm;
    final rawImp = (meta?['importance'] as num?)?.toInt() ?? 2;
    final importance = rawImp.clamp(1, 3);
    final expMs = (meta?['expires_at_ms'] as num?)?.toInt();
    return MemoryItem(
      id: row['id'] as int,
      category: MemoryCategory.fromDb(row['category'] as String)!,
      content: row['content'] as String,
      source: row['source'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at_ms'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at_ms'] as int),
      tier: tier,
      importance: importance,
      expiresAt: expMs == null ? null : DateTime.fromMillisecondsSinceEpoch(expMs),
    );
  }
}

abstract final class MemoryLimits {
  static const maxContentLength = 120;
  static const defaultEpisodicTtlDays = 7;
  static const maxEpisodicTtlDays = 30;

  static String validateContent(Object? value) {
    final content = value is String ? value.trim() : '';
    if (content.isEmpty || content.runes.length > maxContentLength) {
      throw ArgumentError('记忆内容应为 1–$maxContentLength 字');
    }
    return content;
  }
}

/// 长期记忆与近期情景记忆仓储。
///
/// 主表复用既有 SQLite v9 的 `memory_items`，层级/重要度/过期时间等扩展元数据
/// 保存在 `kv` 表的 `memory_meta_v1` 中，零表结构变更、100% 兼容手机旧记录。
class MemoryRepository {
  const MemoryRepository();

  static const _active = "status = 'active'";
  static const _newestFirst = 'updated_at_ms DESC, id DESC';
  static const _metaKvKey = 'memory_meta_v1';

  Future<Map<String, dynamic>> _loadMetaMap(DatabaseExecutor db) async {
    final rows = await db.query(
      'kv',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [_metaKvKey],
      limit: 1,
    );
    if (rows.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(rows.single['value'] as String);
      if (decoded is Map<String, dynamic>) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> _saveMetaMap(
    DatabaseExecutor db,
    Map<String, dynamic> map,
  ) async {
    await db.insert('kv', {
      'key': _metaKvKey,
      'value': jsonEncode(map),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Map<String, dynamic>? _metaFor(Map<String, dynamic> map, int id) {
    final entry = map['$id'];
    return entry is Map<String, dynamic> ? entry : null;
  }

  Future<List<MemoryItem>> listActive({
    MemoryCategory? category,
    bool includeExpired = false,
    DateTime? now,
    int limit = 50,
  }) async {
    final db = await AppDatabase.instance.database;
    final metaMap = await _loadMetaMap(db);
    final rows = await db.query(
      'memory_items',
      where: category == null ? _active : '$_active AND category = ?',
      whereArgs: category == null ? null : [category.dbValue],
      orderBy: _newestFirst,
      limit: limit,
    );
    final current = now ?? DateTime.now();
    final items = [
      for (final row in rows)
        MemoryItem._fromRow(row, _metaFor(metaMap, row['id'] as int)),
    ];
    if (includeExpired) return items;
    return items.where((m) => !m.isExpired(current)).toList();
  }

  Future<MemoryItem?> byId(int id) async {
    final db = await AppDatabase.instance.database;
    final metaMap = await _loadMetaMap(db);
    final rows = await db.query(
      'memory_items',
      where: '$_active AND id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty
        ? null
        : MemoryItem._fromRow(rows.single, _metaFor(metaMap, id));
  }

  Future<Map<int, MemoryItem>> byIds(Iterable<int> ids) async {
    final unique = ids.toSet().toList();
    if (unique.isEmpty) return const {};
    final db = await AppDatabase.instance.database;
    final metaMap = await _loadMetaMap(db);
    final rows = await db.query(
      'memory_items',
      where: '$_active AND id IN (${List.filled(unique.length, '?').join(',')})',
      whereArgs: unique,
    );
    return {
      for (final row in rows)
        row['id'] as int: MemoryItem._fromRow(
          row,
          _metaFor(metaMap, row['id'] as int),
        ),
    };
  }

  Future<MemoryItem> add({
    required MemoryCategory category,
    required String content,
    String source = 'chat',
    MemoryTier tier = MemoryTier.longTerm,
    int importance = 2,
    int? ttlDays,
  }) async {
    final cleanContent = MemoryLimits.validateContent(content);
    final safeImportance = importance.clamp(1, 3);
    final db = await AppDatabase.instance.database;
    return db.transaction((txn) async {
      final nowDt = DateTime.now();
      final now = nowDt.millisecondsSinceEpoch;
      final effectiveTtl = tier == MemoryTier.episodic
          ? (ttlDays ?? MemoryLimits.defaultEpisodicTtlDays).clamp(
              1,
              MemoryLimits.maxEpisodicTtlDays,
            )
          : null;
      final expiresAtMs = effectiveTtl == null
          ? null
          : nowDt.add(Duration(days: effectiveTtl)).millisecondsSinceEpoch;
      final metaEntry = <String, dynamic>{
        'tier': tier.dbValue,
        'importance': safeImportance,
        'expires_at_ms': ?expiresAtMs,
      };
      final metaMap = await _loadMetaMap(txn);

      final matches = await txn.query(
        'memory_items',
        where: '$_active AND content = ?',
        whereArgs: [cleanContent],
        orderBy: _newestFirst,
        limit: 1,
      );
      if (matches.isNotEmpty) {
        final row = matches.single;
        final id = row['id'] as int;
        await txn.update(
          'memory_items',
          {'category': category.dbValue, 'updated_at_ms': now},
          where: 'id = ?',
          whereArgs: [id],
        );
        metaMap['$id'] = metaEntry;
        await _saveMetaMap(txn, metaMap);
        return MemoryItem._fromRow(
          {...row, 'category': category.dbValue, 'updated_at_ms': now},
          metaEntry,
        );
      }

      final row = {
        'category': category.dbValue,
        'content': cleanContent,
        'source': source,
        'status': 'active',
        'created_at_ms': now,
        'updated_at_ms': now,
      };
      final id = await txn.insert('memory_items', row);
      metaMap['$id'] = metaEntry;
      await _saveMetaMap(txn, metaMap);
      return MemoryItem._fromRow({...row, 'id': id}, metaEntry);
    });
  }

  Future<void> update(
    int id, {
    MemoryCategory? category,
    required String content,
    MemoryTier? tier,
    int? importance,
    int? ttlDays,
  }) async {
    final cleanContent = MemoryLimits.validateContent(content);
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final nowDt = DateTime.now();
      final now = nowDt.millisecondsSinceEpoch;
      final updated = await txn.update(
        'memory_items',
        {
          if (category != null) 'category': category.dbValue,
          'content': cleanContent,
          'updated_at_ms': now,
        },
        where: '$_active AND id = ?',
        whereArgs: [id],
      );
      if (updated == 0) throw ArgumentError('找不到这条有效记忆');

      if (tier != null || importance != null || ttlDays != null) {
        final metaMap = await _loadMetaMap(txn);
        final prev = _metaFor(metaMap, id) ?? <String, dynamic>{};
        final nextTier =
            tier ?? MemoryTier.fromDb(prev['tier'] as String?) ?? MemoryTier.longTerm;
        final nextImp =
            (importance ?? (prev['importance'] as num?)?.toInt() ?? 2).clamp(1, 3);
        int? nextExpMs;
        if (nextTier == MemoryTier.episodic) {
          if (ttlDays != null) {
            final safeTtl = ttlDays.clamp(1, MemoryLimits.maxEpisodicTtlDays);
            nextExpMs = nowDt.add(Duration(days: safeTtl)).millisecondsSinceEpoch;
          } else {
            nextExpMs = (prev['expires_at_ms'] as num?)?.toInt() ??
                nowDt
                    .add(const Duration(days: MemoryLimits.defaultEpisodicTtlDays))
                    .millisecondsSinceEpoch;
          }
        }
        metaMap['$id'] = {
          'tier': nextTier.dbValue,
          'importance': nextImp,
          'expires_at_ms': ?nextExpMs,
        };
        await _saveMetaMap(txn, metaMap);
      }
    });
  }

  Future<void> delete(int id) => _setStatus(id, from: 'active', to: 'archived');

  Future<void> restore(int id) =>
      _setStatus(id, from: 'archived', to: 'active');

  Future<void> _setStatus(
    int id, {
    required String from,
    required String to,
  }) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'memory_items',
      {'status': to, 'updated_at_ms': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ? AND status = ?',
      whereArgs: [id, from],
    );
  }
}
