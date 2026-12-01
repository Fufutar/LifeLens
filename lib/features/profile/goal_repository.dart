import '../../data/app_database.dart';

enum GoalType {
  lose('减重', '慢慢降低体重'),
  fat('控制体脂', '体重不一定降，减脂为主'),
  maintain('保持', '维持现在的状态'),
  gain('增肌', '增加肌肉和力量');

  const GoalType(this.label, this.detail);
  final String label;
  final String detail;
}

/// 用户没设置时的饮水参考值。界面上会标“默认”，不冒充用户自己的目标。
const fallbackWaterGoalMl = 2000;

class Goals {
  const Goals({this.type, this.targetWeightG, this.waterMl});

  final GoalType? type;
  final int? targetWeightG;
  final int? waterMl;

  static const empty = Goals();

  int get waterOrDefault => waterMl ?? fallbackWaterGoalMl;
  bool get waterIsDefault => waterMl == null;
}

class GoalChange {
  const GoalChange({
    required this.key,
    required this.valueInt,
    required this.valueText,
    required this.at,
  });

  final String key;
  final int? valueInt;
  final String? valueText;
  final DateTime at;
}

abstract final class GoalLimits {
  static const minWaterMl = 500;
  static const maxWaterMl = 5000;
}

class GoalRepository {
  const GoalRepository();

  static const _type = 'type';
  static const _weight = 'target_weight_g';
  static const _water = 'water_ml';

  /// 每个目标取最新一行；值为 null 的行表示用户清除了这个目标。
  Future<Goals> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT g.goal_key, g.value_int, g.value_text FROM goals g
      WHERE g.id = (
        SELECT id FROM goals WHERE goal_key = g.goal_key
        ORDER BY effective_at_ms DESC, id DESC LIMIT 1
      )
    ''');
    GoalType? type;
    int? weight;
    int? water;
    for (final row in rows) {
      switch (row['goal_key']) {
        case _type:
          type = GoalType.values
              .where((e) => e.name == row['value_text'])
              .firstOrNull;
        case _weight:
          weight = row['value_int'] as int?;
        case _water:
          water = row['value_int'] as int?;
      }
    }
    return Goals(type: type, targetWeightG: weight, waterMl: water);
  }

  /// 只写入真正变化的目标，避免历史里堆满重复行。
  Future<void> save(Goals next, {DateTime? now}) async {
    final w = next.waterMl;
    if (w != null && (w < GoalLimits.minWaterMl || w > GoalLimits.maxWaterMl)) {
      throw ArgumentError.value(w, 'waterMl', '饮水目标应在 500–5000 毫升');
    }
    final current = await load();
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      Future<void> put(String key, {int? i, String? t}) => txn.insert('goals', {
        'goal_key': key,
        'value_int': i,
        'value_text': t,
        'effective_at_ms': at,
      });
      if (next.type != current.type) await put(_type, t: next.type?.name);
      if (next.targetWeightG != current.targetWeightG) {
        await put(_weight, i: next.targetWeightG);
      }
      if (next.waterMl != current.waterMl) await put(_water, i: next.waterMl);
    });
  }

  Future<List<GoalChange>> history({int limit = 30}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'goals',
      orderBy: 'effective_at_ms DESC, id DESC',
      limit: limit,
    );
    return rows
        .map(
          (r) => GoalChange(
            key: r['goal_key'] as String,
            valueInt: r['value_int'] as int?,
            valueText: r['value_text'] as String?,
            at: DateTime.fromMillisecondsSinceEpoch(
              r['effective_at_ms'] as int,
            ),
          ),
        )
        .toList();
  }

  /// 历史列表里的一行文字，例如“饮水目标 → 2500 ml”
  static String describe(GoalChange c) {
    switch (c.key) {
      case _type:
        final t = GoalType.values
            .where((e) => e.name == c.valueText)
            .firstOrNull;
        return '目标类型 → ${t?.label ?? '未设置'}';
      case _weight:
        final g = c.valueInt;
        return '目标体重 → ${g == null ? '未设置' : '${(g / 1000).toStringAsFixed(1)} kg'}';
      case _water:
        return '饮水目标 → ${c.valueInt == null ? '默认' : '${c.valueInt} ml'}';
      default:
        return c.key;
    }
  }
}

/// BMI 只用于给出温和提醒，不做判断或诊断。
double? bmi(int? weightG, int? heightMm) {
  if (weightG == null || heightMm == null || heightMm == 0) return null;
  final m = heightMm / 1000;
  return weightG / 1000 / (m * m);
}
