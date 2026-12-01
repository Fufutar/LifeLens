import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/exercise/exercise_repository.dart';
import 'package:lifelens/features/food/food_repository.dart';
import 'package:lifelens/features/sleep/sleep_repository.dart';
import 'package:lifelens/features/trends/trend_stats.dart';
import 'package:lifelens/features/water/water_repository.dart';

void main() {
  final today = DateTime(2026, 10, 28, 15);
  final r = DayRange.lastDays(7, today: today);

  test('range covers the last n local days ending today', () {
    expect(r.first, DateTime(2026, 10, 22));
    expect(r.last, DateTime(2026, 10, 28));
    expect(r.endExclusive, DateTime(2026, 10, 29));
    expect(r.indexOf(DateTime(2026, 10, 28, 23, 59)), 6);
    expect(r.indexOf(DateTime(2026, 10, 21, 23, 59)), -1);
  });

  test('water sums per day; unrecorded days stay null, not zero', () {
    final s = waterSeries(r, [
      WaterRecord(id: 1, amountMl: 250, recordedAt: DateTime(2026, 10, 28, 9)),
      WaterRecord(id: 2, amountMl: 500, recordedAt: DateTime(2026, 10, 28, 14)),
      WaterRecord(id: 3, amountMl: 1000, recordedAt: DateTime(2026, 10, 26, 9)),
      WaterRecord(id: 4, amountMl: 999, recordedAt: DateTime(2026, 10, 20, 9)),
    ]);
    expect(s.values[6], 750);
    expect(s.values[4], 1000);
    expect(s.values[0], isNull);
    expect(s.recordedDays, 2);
    // 日均只除以有记录的 2 天
    expect(s.average, 875);
  });

  test('sleep counts toward the wake-up day and adds naps', () {
    final s = sleepSeries(r, [
      SleepRecord(
        id: 1,
        bedAt: DateTime(2026, 10, 27, 23, 30),
        wakeAt: DateTime(2026, 10, 28, 7),
      ),
      SleepRecord(
        id: 2,
        bedAt: DateTime(2026, 10, 28, 13),
        wakeAt: DateTime(2026, 10, 28, 13, 30),
      ),
    ]);
    expect(s.values[6], closeTo(8.0, 0.001));
    expect(s.values[5], isNull);
  });

  test('exercise minutes per day', () {
    ExerciseRecord e(int id, DateTime t, int m) => ExerciseRecord(
      id: id,
      type: ExerciseType.run,
      minutes: m,
      intensity: Intensity.medium,
      startedAt: t,
    );
    final s = exerciseSeries(r, [
      e(1, DateTime(2026, 10, 28, 7), 30),
      e(2, DateTime(2026, 10, 28, 19), 45),
      e(3, DateTime(2026, 10, 23, 7), 20),
    ]);
    expect(s.values[6], 75);
    expect(s.values[1], 20);
    expect(s.total, 95);
  });

  test('food kcal with unknown values marks the day partial', () {
    MealItem m(int id, DateTime day, double? kcal) => MealItem(
      id: id,
      day: day,
      meal: Meal.lunch,
      name: 'x',
      grams: 100,
      nutrients: Nutrients(kcal: kcal, protein: 10, fat: 5, carbs: 20),
      createdAt: day,
    );
    final f = foodStats(r, [
      m(1, DateTime(2026, 10, 28), 500),
      m(2, DateTime(2026, 10, 28), null),
      m(3, DateTime(2026, 10, 27), 300),
    ]);
    expect(f.kcal.values[6], 500);
    expect(f.partialDays, {6});
    expect(f.kcal.values[5], 300);
    expect(f.kcal.recordedDays, 2);
    expect(f.macros.protein, 30);
  });

  test('completeness counts kinds recorded per day', () {
    DailySeries s(List<double?> v) => DailySeries(v);
    final none = List<double?>.filled(7, null);
    final c = completeness(
      s([...none.take(6), 1]),
      s([1, ...none.take(5), 1]),
      s([...none.take(6), 1]),
      s(none),
    );
    expect(c, [1, 0, 0, 0, 0, 0, 3]);
  });

  test('energy share uses 4/9/4 kcal per gram', () {
    final sum = NutrientSum()
      ..add(const Nutrients(kcal: 0, protein: 25, fat: 0, carbs: 75));
    final share = energyShare(sum)!;
    expect(share.protein, closeTo(0.25, 0.001));
    expect(share.carbs, closeTo(0.75, 0.001));
    expect(energyShare(NutrientSum()), isNull);
  });
}
