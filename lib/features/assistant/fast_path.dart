import 'dart:async';

import '../exercise/exercise_repository.dart';
import '../food/food_repository.dart';
import '../food/food_widgets.dart' show gText;
import '../profile/goal_repository.dart';
import '../sleep/sleep_repository.dart';
import '../trends/trend_stats.dart';
import '../water/water_repository.dart';
import '../weight/weight_repository.dart';
import 'nutrition_rules.dart' show loadWeightsInRange;

class FastPathResult {
  const FastPathResult({required this.reply, required this.evidenceTags});

  final String reply;
  final List<String> evidenceTags;
}

/// 本地 0 Token 确定性快路径：
/// 严守防误截红线——仅在纯文本、全文精确匹配极窄确定性查账句式时触发。
/// - 语义完全自洽的明确短句（如“今天喝了多少水”“今日汇总”）在任意会话均可离线秒回；
/// - 略依赖上下文的泛化短句（如“今天喝了多少”）仅在空会话触发；
/// - 任何复合追问（如“今天喝了多少水，够不够？”）均放行给模型处理。
class LocalFastPath {
  const LocalFastPath._();

  static const _waterQueries = <String>{
    '今天喝了多少水',
    '今天喝多少水',
    '今天喝水多少',
    '今天喝了多少毫升水',
    '今天喝了多少ml水',
    '今天喝水',
    '今日饮水',
    '今日喝水',
  };

  /// 略依赖上下文的短句：仅在空会话触发，避免承接上一轮咖啡/牛奶问答时误截。
  static const _waterEmptyOnlyQueries = <String>{'今天喝了多少'};

  static const _foodQueries = <String>{
    '今天吃了多少',
    '今天吃了什么',
    '今天热量多少',
    '今天吃了多少热量',
    '今天吃了多少大卡',
    '今天碳蛋脂',
    '今日饮食',
    '今日热量',
    '今日碳蛋脂',
  };

  static const _summaryQueries = <String>{
    '今日汇总',
    '今天汇总',
    '今天总结',
    '今日总结',
    '今天记录了什么',
    '今天记了什么',
    '今日记录',
  };

  static const _exerciseQueries = <String>{
    '今天运动了多久',
    '今天运动了吗',
    '今日运动',
  };

  static const _sleepQueries = <String>{
    '昨晚睡了多久',
    '今天睡了多久',
    '昨晚睡眠',
    '今日睡眠',
  };

  static const _weightQueries = <String>{
    '最近体重多少',
    '当前体重多少',
    '最新体重',
    '现在多重',
  };

  static final _leadingPrefix = RegExp(
    r'^(?:请问|帮我查一下|帮我查下|帮我看看|查一下|查下|看看|我看下|我)',
  );
  static final _trailingPunctuation = RegExp(r'[?？。!！呀啊呢嘛]+$');

  static String _normalize(String rawText) {
    var clean = rawText.trim().toLowerCase();
    clean = clean.replaceAll(RegExp(r'\s+'), '');
    clean = clean.replaceFirst(_trailingPunctuation, '');
    clean = clean.replaceFirst(_leadingPrefix, '');
    clean = clean.replaceFirst(_trailingPunctuation, '');
    return clean;
  }

  static String? matchIntent(String rawText, {required bool isEmptySession}) {
    final clean = _normalize(rawText);
    if (clean.isEmpty) return null;
    if (_waterQueries.contains(clean)) return 'water_today';
    if (isEmptySession && _waterEmptyOnlyQueries.contains(clean)) {
      return 'water_today';
    }
    if (_foodQueries.contains(clean)) return 'food_today';
    if (_summaryQueries.contains(clean)) return 'summary_today';
    if (_exerciseQueries.contains(clean)) return 'exercise_today';
    if (_sleepQueries.contains(clean)) return 'sleep_today';
    if (_weightQueries.contains(clean)) return 'weight_latest';
    return null;
  }

  static Future<FastPathResult?> tryHandle(
    String rawText, {
    required bool isEmptySession,
    DateTime? now,
  }) async {
    final intent = matchIntent(rawText, isEmptySession: isEmptySession);
    if (intent == null) return null;
    final current = (now ?? DateTime.now()).toLocal();
    final day = DayRange.lastDays(1, today: current);

    switch (intent) {
      case 'water_today':
        final (waters, goals) = await (
          const WaterRepository().forDay(day.last),
          const GoalRepository().load(),
        ).wait;
        return FastPathResult(
          reply: _waterReply(waterSeries(day, waters).last, goals: goals),
          evidenceTags: const ['本地 0 Token 快查 · 今日饮水'],
        );

      case 'food_today':
        final (items, goals) = await (
          const FoodRepository().itemsForDay(day.last),
          const GoalRepository().load(),
        ).wait;
        return FastPathResult(
          reply: _foodReply(
            day,
            items,
            target: goals.nutritionFor(current),
          ),
          evidenceTags: const ['本地 0 Token 快查 · 今日饮食'],
        );

      case 'exercise_today':
        final exercises = await const ExerciseRepository().forDay(day.last);
        final mins = exerciseSeries(day, exercises).last;
        if (mins == null || exercises.isEmpty) {
          return const FastPathResult(
            reply: '今天还没记运动记录。',
            evidenceTags: ['本地 0 Token 快查 · 今日运动'],
          );
        }
        final names = exercises.map((e) => e.title).toSet().join('、');
        return FastPathResult(
          reply: '今天累计运动 **${mins.round()} 分钟**（$names）。',
          evidenceTags: const ['本地 0 Token 快查 · 今日运动'],
        );

      case 'sleep_today':
        final sleeps = await const SleepRepository().wokeBetween(
          day.first,
          day.endExclusive,
        );
        final hours = sleepSeries(day, sleeps).last;
        if (hours == null) {
          return const FastPathResult(
            reply: '今天还没有记录昨晚的睡眠。',
            evidenceTags: ['本地 0 Token 快查 · 今日睡眠'],
          );
        }
        return FastPathResult(
          reply: '昨晚累计睡眠 **${_sleepDuration(hours)}**。',
          evidenceTags: const ['本地 0 Token 快查 · 今日睡眠'],
        );

      case 'weight_latest':
        final (weights, goals) = await (
          const WeightRepository().recent(limit: 1),
          const GoalRepository().load(),
        ).wait;
        if (weights.isEmpty) {
          return const FastPathResult(
            reply: '还没有体重记录。',
            evidenceTags: ['本地 0 Token 快查 · 最新体重'],
          );
        }
        final latest = weights.first;
        final goalNote = goals.targetWeightG == null
            ? ''
            : '（目标 ${WeightRepository.formatGrams(goals.targetWeightG!)} 千克）';
        return FastPathResult(
          reply: '最近一次体重是 **${latest.label} 千克**$goalNote。',
          evidenceTags: const ['本地 0 Token 快查 · 最新体重'],
        );

      case 'summary_today':
        final (items, waters, exercises, sleeps, weights, goals) = await (
          const FoodRepository().itemsForDay(day.last),
          const WaterRepository().forDay(day.last),
          const ExerciseRepository().forDay(day.last),
          const SleepRepository().wokeBetween(day.first, day.endExclusive),
          loadWeightsInRange(day),
          const GoalRepository().load(),
        ).wait;
        if (items.isEmpty &&
            waters.isEmpty &&
            exercises.isEmpty &&
            sleeps.isEmpty &&
            weights.isEmpty) {
          return const FastPathResult(
            reply: '今天还没记下任何生活记录。',
            evidenceTags: ['本地 0 Token 快查 · 今日汇总'],
          );
        }
        final exercise = exerciseSeries(day, exercises).last;
        final sleep = sleepSeries(day, sleeps).last;
        final lines = [
          '**今天的记录**',
          '',
          '- 饮食：${_foodReply(day, items, target: goals.nutritionFor(current))}',
          '- 饮水：${_waterReply(waterSeries(day, waters).last, goals: goals)}',
          if (exercise != null) '- 运动：**${exercise.round()} 分钟**。',
          if (sleep != null) '- 睡眠：**${_sleepDuration(sleep)}**。',
          if (weights.isNotEmpty) '- 体重：最近一次 **${weights.first.label} 千克**。',
        ];
        return FastPathResult(
          reply: lines.join('\n'),
          evidenceTags: const ['本地 0 Token 快查 · 今日汇总'],
        );

      default:
        return null;
    }
  }

  static String _waterReply(double? amount, {Goals? goals}) {
    final goalMl = goals?.waterOrDefault;
    if (amount == null) {
      return goalMl == null
          ? '今天还没记饮水。'
          : '今天还没记饮水（每日目标 $goalMl 毫升）。';
    }
    final ml = amount.round();
    if (goalMl == null) return '今天已经记了 **$ml 毫升**水。';
    final left = goalMl - ml;
    final tail = left > 0 ? '离目标 $goalMl 毫升还差 $left 毫升' : '已达到今日目标 $goalMl 毫升';
    return '今天已经记了 **$ml 毫升**水（$tail）。';
  }

  static String _foodReply(
    DayRange day,
    List<MealItem> meals, {
    EffectiveNutritionTarget? target,
  }) {
    if (meals.isEmpty) return '今天还没记饮食。';
    final stats = foodStats(day, meals);
    final macros = stats.macros;
    final macroText =
        '碳水 ${macros.carbsPartial ? '≥' : ''}${gText(macros.carbs)}g · '
        '蛋白 ${macros.proteinPartial ? '≥' : ''}${gText(macros.protein)}g · '
        '脂肪 ${macros.fatPartial ? '≥' : ''}${gText(macros.fat)}g';
    if (meals.every((meal) => meal.nutrients.kcal == null)) {
      return '今天记了 **${meals.length} 项食物**，这些食物还没有热量数据。';
    }
    final kcal = stats.kcal.total.round();
    final goalKcal = target?.displayKcal;
    final goalPart = goalKcal == null ? '' : ' / 目标 $goalKcal 千卡';
    if (stats.partialDays.isNotEmpty) {
      return '今天记了 **${meals.length} 项食物**，已知热量至少 **$kcal 千卡**$goalPart（$macroText），还有些食物缺热量数据。';
    }
    return '今天记了 **${meals.length} 项食物**，合计约 **$kcal 千卡**$goalPart（$macroText）。';
  }

  static String _sleepDuration(double hours) {
    final minutes = (hours * 60).round();
    if (minutes < 60) return '$minutes 分钟';
    final remainder = minutes % 60;
    return remainder == 0
        ? '${minutes ~/ 60} 小时'
        : '${minutes ~/ 60} 小时 $remainder 分钟';
  }
}
