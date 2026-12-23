import 'dart:async';

import '../exercise/exercise_repository.dart';
import '../food/food_repository.dart';
import '../sleep/sleep_repository.dart';
import '../trends/trend_stats.dart';
import '../water/water_repository.dart';
import 'nutrition_rules.dart' show loadWeightsInRange;

class FastPathResult {
  const FastPathResult({required this.reply, required this.evidenceTags});

  final String reply;
  final List<String> evidenceTags;
}

/// 本地 0 Token 确定性快路径：
/// 严守防误截红线——仅在空会话、纯文本、全文精确匹配极窄确定性句式时触发。
/// 即使未配置 API Key 或断网也能毫秒级返回准确本地统计。
class LocalFastPath {
  const LocalFastPath._();

  static const _waterQueries = <String>{'今天喝了多少水', '今天喝水多少', '今天喝了多少', '今日饮水'};

  static const _foodQueries = <String>{'今天吃了多少', '今天热量多少', '今天吃了多少热量', '今日饮食'};

  static const _summaryQueries = <String>{'今日汇总', '今天总结', '今天记录了什么'};

  static final _trailingPunctuation = RegExp(r'[?？。!！]+$');

  static String? matchIntent(String rawText, {required bool isEmptySession}) {
    if (!isEmptySession) return null;
    final clean = rawText
        .trim()
        .replaceFirst(_trailingPunctuation, '')
        .trimRight();
    if (_waterQueries.contains(clean)) return 'water_today';
    if (_foodQueries.contains(clean)) return 'food_today';
    if (_summaryQueries.contains(clean)) return 'summary_today';
    return null;
  }

  static Future<FastPathResult?> tryHandle(
    String rawText, {
    required bool isEmptySession,
    DateTime? now,
  }) async {
    final intent = matchIntent(rawText, isEmptySession: isEmptySession);
    if (intent == null) return null;
    final day = DayRange.lastDays(1, today: (now ?? DateTime.now()).toLocal());

    switch (intent) {
      case 'water_today':
        final waters = await const WaterRepository().forDay(day.last);
        return FastPathResult(
          reply: _waterReply(waterSeries(day, waters).last),
          evidenceTags: const ['本地快查 · 今日饮水'],
        );

      case 'food_today':
        final items = await const FoodRepository().itemsForDay(day.last);
        return FastPathResult(
          reply: _foodReply(day, items),
          evidenceTags: const ['本地快查 · 今日饮食'],
        );

      case 'summary_today':
        final (items, waters, exercises, sleeps, weights) = await (
          const FoodRepository().itemsForDay(day.last),
          const WaterRepository().forDay(day.last),
          const ExerciseRepository().forDay(day.last),
          const SleepRepository().wokeBetween(day.first, day.endExclusive),
          loadWeightsInRange(day),
        ).wait;
        if (items.isEmpty &&
            waters.isEmpty &&
            exercises.isEmpty &&
            sleeps.isEmpty &&
            weights.isEmpty) {
          return const FastPathResult(
            reply: '今天还没记下任何生活记录。',
            evidenceTags: ['本地快查 · 今日汇总'],
          );
        }
        final exercise = exerciseSeries(day, exercises).last;
        final sleep = sleepSeries(day, sleeps).last;
        final lines = [
          '**今天的记录**',
          '',
          '- 饮食：${_foodReply(day, items)}',
          '- 饮水：${_waterReply(waterSeries(day, waters).last)}',
          if (exercise != null) '- 运动：**${exercise.round()} 分钟**。',
          if (sleep != null) '- 睡眠：**${_sleepDuration(sleep)}**。',
          if (weights.isNotEmpty) '- 体重：最近一次 **${weights.first.label} 千克**。',
        ];
        return FastPathResult(
          reply: lines.join('\n'),
          evidenceTags: const ['本地快查 · 今日汇总'],
        );

      default:
        return null;
    }
  }

  static String _waterReply(double? amount) =>
      amount == null ? '今天还没记饮水。' : '今天已经记了 **${amount.round()} 毫升**水。';

  static String _foodReply(DayRange day, List<MealItem> meals) {
    if (meals.isEmpty) return '今天还没记饮食。';
    final stats = foodStats(day, meals);
    if (meals.every((meal) => meal.nutrients.kcal == null)) {
      return '今天记了 **${meals.length} 项食物**，这些食物还没有热量数据。';
    }
    final kcal = stats.kcal.total.round();
    if (stats.partialDays.isNotEmpty) {
      return '今天记了 **${meals.length} 项食物**，已知热量约 **$kcal 千卡**，还有些食物缺热量数据。';
    }
    return '今天记了 **${meals.length} 项食物**，合计约 **$kcal 千卡**。';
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
