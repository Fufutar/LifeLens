import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/assistant/assistant_tools.dart';
import 'package:lifelens/features/assistant/tool_router.dart';
import 'package:lifelens/features/profile/goal_repository.dart';

void main() {
  test('DietPlan resolves phases accurately across days', () {
    const plan = DietPlan(
      name: '两周碳水渐降',
      startDate: '2026-12-23',
      note: '训练日保持高蛋白',
      phases: [
        DietPlanPhase(
          title: '适应期',
          days: 3,
          kcal: 1900,
          carbsG: 180,
          proteinG: 130,
          fatG: 60,
        ),
        DietPlanPhase(
          title: '渐降期',
          days: 4,
          carbsG: 130,
          proteinG: 140,
          fatG: 55,
        ),
      ],
    );

    final goals = Goals(kcal: 2000, carbsG: 200, proteinG: 120, fatG: 60, dietPlan: plan);

    // 第 1 天 -> 适应期
    final d1 = goals.nutritionFor(DateTime(2026, 12, 23));
    expect(d1.activePhase?.phase.title, '适应期');
    expect(d1.activePhase?.dayInPlan, 1);
    expect(d1.carbsG, 180);
    expect(d1.displayKcal, 1900);

    // 第 4 天 -> 渐降期（未填 kcal 自动按 4/4/9 换算 = 130*4 + 140*4 + 55*9 = 1575）
    final d4 = goals.nutritionFor(DateTime(2026, 12, 26));
    expect(d4.activePhase?.phase.title, '渐降期');
    expect(d4.activePhase?.dayInPhase, 1);
    expect(d4.carbsG, 130);
    expect(d4.displayKcal, 1575);

    // 计划结束后回退基础目标
    final after = goals.nutritionFor(DateTime(2026, 12, 31));
    expect(after.activePhase, isNull);
    expect(after.carbsG, 200);
    expect(after.displayKcal, 2000);

    // JSON 往返无损
    final parsed = DietPlan.tryParseJsonString(plan.toJsonString());
    expect(parsed, plan);
  });

  test('ToolRouter routes diet plan prompt to goal_profile tools', () {
    final decision = ToolRouter.route(
      userText: '帮我制定一个两周碳水渐降方案',
      allTools: assistantToolDefinitions(),
    );
    final names = decision.tools
        .map((t) => (t['function'] as Map)['name'])
        .toSet();
    expect(names.contains('set_goal'), isTrue);
    expect(names.contains('get_goal'), isTrue);
  });

  test('DietPlan JSON schema round-trip via GoalRepository.validateDietPlan', () {
    final raw = jsonDecode('''
      {
        "name": "碳水渐降",
        "start_date": "2026-12-23",
        "phases": [
          {"title": "阶段一", "days": 3, "carbs_g": 180, "protein_g": 120, "fat_g": 55},
          {"title": "阶段二", "days": 4, "carbs_g": 120, "protein_g": 130, "fat_g": 55}
        ]
      }
    ''');
    final plan = DietPlan.fromJson(raw);
    expect(plan, isNotNull);
    expect(() => GoalRepository.validateDietPlan(plan!), returnsNormally);
  });
}
