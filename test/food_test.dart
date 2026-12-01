import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/food/food_repository.dart';

Food food({
  double? kcal = 139,
  double? protein = 13.1,
  double? fat = 8.6,
  double? carbs = 2.4,
  int edible = 87,
  String name = '鸡蛋（代表值）',
}) => Food(
  id: 1,
  source: builtinSource,
  name: name,
  ediblePct: edible,
  per100: Nutrients(kcal: kcal, protein: protein, fat: fat, carbs: carbs),
);

void main() {
  test('nutrients scale by edible grams', () {
    final n = food().forGrams(50);
    expect(n.kcal, closeTo(69.5, 0.01));
    expect(n.protein, closeTo(6.55, 0.01));
  });

  test('whole weight converts through edible percent', () {
    // 一个带壳鸡蛋 60 g，可食部 87% → 52.2 g
    expect(food().edibleFromWhole(60), closeTo(52.2, 0.01));
  });

  test('unknown values stay unknown and mark the sum partial', () {
    final s = NutrientSum()
      ..add(food().forGrams(100))
      ..add(food(fat: null, carbs: null).forGrams(100));
    expect(s.kcal, closeTo(278, 0.01));
    expect(s.kcalPartial, isFalse);
    expect(s.fat, closeTo(8.6, 0.01));
    expect(s.fatPartial, isTrue);
    expect(s.carbsPartial, isTrue);
    expect(s.proteinPartial, isFalse);
  });

  test('display name hides 代表值', () {
    expect(food().displayName, '鸡蛋');
    expect(food(name: '米饭（蒸，代表值）').displayName, '米饭（蒸）');
  });

  test('meal guess by hour', () {
    expect(Meal.guess(DateTime(2026, 10, 28, 7)), Meal.breakfast);
    expect(Meal.guess(DateTime(2026, 10, 28, 12)), Meal.lunch);
    expect(Meal.guess(DateTime(2026, 10, 28, 16)), Meal.snack);
    expect(Meal.guess(DateTime(2026, 10, 28, 19)), Meal.dinner);
    expect(Meal.guess(DateTime(2026, 10, 28, 23)), Meal.snack);
  });

  test('day key round trip', () {
    final d = DateTime(2026, 3, 7);
    expect(dayKey(d), '2026-03-07');
    expect(parseDayKey(dayKey(d)), d);
  });

  test('builtin asset is well formed', () {
    final data = jsonDecode(
      File('assets/foods_cn6.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final foods = (data['foods'] as List).cast<List<dynamic>>();
    expect(foods.length, greaterThan(1500));
    final codes = <String>{};
    for (final f in foods) {
      expect(f.length, 11);
      expect(codes.add(f[0] as String), isTrue, reason: 'dup ${f[0]}');
      expect(f[4], isNotNull, reason: '${f[1]} has no kcal');
      final edible = f[3] as int;
      expect(edible > 0 && edible <= 100, isTrue, reason: '${f[1]} edible');
    }
    final egg = foods.firstWhere((f) => f[1] == '鸡蛋（代表值）');
    expect(egg[4], 139);
    expect(egg[3], 87);
  });
}
