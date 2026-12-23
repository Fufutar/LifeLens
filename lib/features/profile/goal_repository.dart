import 'dart:convert';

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

abstract final class GoalLimits {
  static const minWaterMl = 500;
  static const maxWaterMl = 5000;
  static const minKcal = 800;
  static const maxKcal = 6000;
  static const minCarbsG = 0;
  static const maxCarbsG = 1000;
  static const minProteinG = 0;
  static const maxProteinG = 500;
  static const minFatG = 0;
  static const maxFatG = 300;
  static const maxPlanPhases = 12;
  static const minPhaseDays = 1;
  static const maxPhaseDays = 90;
}

/// 饮食计划里的一个阶段（例如“碳水渐降第 1 阶段 · 3 天”）。
class DietPlanPhase {
  const DietPlanPhase({
    required this.title,
    required this.days,
    this.kcal,
    this.carbsG,
    this.proteinG,
    this.fatG,
  });

  final String title;
  final int days;
  final int? kcal;
  final int? carbsG;
  final int? proteinG;
  final int? fatG;

  /// 若未单独填热量，但碳蛋脂至少有一项非空，则按 4 / 4 / 9 换算展示。
  int? get resolvedKcal {
    if (kcal != null) return kcal;
    if (carbsG == null && proteinG == null && fatG == null) return null;
    final sum = (carbsG ?? 0) * 4 + (proteinG ?? 0) * 4 + (fatG ?? 0) * 9;
    return sum > 0 ? sum : null;
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'days': days,
    if (kcal != null) 'kcal': kcal,
    if (carbsG != null) 'carbs_g': carbsG,
    if (proteinG != null) 'protein_g': proteinG,
    if (fatG != null) 'fat_g': fatG,
  };

  static DietPlanPhase? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = (raw['title'] ?? '').toString().trim();
    final days = (raw['days'] as num?)?.toInt();
    if (title.isEmpty || days == null || days < 1) return null;
    return DietPlanPhase(
      title: title,
      days: days,
      kcal: (raw['kcal'] as num?)?.toInt(),
      carbsG: (raw['carbs_g'] as num?)?.toInt(),
      proteinG: (raw['protein_g'] as num?)?.toInt(),
      fatG: (raw['fat_g'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DietPlanPhase &&
      other.title == title &&
      other.days == days &&
      other.kcal == kcal &&
      other.carbsG == carbsG &&
      other.proteinG == proteinG &&
      other.fatG == fatG;

  @override
  int get hashCode => Object.hash(title, days, kcal, carbsG, proteinG, fatG);
}

class ActiveDietPhase {
  const ActiveDietPhase({
    required this.plan,
    required this.phase,
    required this.phaseIndex,
    required this.dayInPhase,
    required this.dayInPlan,
    required this.totalDays,
  });

  final DietPlan plan;
  final DietPlanPhase phase;
  final int phaseIndex;
  final int dayInPhase;
  final int dayInPlan;
  final int totalDays;
}

/// 自定义或 AI 协助制定的多阶段饮食计划（如碳水渐降、碳循环、减脂分期）。
class DietPlan {
  const DietPlan({
    required this.name,
    required this.startDate,
    required this.phases,
    this.note,
  });

  final String name;

  /// 开始日期 `YYYY-MM-DD`。
  final String startDate;
  final List<DietPlanPhase> phases;
  final String? note;

  int get totalDays => phases.fold(0, (s, p) => s + p.days);

  DateTime? get parsedStartDate {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(startDate.trim());
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  ActiveDietPhase? phaseFor(DateTime day) {
    final start = parsedStartDate;
    if (start == null || phases.isEmpty) return null;
    final target = DateTime(day.year, day.month, day.day);
    final offset = target.difference(start).inDays;
    if (offset < 0) return null;
    var cursor = 0;
    for (var i = 0; i < phases.length; i++) {
      final p = phases[i];
      if (offset < cursor + p.days) {
        return ActiveDietPhase(
          plan: this,
          phase: p,
          phaseIndex: i,
          dayInPhase: offset - cursor + 1,
          dayInPlan: offset + 1,
          totalDays: totalDays,
        );
      }
      cursor += p.days;
    }
    return null;
  }

  bool isUpcomingOn(DateTime day) {
    final start = parsedStartDate;
    if (start == null) return false;
    final target = DateTime(day.year, day.month, day.day);
    return target.isBefore(start);
  }

  bool isCompletedOn(DateTime day) {
    final start = parsedStartDate;
    if (start == null || phases.isEmpty) return false;
    final target = DateTime(day.year, day.month, day.day);
    return target.difference(start).inDays >= totalDays;
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'start_date': startDate,
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
    'phases': [for (final p in phases) p.toJson()],
  };

  String toJsonString() => jsonEncode(toJson());

  static DietPlan? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = (raw['name'] ?? '').toString().trim();
    final startDate = (raw['start_date'] ?? '').toString().trim();
    final rawPhases = raw['phases'];
    if (name.isEmpty || startDate.isEmpty || rawPhases is! List) return null;
    final phases = <DietPlanPhase>[];
    for (final item in rawPhases) {
      final p = DietPlanPhase.fromJson(item);
      if (p != null) phases.add(p);
    }
    if (phases.isEmpty) return null;
    final note = raw['note']?.toString().trim();
    return DietPlan(
      name: name,
      startDate: startDate,
      phases: phases,
      note: note == null || note.isEmpty ? null : note,
    );
  }

  static DietPlan? tryParseJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  static String formatDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) {
    if (other is! DietPlan ||
        other.name != name ||
        other.startDate != startDate ||
        other.note != note ||
        other.phases.length != phases.length) {
      return false;
    }
    for (var i = 0; i < phases.length; i++) {
      if (other.phases[i] != phases[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(name, startDate, note, Object.hashAll(phases));
}

/// 当日生效的营养目标（优先取进行中的阶段计划，未填字段回退基础目标）。
class EffectiveNutritionTarget {
  const EffectiveNutritionTarget({
    this.kcal,
    this.carbsG,
    this.proteinG,
    this.fatG,
    this.activePhase,
    this.plan,
  });

  final int? kcal;
  final int? carbsG;
  final int? proteinG;
  final int? fatG;
  final ActiveDietPhase? activePhase;
  final DietPlan? plan;

  bool get hasAnyTarget =>
      kcal != null || carbsG != null || proteinG != null || fatG != null;

  bool get hasAnyMacro => carbsG != null || proteinG != null || fatG != null;

  int? get derivedMacroKcal {
    if (carbsG == null && proteinG == null && fatG == null) return null;
    final sum = (carbsG ?? 0) * 4 + (proteinG ?? 0) * 4 + (fatG ?? 0) * 9;
    return sum > 0 ? sum : null;
  }

  int? get displayKcal => kcal ?? derivedMacroKcal;
}

const _keep = Object();

class Goals {
  const Goals({
    this.type,
    this.targetWeightG,
    this.waterMl,
    this.kcal,
    this.carbsG,
    this.proteinG,
    this.fatG,
    this.dietPlan,
  });

  final GoalType? type;
  final int? targetWeightG;
  final int? waterMl;
  final int? kcal;
  final int? carbsG;
  final int? proteinG;
  final int? fatG;
  final DietPlan? dietPlan;

  static const empty = Goals();

  int get waterOrDefault => waterMl ?? fallbackWaterGoalMl;
  bool get waterIsDefault => waterMl == null;

  int? get macroDerivedKcal {
    if (carbsG == null && proteinG == null && fatG == null) return null;
    final sum = (carbsG ?? 0) * 4 + (proteinG ?? 0) * 4 + (fatG ?? 0) * 9;
    return sum > 0 ? sum : null;
  }

  EffectiveNutritionTarget nutritionFor(DateTime day) {
    final active = dietPlan?.phaseFor(day);
    if (active != null) {
      final p = active.phase;
      return EffectiveNutritionTarget(
        kcal: p.kcal ?? p.resolvedKcal ?? kcal,
        carbsG: p.carbsG ?? carbsG,
        proteinG: p.proteinG ?? proteinG,
        fatG: p.fatG ?? fatG,
        activePhase: active,
        plan: dietPlan,
      );
    }
    return EffectiveNutritionTarget(
      kcal: kcal,
      carbsG: carbsG,
      proteinG: proteinG,
      fatG: fatG,
      plan: dietPlan,
    );
  }

  Goals copyWith({
    Object? type = _keep,
    Object? targetWeightG = _keep,
    Object? waterMl = _keep,
    Object? kcal = _keep,
    Object? carbsG = _keep,
    Object? proteinG = _keep,
    Object? fatG = _keep,
    Object? dietPlan = _keep,
  }) => Goals(
    type: identical(type, _keep) ? this.type : type as GoalType?,
    targetWeightG: identical(targetWeightG, _keep)
        ? this.targetWeightG
        : targetWeightG as int?,
    waterMl: identical(waterMl, _keep) ? this.waterMl : waterMl as int?,
    kcal: identical(kcal, _keep) ? this.kcal : kcal as int?,
    carbsG: identical(carbsG, _keep) ? this.carbsG : carbsG as int?,
    proteinG: identical(proteinG, _keep) ? this.proteinG : proteinG as int?,
    fatG: identical(fatG, _keep) ? this.fatG : fatG as int?,
    dietPlan: identical(dietPlan, _keep) ? this.dietPlan : dietPlan as DietPlan?,
  );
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

class GoalRepository {
  const GoalRepository();

  static const _type = 'type';
  static const _weight = 'target_weight_g';
  static const _water = 'water_ml';
  static const _kcal = 'kcal';
  static const _carbs = 'carbs_g';
  static const _protein = 'protein_g';
  static const _fat = 'fat_g';
  static const _dietPlan = 'diet_plan';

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
    int? kcal;
    int? carbs;
    int? protein;
    int? fat;
    DietPlan? dietPlan;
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
        case _kcal:
          kcal = row['value_int'] as int?;
        case _carbs:
          carbs = row['value_int'] as int?;
        case _protein:
          protein = row['value_int'] as int?;
        case _fat:
          fat = row['value_int'] as int?;
        case _dietPlan:
          dietPlan = DietPlan.tryParseJsonString(row['value_text'] as String?);
      }
    }
    return Goals(
      type: type,
      targetWeightG: weight,
      waterMl: water,
      kcal: kcal,
      carbsG: carbs,
      proteinG: protein,
      fatG: fat,
      dietPlan: dietPlan,
    );
  }

  static void validateDietPlan(DietPlan plan) {
    if (plan.name.trim().isEmpty) {
      throw ArgumentError('计划名称不能为空');
    }
    if (plan.parsedStartDate == null) {
      throw ArgumentError('开始日期格式应为 YYYY-MM-DD');
    }
    if (plan.phases.isEmpty || plan.phases.length > GoalLimits.maxPlanPhases) {
      throw ArgumentError('计划应包含 1–${GoalLimits.maxPlanPhases} 个阶段');
    }
    for (final p in plan.phases) {
      if (p.title.trim().isEmpty) {
        throw ArgumentError('每个阶段都需要填写名称');
      }
      if (p.days < GoalLimits.minPhaseDays ||
          p.days > GoalLimits.maxPhaseDays) {
        throw ArgumentError(
          '阶段天数应在 ${GoalLimits.minPhaseDays}–${GoalLimits.maxPhaseDays} 天',
        );
      }
      if (p.kcal != null &&
          (p.kcal! < GoalLimits.minKcal || p.kcal! > GoalLimits.maxKcal)) {
        throw ArgumentError(
          '阶段热量应在 ${GoalLimits.minKcal}–${GoalLimits.maxKcal} kcal',
        );
      }
      if (p.carbsG != null &&
          (p.carbsG! < GoalLimits.minCarbsG ||
              p.carbsG! > GoalLimits.maxCarbsG)) {
        throw ArgumentError(
          '阶段碳水应在 ${GoalLimits.minCarbsG}–${GoalLimits.maxCarbsG} g',
        );
      }
      if (p.proteinG != null &&
          (p.proteinG! < GoalLimits.minProteinG ||
              p.proteinG! > GoalLimits.maxProteinG)) {
        throw ArgumentError(
          '阶段蛋白应在 ${GoalLimits.minProteinG}–${GoalLimits.maxProteinG} g',
        );
      }
      if (p.fatG != null &&
          (p.fatG! < GoalLimits.minFatG || p.fatG! > GoalLimits.maxFatG)) {
        throw ArgumentError(
          '阶段脂肪应在 ${GoalLimits.minFatG}–${GoalLimits.maxFatG} g',
        );
      }
    }
  }

  /// 只写入真正变化的目标，避免历史里堆满重复行。
  Future<void> save(Goals next, {DateTime? now}) async {
    final w = next.waterMl;
    if (w != null && (w < GoalLimits.minWaterMl || w > GoalLimits.maxWaterMl)) {
      throw ArgumentError.value(w, 'waterMl', '饮水目标应在 500–5000 毫升');
    }
    final k = next.kcal;
    if (k != null && (k < GoalLimits.minKcal || k > GoalLimits.maxKcal)) {
      throw ArgumentError.value(k, 'kcal', '热量目标应在 800–6000 kcal');
    }
    final c = next.carbsG;
    if (c != null && (c < GoalLimits.minCarbsG || c > GoalLimits.maxCarbsG)) {
      throw ArgumentError.value(c, 'carbsG', '碳水目标应在 0–1000 g');
    }
    final p = next.proteinG;
    if (p != null &&
        (p < GoalLimits.minProteinG || p > GoalLimits.maxProteinG)) {
      throw ArgumentError.value(p, 'proteinG', '蛋白目标应在 0–500 g');
    }
    final f = next.fatG;
    if (f != null && (f < GoalLimits.minFatG || f > GoalLimits.maxFatG)) {
      throw ArgumentError.value(f, 'fatG', '脂肪目标应在 0–300 g');
    }
    if (next.dietPlan != null) {
      validateDietPlan(next.dietPlan!);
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
      if (next.kcal != current.kcal) await put(_kcal, i: next.kcal);
      if (next.carbsG != current.carbsG) await put(_carbs, i: next.carbsG);
      if (next.proteinG != current.proteinG) {
        await put(_protein, i: next.proteinG);
      }
      if (next.fatG != current.fatG) await put(_fat, i: next.fatG);
      if (next.dietPlan != current.dietPlan) {
        await put(_dietPlan, t: next.dietPlan?.toJsonString());
      }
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
      case _kcal:
        return '每日热量 → ${c.valueInt == null ? '未设置' : '${c.valueInt} kcal'}';
      case _carbs:
        return '每日碳水 → ${c.valueInt == null ? '未设置' : '${c.valueInt} g'}';
      case _protein:
        return '每日蛋白 → ${c.valueInt == null ? '未设置' : '${c.valueInt} g'}';
      case _fat:
        return '每日脂肪 → ${c.valueInt == null ? '未设置' : '${c.valueInt} g'}';
      case _dietPlan:
        final plan = DietPlan.tryParseJsonString(c.valueText);
        return plan == null
            ? '饮食计划 → 已停用'
            : '饮食计划 → ${plan.name}（${plan.phases.length} 阶段 · ${plan.totalDays} 天）';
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
