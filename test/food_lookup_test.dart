import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lifelens/features/food/portion_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/food/food_lookup.dart';
import 'package:lifelens/features/food/food_repository.dart';

void main() {
  test('bundled catalogue finds everyday dishes and distinguishes poultry', () {
    final raw = jsonDecode(File('assets/foods_cn6.json').readAsStringSync());
    final daily =
        jsonDecode(File('assets/daily_foods.json').readAsStringSync()) as List;
    final names = [
      ...raw['foods'] as List,
      ...daily,
    ].map((r) => r[1] as String);
    for (final q in ['兰州拉面', '兰州牛肉面', '卤牛肉', '煎鸡胸', '玉米棒子']) {
      expect(names.any((n) => foodMatchScore(n, q) > 0), isTrue, reason: q);
    }
    expect(
      foodMatchScore('鸡胸脯肉', '鸡胸肉'),
      greaterThan(foodMatchScore('火鸡胸脯肉', '鸡胸肉')),
    );
  });
  testWidgets('half a large corn uses edible grams when confirming', (
    tester,
  ) async {
    double? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await showModalBottomSheet<double>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const PortionSheet(
                    food: Food(
                      id: 1,
                      code: 'LL-corn',
                      source: 'cn6',
                      name: '煮玉米',
                      ediblePct: 66,
                      per100: Nutrients(kcal: 100),
                    ),
                  ),
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('大根'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0.5');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('加入'));
    await tester.tap(find.text('加入'));
    await tester.pumpAndSettle();
    expect(saved, 95.7);
  });
  test('ingredient aliases, cooking method order and unrelated foods', () {
    expect(foodMatchScore('鸡胸脯肉', '鸡胸肉'), 4);
    expect(foodMatchScore('香煎鸡胸肉', '鸡胸煎'), greaterThan(0));
    expect(foodMatchScore('兰州拉面（牛肉汤面）', '兰州牛肉面'), greaterThan(0));
    expect(foodMatchScore('鸡蛋', '煎鸡胸'), 0);
  });
  test('corn size is whole weight; fraction converted only once', () {
    const corn = Food(
      id: 1,
      source: 'cn6',
      name: '煮玉米',
      per100: Nutrients(),
      ediblePct: 66,
    );
    expect(
      corn.edibleFromWhole(portionSizes('LL-corn').last.$2 * 0.5),
      closeTo(95.7, 0.01),
    );
  });
}
