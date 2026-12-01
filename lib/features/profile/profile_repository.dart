import 'package:sqflite/sqflite.dart';

import '../../data/app_database.dart';

enum Sex { male, female }

enum ActivityLevel {
  sedentary('久坐', '大部分时间坐着，很少运动'),
  light('轻度', '每周运动 1–3 次'),
  moderate('中度', '每周运动 3–5 次'),
  active('活跃', '几乎每天运动或体力工作');

  const ActivityLevel(this.label, this.detail);
  final String label;
  final String detail;
}

/// 所有字段都可以为空：用户只填想填的部分，App 不强迫。
class Profile {
  const Profile({
    this.sex,
    this.birthYear,
    this.heightMm,
    this.activity,
    this.dietNote,
  });

  final Sex? sex;
  final int? birthYear;
  final int? heightMm;
  final ActivityLevel? activity;
  final String? dietNote;

  static const empty = Profile();

  int? ageIn(int year) => birthYear == null ? null : year - birthYear!;

  double? get heightCm => heightMm == null ? null : heightMm! / 10;

  bool get isEmpty =>
      sex == null &&
      birthYear == null &&
      heightMm == null &&
      activity == null &&
      (dietNote == null || dietNote!.isEmpty);

  /// 设置页一行摘要，例如“男 · 28 岁 · 175 cm”
  String summary(int year) {
    final parts = <String>[
      if (sex != null) sex == Sex.male ? '男' : '女',
      if (birthYear != null) '${ageIn(year)} 岁',
      if (heightMm != null) '${formatHeight(heightMm!)} cm',
      if (activity != null) activity!.label,
    ];
    return parts.isEmpty ? '未填写' : parts.join(' · ');
  }
}

String formatHeight(int mm) =>
    mm % 10 == 0 ? '${mm ~/ 10}' : (mm / 10).toStringAsFixed(1);

/// 档案字段校验范围集中在这里，页面和将来的 AI 工具共用。
abstract final class ProfileLimits {
  static const minHeightCm = 80.0;
  static const maxHeightCm = 250.0;
  static const minAge = 6;
  static const maxAge = 110;
}

class ProfileRepository {
  const ProfileRepository();

  Future<Profile> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('profile', where: 'id = 1');
    if (rows.isEmpty) return Profile.empty;
    final row = rows.first;
    return Profile(
      sex: switch (row['sex']) {
        'male' => Sex.male,
        'female' => Sex.female,
        _ => null,
      },
      birthYear: row['birth_year'] as int?,
      heightMm: row['height_mm'] as int?,
      activity: ActivityLevel.values
          .where((e) => e.name == row['activity_level'])
          .firstOrNull,
      dietNote: row['diet_note'] as String?,
    );
  }

  Future<void> save(Profile profile, {DateTime? now}) async {
    final h = profile.heightCm;
    if (h != null &&
        (h < ProfileLimits.minHeightCm || h > ProfileLimits.maxHeightCm)) {
      throw ArgumentError.value(h, 'height', '身高应在 80–250 厘米');
    }
    final db = await AppDatabase.instance.database;
    await db.insert('profile', {
      'id': 1,
      'sex': profile.sex?.name,
      'birth_year': profile.birthYear,
      'height_mm': profile.heightMm,
      'activity_level': profile.activity?.name,
      'diet_note': profile.dietNote?.trim().isEmpty ?? true
          ? null
          : profile.dietNote!.trim(),
      'updated_at_ms': (now ?? DateTime.now()).millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
