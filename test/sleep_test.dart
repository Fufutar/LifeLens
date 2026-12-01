import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/sleep/sleep_repository.dart';

void main() {
  final wakeDay = DateTime(2026, 10, 22);

  test('bed time after wake time means the previous evening', () {
    final r = SleepRepository.resolve(
      wakeDay,
      const TimeOfDay(hour: 23, minute: 30),
      const TimeOfDay(hour: 7, minute: 15),
    );
    expect(r.bed, DateTime(2026, 10, 21, 23, 30));
    expect(r.wake, DateTime(2026, 10, 22, 7, 15));
    expect(formatSleep(r.wake.difference(r.bed)), '7 小时 45 分');
  });

  test('falling asleep after midnight stays on the same day', () {
    final r = SleepRepository.resolve(
      wakeDay,
      const TimeOfDay(hour: 0, minute: 40),
      const TimeOfDay(hour: 7, minute: 40),
    );
    expect(r.bed, DateTime(2026, 10, 22, 0, 40));
    expect(formatSleep(r.wake.difference(r.bed)), '7 小时');
  });

  test('afternoon nap on the same day', () {
    final r = SleepRepository.resolve(
      wakeDay,
      const TimeOfDay(hour: 13, minute: 0),
      const TimeOfDay(hour: 13, minute: 40),
    );
    expect(r.bed, DateTime(2026, 10, 22, 13));
    expect(formatSleep(r.wake.difference(r.bed)), '40 分钟');
  });

  test('crossing month boundary', () {
    final r = SleepRepository.resolve(
      DateTime(2026, 11, 1),
      const TimeOfDay(hour: 22, minute: 0),
      const TimeOfDay(hour: 6, minute: 0),
    );
    expect(r.bed, DateTime(2026, 10, 31, 22));
  });

  test('validation rejects implausible or future ranges', () {
    final now = DateTime(2026, 10, 22, 12);
    final bed = DateTime(2026, 10, 21, 23);
    expect(
      SleepRepository.validate(bed, DateTime(2026, 10, 22, 7), now: now),
      isNull,
    );
    expect(
      SleepRepository.validate(
        bed,
        bed.add(const Duration(minutes: 5)),
        now: now,
      ),
      isNotNull,
    );
    expect(
      SleepRepository.validate(
        bed,
        bed.add(const Duration(hours: 21)),
        now: now,
      ),
      isNotNull,
    );
    // 起床时间还没到
    expect(
      SleepRepository.validate(
        DateTime(2026, 10, 22, 11),
        DateTime(2026, 10, 22, 14),
        now: now,
      ),
      '起床时间还没到',
    );
  });

  test('weekly average needs at least two nights in range', () {
    final now = DateTime(2026, 10, 22, 12);
    SleepRecord night(int day, int bedH, int wakeH) => SleepRecord(
      id: day,
      bedAt: DateTime(2026, 10, day - 1, bedH),
      wakeAt: DateTime(2026, 10, day, wakeH),
    );
    expect(weeklyAverage([night(22, 23, 7)], now: now), isNull);
    expect(
      weeklyAverage([night(22, 23, 7), night(21, 22, 7)], now: now),
      const Duration(hours: 8, minutes: 30),
    );
    // 太早的那条不算进 7 天
    expect(
      weeklyAverage([night(22, 23, 7), night(10, 22, 7)], now: now),
      isNull,
    );
  });
}
