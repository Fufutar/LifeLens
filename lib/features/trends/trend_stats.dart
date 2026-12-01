import '../exercise/exercise_repository.dart';
import '../food/food_repository.dart';
import '../sleep/sleep_repository.dart';
import '../water/water_repository.dart';

/// 趋势页的确定性统计。纯函数，不碰数据库，方便测试，以后 AI 工具也直接用这里的结果，
/// 不让模型自己算数（开发文档 9.1：算法负责计算，AI 负责解释）。
///
/// 统一口径：
/// - “记录天数”只数当天至少有一条记录的日子；
/// - “日均”只除以有记录的天数，没记的日子不当 0；
/// - 一天的数据按本地日期归属：饮水/运动按发生时间，睡眠按醒来那天，饮食按记录的日期。
class DayRange {
  DayRange.lastDays(int n, {DateTime? today})
    : days = List.generate(n, (i) {
        final t = today ?? DateTime.now();
        return DateTime(t.year, t.month, t.day - (n - 1) + i);
      });

  final List<DateTime> days;

  DateTime get first => days.first;
  DateTime get last => days.last;

  /// 查询用的右开边界：最后一天的次日零点
  DateTime get endExclusive => DateTime(last.year, last.month, last.day + 1);

  int indexOf(DateTime t) {
    final d = DateTime(t.year, t.month, t.day);
    return days.indexOf(d);
  }
}

/// 一组按天排好的数值，null 表示那天没有记录
class DailySeries {
  DailySeries(this.values);

  final List<double?> values;

  int get recordedDays => values.whereType<double>().length;

  double? get average {
    final v = values.whereType<double>().toList();
    if (v.isEmpty) return null;
    return v.reduce((a, b) => a + b) / v.length;
  }

  double get total => values.whereType<double>().fold(0, (a, b) => a + b);

  double get max => values.whereType<double>().fold(0, (a, b) => a > b ? a : b);

  double? get last => values.last;
}

DailySeries waterSeries(DayRange r, List<WaterRecord> records) {
  final v = List<double?>.filled(r.days.length, null);
  for (final w in records) {
    final i = r.indexOf(w.recordedAt);
    if (i >= 0) v[i] = (v[i] ?? 0) + w.amountMl;
  }
  return DailySeries(v);
}

/// 单位：小时。一天有多段（比如午睡）时相加。
DailySeries sleepSeries(DayRange r, List<SleepRecord> records) {
  final v = List<double?>.filled(r.days.length, null);
  for (final s in records) {
    final i = r.indexOf(s.wakeAt);
    if (i >= 0) v[i] = (v[i] ?? 0) + s.duration.inMinutes / 60;
  }
  return DailySeries(v);
}

/// 单位：分钟
DailySeries exerciseSeries(DayRange r, List<ExerciseRecord> records) {
  final v = List<double?>.filled(r.days.length, null);
  for (final e in records) {
    final i = r.indexOf(e.startedAt);
    if (i >= 0) v[i] = (v[i] ?? 0) + e.minutes;
  }
  return DailySeries(v);
}

class FoodStats {
  FoodStats({
    required this.kcal,
    required this.partialDays,
    required this.macros,
  });

  /// 每天热量；未记饮食的日子为 null
  final DailySeries kcal;

  /// 某天有食物缺热量数据时，那天的数字是“至少”
  final Set<int> partialDays;

  /// 整个区间的三大营养素合计，用来画供能比例
  final NutrientSum macros;
}

FoodStats foodStats(DayRange r, List<MealItem> items) {
  final v = List<double?>.filled(r.days.length, null);
  final partial = <int>{};
  final macros = NutrientSum();
  for (final m in items) {
    final i = r.indexOf(m.day);
    if (i < 0) continue;
    macros.add(m.nutrients);
    final k = m.nutrients.kcal;
    if (k == null) {
      partial.add(i);
      v[i] ??= 0;
    } else {
      v[i] = (v[i] ?? 0) + k;
    }
  }
  return FoodStats(kcal: DailySeries(v), partialDays: partial, macros: macros);
}

/// 记录完整度：每天五类里记了几类。体重不要求每天称，所以不计入。
/// 返回每天 0–4（饮食、饮水、睡眠、运动）。
List<int> completeness(
  DailySeries food,
  DailySeries water,
  DailySeries sleep,
  DailySeries exercise,
) => List.generate(
  food.values.length,
  (i) =>
      [food, water, sleep, exercise].where((s) => s.values[i] != null).length,
);

/// 供能比例（蛋白 4、脂肪 9、碳水 4 kcal/g）。三项都有数据才返回。
({double protein, double fat, double carbs})? energyShare(NutrientSum s) {
  final p = s.protein * 4, f = s.fat * 9, c = s.carbs * 4;
  final t = p + f + c;
  if (t <= 0) return null;
  return (protein: p / t, fat: f / t, carbs: c / t);
}
