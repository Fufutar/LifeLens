import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/exercise/exercise_repository.dart';

void main() {
  test('calorie estimate uses MET × kg × hours', () {
    // 跑步适中 9.0 MET，70 kg，30 分钟 → 9 × 70 × 0.5 = 315
    expect(estimateKcal(ExerciseType.run, Intensity.medium, 30, 70000), 315);
    // 步行轻松 2.8 MET，60 kg，45 分钟 → 126
    expect(estimateKcal(ExerciseType.walk, Intensity.easy, 45, 60000), 126);
  });

  test('no weight means no estimate, not a guessed number', () {
    expect(estimateKcal(ExerciseType.run, Intensity.hard, 60, null), isNull);
  });

  test('harder intensity never estimates less', () {
    for (final t in ExerciseType.values) {
      expect(t.mets.length, Intensity.values.length);
      expect(
        t.mets[0] <= t.mets[1] && t.mets[1] <= t.mets[2],
        isTrue,
        reason: t.label,
      );
    }
  });

  test('duration labels', () {
    expect(formatMinutes(45), '45 分钟');
    expect(formatMinutes(60), '1 小时');
    expect(formatMinutes(95), '1 小时 35 分');
  });

  test('custom exercise kcal per minute vs per session', () {
    const perMin = CustomExercise(
      id: 1,
      name: '羽毛球双打',
      mode: KcalMode.perMinute,
      value: 6,
    );
    expect(perMin.kcalFor(45), 270);
    expect(perMin.rateLabel, '6 kcal/分钟');
    const perSession = CustomExercise(
      id: 2,
      name: '公司健身课',
      mode: KcalMode.perSession,
      value: 300,
    );
    expect(perSession.kcalFor(45), 300);
    expect(perSession.kcalFor(90), 300);
    expect(perSession.rateLabel, '300 kcal/次');
  });

  test('custom name wins over type label', () {
    final r = ExerciseRecord(
      id: 3,
      type: ExerciseType.other,
      minutes: 30,
      intensity: Intensity.medium,
      startedAt: DateTime(2026, 10, 28),
      customId: 1,
      customName: '羽毛球双打',
    );
    expect(r.title, '羽毛球双打');
  });

  test('other type shows its note as title', () {
    final r = ExerciseRecord(
      id: 1,
      type: ExerciseType.other,
      minutes: 90,
      intensity: Intensity.medium,
      startedAt: DateTime(2026, 10, 28),
      note: '爬山',
    );
    expect(r.title, '爬山');
    final plain = ExerciseRecord(
      id: 2,
      type: ExerciseType.other,
      minutes: 10,
      intensity: Intensity.easy,
      startedAt: DateTime(2026, 10, 28),
    );
    expect(plain.title, '其他');
  });
}
