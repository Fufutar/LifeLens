import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/profile/goal_repository.dart';
import 'package:lifelens/features/profile/profile_repository.dart';

void main() {
  test('profile summary only shows filled fields', () {
    expect(Profile.empty.summary(2026), '未填写');
    const p = Profile(
      sex: Sex.female,
      birthYear: 2000,
      heightMm: 1655,
      activity: ActivityLevel.light,
    );
    expect(p.summary(2026), '女 · 26 岁 · 165.5 cm · 轻度');
    expect(const Profile(heightMm: 1700).summary(2026), '170 cm');
  });

  test('water goal falls back to a labelled default', () {
    expect(Goals.empty.waterOrDefault, fallbackWaterGoalMl);
    expect(Goals.empty.waterIsDefault, isTrue);
    expect(const Goals(waterMl: 2500).waterOrDefault, 2500);
    expect(const Goals(waterMl: 2500).waterIsDefault, isFalse);
  });

  test('goal history lines are readable', () {
    final at = DateTime(2026, 10, 22);
    expect(
      GoalRepository.describe(
        GoalChange(key: 'water_ml', valueInt: 2500, valueText: null, at: at),
      ),
      '饮水目标 → 2500 ml',
    );
    expect(
      GoalRepository.describe(
        GoalChange(key: 'water_ml', valueInt: null, valueText: null, at: at),
      ),
      '饮水目标 → 默认',
    );
    expect(
      GoalRepository.describe(
        GoalChange(key: 'type', valueInt: null, valueText: 'lose', at: at),
      ),
      '目标类型 → 减重',
    );
  });

  test('bmi needs both weight and height', () {
    expect(bmi(null, 1700), isNull);
    expect(bmi(70000, null), isNull);
    expect(bmi(72250, 1700), closeTo(25.0, 0.01));
  });
}
