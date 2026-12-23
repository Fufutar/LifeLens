import 'dart:async';
import 'dart:convert';

import '../../data/app_database.dart';
import '../exercise/exercise_repository.dart';
import '../food/food_repository.dart';
import '../profile/goal_repository.dart';
import '../sleep/sleep_repository.dart';
import '../trends/trend_stats.dart';
import '../water/water_repository.dart';
import '../weight/weight_repository.dart';

/// L2 近 7 天真实行为画像（全部由本地确定性统计生成，严守 n/7 覆盖率、缺记不补零）。
class BehavioralSnapshot {
  const BehavioralSnapshot({
    this.summaryForPrompt = '',
    this.evidenceTags = const [],
    this.ruleInsights = const [],
    this.greetingLine,
    this.hasAnyData = false,
  });

  static const empty = BehavioralSnapshot();

  final String summaryForPrompt;
  final List<String> evidenceTags;
  final List<String> ruleInsights;
  final String? greetingLine;
  final bool hasAnyData;
}

/// 本地确定性营养与生活节律规则引擎（卸载大模型算术与规则核查短板）。
class NutritionRules {
  const NutritionRules._();

  static Future<BehavioralSnapshot> loadBehavioralSnapshot({
    DateTime? now,
  }) async {
    final range = _LocalWeek(now ?? DateTime.now());
    final (meals, waters, sleeps, exercises, weights, goals) = await (
      const FoodRepository().itemsBetween(range.first, range.last),
      const WaterRepository().between(range.first, range.endExclusive),
      const SleepRepository().wokeBetween(range.first, range.endExclusive),
      const ExerciseRepository().between(range.first, range.endExclusive),
      loadWeightsInRange(range),
      const GoalRepository().load(),
    ).wait;
    return buildBehavioralSnapshot(
      range: range,
      meals: meals,
      waters: waters,
      sleeps: sleeps,
      exercises: exercises,
      weights: weights,
      goals: goals,
    );
  }

  /// 纯函数构造 L2 行为画像，方便单元测试与答辩核验。
  static BehavioralSnapshot buildBehavioralSnapshot({
    required DayRange range,
    required List<MealItem> meals,
    required List<WaterRecord> waters,
    required List<SleepRecord> sleeps,
    required List<ExerciseRecord> exercises,
    required List<WeightRecord> weights,
    required Goals goals,
  }) {
    if (range.days.isEmpty) return BehavioralSnapshot.empty;
    final week = _LocalWeek(range.last);
    final days = week.days.length;
    final foodS = foodStats(week, meals);
    final waterS = waterSeries(week, waters);
    final sleepS = sleepSeries(week, sleeps);
    final exS = exerciseSeries(week, exercises);
    final rangeWeights =
        weights.where((weight) => week.indexOf(weight.recordedAt) >= 0).toList()
          ..sort((a, b) {
            final byTime = b.recordedAt.compareTo(a.recordedAt);
            return byTime == 0 ? b.id.compareTo(a.id) : byTime;
          });
    final weightDays = {
      for (final weight in rangeWeights) week.indexOf(weight.recordedAt),
    };

    final hasAny =
        foodS.kcal.recordedDays > 0 ||
        waterS.recordedDays > 0 ||
        sleepS.recordedDays > 0 ||
        exS.recordedDays > 0 ||
        rangeWeights.isNotEmpty;
    if (!hasAny) return BehavioralSnapshot.empty;

    // 按出现天数取前 3，同天数按名称排序。
    final foodDaysMap = <String, Set<int>>{};
    final macrosByDay = List.generate(days, (_) => NutrientSum());
    for (final m in meals) {
      final idx = week.indexOf(m.day);
      if (idx < 0) continue;
      final label = m.name.trim();
      if (label.isNotEmpty) {
        foodDaysMap.putIfAbsent(label, () => <int>{}).add(idx);
      }
      macrosByDay[idx].add(m.nutrients);
    }

    final topFoods = foodDaysMap.keys.toList()
      ..sort((a, b) {
        final dCmp = foodDaysMap[b]!.length.compareTo(foodDaysMap[a]!.length);
        if (dCmp != 0) return dCmp;
        return a.compareTo(b);
      });
    final frequentFoods = topFoods.take(3).toList();

    final protein = DailySeries([
      for (final macros in macrosByDay)
        macros.count > 0 && _hasCompleteNutrition(macros)
            ? macros.protein
            : null,
    ]);
    final avgProteinComplete = protein.average;
    final share = _hasCompleteNutrition(foodS.macros)
        ? energyShare(foodS.macros)
        : null;

    final promptLines = <String>[];
    final evidenceTags = <String>[];

    if (foodS.kcal.recordedDays > 0) {
      evidenceTags.add('近 $days 天饮食(${foodS.kcal.recordedDays}/$days天)');
      final parts = <String>['记录 ${foodS.kcal.recordedDays}/$days 天'];
      if (avgProteinComplete != null) {
        parts.add(
          '日均蛋白质 ${avgProteinComplete.toStringAsFixed(1)} g（${protein.recordedDays}/$days 天）',
        );
      } else {
        parts.add('日均蛋白质暂无完整营养记录（0/$days 天）');
      }
      if (frequentFoods.isNotEmpty) {
        final foods = frequentFoods.map((name) {
          return '${jsonEncode(name)}（${foodDaysMap[name]!.length}/$days 天）';
        });
        parts.add('常吃：${foods.join('、')}');
      }
      promptLines.add('- 饮食：${parts.join('，')}');
    }

    if (waterS.recordedDays > 0 && waterS.average != null) {
      evidenceTags.add('近 $days 天饮水(${waterS.recordedDays}/$days天)');
      final goal = goals.waterOrDefault;
      final goalLabel = goals.waterIsDefault ? '默认参考值' : '饮水目标';
      promptLines.add(
        '- 饮水：日均 ${waterS.average!.round()} ml（${waterS.recordedDays}/$days 天，$goalLabel $goal ml）',
      );
    }

    if (sleepS.recordedDays > 0 && sleepS.average != null) {
      evidenceTags.add('近 $days 天睡眠(${sleepS.recordedDays}/$days天)');
      promptLines.add(
        '- 睡眠：记录 ${sleepS.recordedDays}/$days 天，日均 ${sleepS.average!.toStringAsFixed(1)} 小时',
      );
    }

    if (exS.recordedDays > 0) {
      evidenceTags.add('近 $days 天运动(${exS.recordedDays}/$days天)');
      promptLines.add(
        '- 运动：记录 ${exS.recordedDays}/$days 天，累计 ${exS.total.round()} 分钟',
      );
    }

    if (rangeWeights.isNotEmpty) {
      evidenceTags.add('近 $days 天体重(${weightDays.length}/$days天)');
      promptLines.add(
        '- 体重：最近一次 ${rangeWeights.first.label} kg（${weightDays.length}/$days 天）',
      );
    }

    final insights = evaluateRangeRules(
      days: days,
      foodDays: foodS.kcal.recordedDays,
      partialKcalDays: foodS.partialDays.length,
      proteinSharePct: share == null ? null : share.protein * 100,
      waterDays: waterS.recordedDays,
      avgWaterMl: waterS.average,
      waterGoalMl: goals.waterOrDefault,
      sleepDays: sleepS.recordedDays,
      avgSleepHours: sleepS.average,
      exerciseDays: exS.recordedDays,
    );

    final summary = [
      '近 $days 个本地自然日（含当天，均值按合格记录日计算）',
      ...promptLines,
      if (insights.isNotEmpty) '- 记录提示：${insights.join('，')}',
    ].join('\n');
    final coverage = completeness(foodS.kcal, waterS, sleepS, exS);
    final activeDays = Iterable<int>.generate(days)
        .where((day) => coverage[day] > 0 || weightDays.contains(day))
        .length;
    final greeting = activeDays < 2
        ? null
        : _buildGreetingLine(
            foodDays: foodS.kcal.recordedDays,
            avgWaterMl: waterS.average,
            waterDays: waterS.recordedDays,
            waterGoalMl: goals.waterMl,
            avgSleepHours: sleepS.average,
            sleepDays: sleepS.recordedDays,
            exerciseDays: exS.recordedDays,
          );

    return BehavioralSnapshot(
      summaryForPrompt: summary,
      evidenceTags: List.unmodifiable(evidenceTags),
      ruleInsights: List.unmodifiable(insights),
      greetingLine: greeting,
      hasAnyData: true,
    );
  }

  /// 生成 0 Token 生活化主动问候语（严格去数字味，不报克数与次数）。
  static String? _buildGreetingLine({
    required int foodDays,
    required double? avgWaterMl,
    required int waterDays,
    required int? waterGoalMl,
    required double? avgSleepHours,
    required int sleepDays,
    required int exerciseDays,
  }) {
    final cues = <String>[];
    if (sleepDays >= 3 && avgSleepHours != null && avgSleepHours < 6.5) {
      cues.add('这阵子记下来的睡眠有点短，今晚有空就早点歇歇');
    }
    if (waterDays >= 3 &&
        avgWaterMl != null &&
        waterGoalMl != null &&
        avgWaterMl < waterGoalMl - 300) {
      cues.add('今天可以在手边放杯水');
    }
    if (cues.isNotEmpty) {
      return '${cues.join('，')}吧。';
    }
    if (foodDays >= 2) {
      return '这几天有在记吃了什么，今天也记得留点时间好好吃饭。';
    }
    if (waterDays >= 2) {
      return '这几天有在记喝水，今天也记得忙里抽空喝几口。';
    }
    if (exerciseDays >= 2) {
      return '这几天有在记运动，今天也按自己的节奏来。';
    }
    return '这几天陆续记下了一些生活小事，今天就接着按自己的节奏来。';
  }

  /// 单日确定性营养与记录边界规则预检（严禁医学诊断）。
  static List<String> evaluateDailyRules({
    required int foodItems,
    required double? kcal,
    required double? proteinG,
    required bool hasMissingKcal,
    required int waterMl,
    required int waterGoalMl,
    required double? sleepHours,
    required int exerciseMinutes,
  }) {
    final notes = <String>[];
    if (foodItems == 0) {
      notes.add('当日暂无饮食记录，请勿将未记录当作 0 摄入');
    } else {
      if (hasMissingKcal || kcal == null) {
        notes.add('当日有部分食物缺少热量数据，当前热量合计仅为下限（至少）');
      }
      if (!hasMissingKcal &&
          proteinG != null &&
          proteinG.isFinite &&
          proteinG >= 0 &&
          kcal != null &&
          kcal.isFinite &&
          kcal >= 600) {
        final pct = (proteinG * 4) / kcal * 100;
        if (pct < 12) {
          notes.add('已记录食物的蛋白质供能占比较低，可以核对蛋白质来源是否记齐');
        }
      }
    }
    if (waterMl == 0) {
      notes.add('当日尚未记录饮水');
    } else if (waterMl < waterGoalMl * 0.7) {
      notes.add('已记录饮水量低于设定值或默认参考值');
    }
    if (sleepHours != null && sleepHours > 0 && sleepHours < 6.5) {
      notes.add('已记录睡眠时长较短，可以核对是否有漏记');
    }
    if (exerciseMinutes >= 90 && waterMl < waterGoalMl) {
      notes.add('当天记了较长时间的运动，可以核对饮水记录是否完整');
    }
    return List.unmodifiable(notes);
  }

  /// 区间确定性营养与覆盖率规则预检（严禁医学诊断）。
  static List<String> evaluateRangeRules({
    required int days,
    required int foodDays,
    required int partialKcalDays,
    required double? proteinSharePct,
    required int waterDays,
    required double? avgWaterMl,
    required int waterGoalMl,
    required int sleepDays,
    required double? avgSleepHours,
    required int exerciseDays,
  }) {
    final notes = <String>[];
    if (foodDays > 0 && foodDays * 2 < days) {
      notes.add('饮食仅记录 $foodDays/$days 天，样本覆盖率有限，结论仅供参考');
    }
    if (partialKcalDays > 0) {
      notes.add('有 $partialKcalDays 天含缺热量食物，区间热量均值为下限估算');
    }
    if (foodDays >= 3 &&
        partialKcalDays == 0 &&
        proteinSharePct != null &&
        proteinSharePct >= 0 &&
        proteinSharePct < 12) {
      notes.add('已记录食物的蛋白质供能占比较低，可以核对蛋白质来源是否记齐');
    }
    if (waterDays >= 3 &&
        avgWaterMl != null &&
        avgWaterMl < waterGoalMl - 300) {
      notes.add('有记录日的平均饮水量低于设定值或默认参考值');
    }
    if (sleepDays >= 3 &&
        avgSleepHours != null &&
        avgSleepHours > 0 &&
        avgSleepHours < 6.5) {
      notes.add('有记录日的平均睡眠时长较短，可以核对是否有漏记');
    }
    if (days >= 7 && exerciseDays == 0) {
      notes.add('近 $days 天未记录运动，若实际有活动可补记以便准确评估');
    }
    return List.unmodifiable(notes);
  }
}

class _LocalWeek extends DayRange {
  _LocalWeek(DateTime end) : super.lastDays(7, today: end.toLocal());

  @override
  int indexOf(DateTime timestamp) => super.indexOf(timestamp.toLocal());
}

bool _hasCompleteNutrition(NutrientSum macros) =>
    !macros.kcalPartial &&
    !macros.proteinPartial &&
    !macros.fatPartial &&
    !macros.carbsPartial;

/// 体重仓储按条数查询。这里按自然日窗口取全量记录，供画像和今日快查共用。
Future<List<WeightRecord>> loadWeightsInRange(DayRange range) async {
  final db = await AppDatabase.instance.database;
  final rows = await db.query(
    'weight_records',
    columns: ['id', 'weight_g', 'recorded_at_ms'],
    where: 'recorded_at_ms >= ? AND recorded_at_ms < ?',
    whereArgs: [
      range.first.millisecondsSinceEpoch,
      range.endExclusive.millisecondsSinceEpoch,
    ],
    orderBy: 'recorded_at_ms DESC, id DESC',
  );
  return [
    for (final row in rows)
      WeightRecord(
        id: row['id'] as int,
        grams: row['weight_g'] as int,
        recordedAt: DateTime.fromMillisecondsSinceEpoch(
          row['recorded_at_ms'] as int,
        ),
      ),
  ];
}
