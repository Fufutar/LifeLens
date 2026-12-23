import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../data/app_database.dart';
import '../assistant/memory_repository.dart';
import '../food/food_repository.dart';
import 'goal_repository.dart';
import 'profile_repository.dart';

/// 为真机体验与答辩演示导入一套逼真的近 21 天生活记录、碳水渐降方案与分层记忆。
/// 绝不触碰用户的 API Key 配置、Lens 形象、用量账本或既有聊天记录。
class DemoDataSeeder {
  const DemoDataSeeder._();

  static const _seedFlagKey = 'demo_seed_20261223_v1';
  static const _memoryMetaKey = 'memory_meta_v1';

  /// 仅在尚未自动导入过本批演示数据时执行一次（幂等）。
  static Future<bool> seedOnceIfNeeded({DateTime? now}) async {
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query(
        'kv',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: [_seedFlagKey],
      );
      if (rows.isNotEmpty && rows.first['value'] == '1') {
        return false;
      }
      await seedRealisticHistory(now: now, clearExistingRecords: true);
      await db.insert('kv', {
        'key': _seedFlagKey,
        'value': '1',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 写入近 21 天完整生活数据（身高 172cm、当前体重 62.5kg、饮食/饮水/运动/睡眠/计划/立体记忆）。
  static Future<void> seedRealisticHistory({
    DateTime? now,
    bool clearExistingRecords = true,
  }) async {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final db = await AppDatabase.instance.database;

    if (clearExistingRecords) {
      await db.transaction((txn) async {
        await txn.delete('water_records');
        await txn.delete('weight_records');
        await txn.delete('sleep_records');
        await txn.delete('exercise_records');
        await txn.delete('meal_items');
        await txn.delete('goals');
        await txn.delete('memory_items');
        await txn.delete('kv', where: 'key = ?', whereArgs: [_memoryMetaKey]);
      });
    }

    // 1. 个人档案：172 cm · 男 · 2003 年 · 中度活动
    await const ProfileRepository().save(
      const Profile(
        sex: Sex.male,
        birthYear: 2003,
        heightMm: 1720,
        activity: ActivityLevel.moderate,
        dietNote: '少油清淡，对虾贝轻微过敏，不吃香菜',
      ),
    );

    // 2. 健康目标 + 进行中的「两周碳水渐降」阶段计划（从 4 天前开始，今天第 5 天）
    final planStart = today.subtract(const Duration(days: 4));
    final plan = DietPlan(
      name: '两周碳水渐降',
      startDate: DietPlan.formatDay(planStart),
      note: '保持高蛋白不掉肌，晚饭主食适当减量',
      phases: const [
        DietPlanPhase(
          title: '适应期',
          days: 3,
          kcal: 1950,
          carbsG: 190,
          proteinG: 130,
          fatG: 60,
        ),
        DietPlanPhase(
          title: '碳水渐降期',
          days: 5,
          kcal: 1780,
          carbsG: 145,
          proteinG: 140,
          fatG: 56,
        ),
        DietPlanPhase(
          title: '低碳塑形期',
          days: 4,
          kcal: 1680,
          carbsG: 115,
          proteinG: 145,
          fatG: 55,
        ),
        DietPlanPhase(
          title: '温和回碳日',
          days: 2,
          kcal: 1920,
          carbsG: 185,
          proteinG: 135,
          fatG: 55,
        ),
      ],
    );

    // 先写一条 18 天前的初始目标，再写 4 天前的当前方案，让目标变更历史也丰满真实
    await const GoalRepository().save(
      const Goals(
        type: GoalType.fat,
        targetWeightG: 61000,
        waterMl: 1800,
        kcal: 2000,
        carbsG: 200,
        proteinG: 120,
        fatG: 62,
      ),
      now: today.subtract(const Duration(days: 18)).add(const Duration(hours: 9)),
    );
    await const GoalRepository().save(
      Goals(
        type: GoalType.fat,
        targetWeightG: 60500,
        waterMl: 2000,
        kcal: 1900,
        carbsG: 180,
        proteinG: 135,
        fatG: 60,
        dietPlan: plan,
      ),
      now: planStart.add(const Duration(hours: 8, minutes: 30)),
    );

    // 3. 批量写入近 21 天生活流水（体重 / 饮水 / 睡眠 / 运动 / 饮食）
    await db.transaction((txn) async {
      // 3.1 体重（平稳小幅下降至今天 62.5 kg）
      const weightCurve = <(int, int)>[
        (20, 63600),
        (18, 63500),
        (16, 63400),
        (14, 63200),
        (12, 63300),
        (10, 63000),
        (8, 62900),
        (6, 62800),
        (4, 62700),
        (2, 62600),
        (1, 62600),
        (0, 62500),
      ];
      for (final (daysAgo, grams) in weightCurve) {
        final t = today
            .subtract(Duration(days: daysAgo))
            .add(const Duration(hours: 7, minutes: 35));
        await txn.insert('weight_records', {
          'weight_g': grams,
          'recorded_at_ms': t.millisecondsSinceEpoch,
        });
      }

      // 3.2 饮水（近 21 天自然波动，今天已记早间 600 ml 方便继续演示）
      const waterPatterns = <List<(int, int, int)>>[
        // (hour, minute, ml)
        [(8, 10, 300), (11, 20, 400), (14, 40, 450), (17, 30, 400), (20, 15, 350)],
        [(7, 50, 350), (10, 30, 350), (13, 50, 500), (16, 40, 450), (19, 50, 400)],
        [(8, 30, 250), (12, 10, 350), (15, 30, 400), (19, 10, 450)],
        [(7, 45, 300), (10, 15, 450), (13, 20, 450), (16, 10, 500), (18, 45, 450)],
        [(8, 20, 300), (11, 50, 400), (15, 10, 350), (18, 30, 450), (21, 0, 300)],
      ];
      for (var daysAgo = 20; daysAgo >= 1; daysAgo--) {
        // 留 1 天早期没记，让数据显得自然真实
        if (daysAgo == 13) continue;
        final d = today.subtract(Duration(days: daysAgo));
        final pattern = waterPatterns[daysAgo % waterPatterns.length];
        for (final (h, m, ml) in pattern) {
          final t = d.add(Duration(hours: h, minutes: m));
          await txn.insert('water_records', {
            'amount_ml': ml,
            'recorded_at_ms': t.millisecondsSinceEpoch,
          });
        }
      }
      // 今天早上两杯水（共 600 ml）
      await txn.insert('water_records', {
        'amount_ml': 250,
        'recorded_at_ms': today
            .add(const Duration(hours: 7, minutes: 45))
            .millisecondsSinceEpoch,
      });
      await txn.insert('water_records', {
        'amount_ml': 350,
        'recorded_at_ms': today
            .add(const Duration(hours: 9, minutes: 20))
            .millisecondsSinceEpoch,
      });

      // 3.3 睡眠（按起床日归属，近 19 晚，含最近备考/答辩前 2 晚略晚睡）
      const sleepSchedule = <(int, int, int, int)>[
        // (bedHour, bedMin, wakeHour, wakeMin)
        (23, 15, 7, 20),
        (23, 30, 7, 15),
        (23, 45, 7, 25),
        (23, 10, 7, 30),
        (0, 25, 7, 10), // 跨零点略晚睡
        (23, 20, 7, 20),
        (23, 50, 7, 35),
      ];
      for (var daysAgo = 19; daysAgo >= 0; daysAgo--) {
        if (daysAgo == 11) continue;
        final wakeDay = today.subtract(Duration(days: daysAgo));
        final (bh, bm, wh, wm) = daysAgo == 2
            ? (0, 40, 7, 15)
            : daysAgo == 0
            ? (23, 25, 7, 15)
            : sleepSchedule[daysAgo % sleepSchedule.length];
        final bedDay = bh >= 18
            ? wakeDay.subtract(const Duration(days: 1))
            : wakeDay;
        final bedAt = bedDay.add(Duration(hours: bh, minutes: bm));
        final wakeAt = wakeDay.add(Duration(hours: wh, minutes: wm));
        await txn.insert('sleep_records', {
          'bed_at_ms': bedAt.millisecondsSinceEpoch,
          'wake_at_ms': wakeAt.millisecondsSinceEpoch,
        });
      }

      // 3.4 运动（近 21 天 11 次规律锻炼 + 今天晨间拉伸/步行）
      const workouts = <(int, String, int, String, int, int, String?)>[
        // (daysAgo, type, minutes, intensity, hour, kcal, note)
        (19, 'run', 30, 'medium', 18, 281, '操场慢跑 5 公里'),
        (17, 'strength', 45, 'medium', 17, 236, '上肢与核心力量'),
        (15, 'walk', 40, 'easy', 20, 118, '饭后散步'),
        (13, 'run', 35, 'medium', 18, 328, '操场慢跑'),
        (11, 'ball', 50, 'medium', 16, 338, '羽毛球双打'),
        (9, 'strength', 45, 'medium', 17, 235, '下肢训练'),
        (7, 'run', 32, 'medium', 18, 298, '慢跑配速 6分'),
        (5, 'yoga', 30, 'easy', 21, 72, '拉伸放松'),
        (4, 'strength', 40, 'medium', 17, 209, '胸背力量'),
        (2, 'run', 30, 'medium', 18, 280, '夜跑 5 公里'),
        (1, 'walk', 35, 'easy', 20, 102, '校园快走'),
        (0, 'walk', 20, 'easy', 8, 58, '早间步行去教室'),
      ];
      for (final (daysAgo, type, mins, intensity, hour, kcal, note)
          in workouts) {
        final t = today
            .subtract(Duration(days: daysAgo))
            .add(Duration(hours: hour, minutes: 15));
        await txn.insert('exercise_records', {
          'type': type,
          'minutes': mins,
          'intensity': intensity,
          'started_at_ms': t.millisecondsSinceEpoch,
          'kcal': kcal,
          'note': note,
          'kcal_manual': 0,
        });
      }

      // 3.5 饮食（近 21 天丰富中餐日常记录，精准蛋白/脂肪/碳水快照）
      for (var daysAgo = 20; daysAgo >= 1; daysAgo--) {
        // 早期留 1 天未记，近 7 天保持 6/7 高覆盖（第 6 天仅记两餐，体现真实感）
        if (daysAgo == 15) continue;
        final day = today.subtract(Duration(days: daysAgo));
        final dayStr = DietPlan.formatDay(day);
        final menu = _dayMenu(daysAgo);
        var seq = 0;
        for (final item in menu) {
          seq++;
          final created = day
              .add(Duration(hours: item.hour, minutes: seq * 3))
              .millisecondsSinceEpoch;
          await txn.insert('meal_items', {
            'day': dayStr,
            'meal': item.meal.name,
            'food_id': null,
            'name': item.name,
            'grams': item.grams,
            'kcal': item.kcal,
            'protein': item.protein,
            'fat': item.fat,
            'carbs': item.carbs,
            'created_at_ms': created,
          });
        }
      }

      // 今天早餐（约 465 kcal · 碳水 49g · 蛋白 28g · 脂肪 17g），留足午晚餐演示空间
      final todayStr = DietPlan.formatDay(today);
      final todayBreakfast = <_SeedMeal>[
        const _SeedMeal(Meal.breakfast, 8, '煮鸡蛋', 100, 144, 13.3, 8.8, 2.8),
        const _SeedMeal(Meal.breakfast, 8, '纯牛奶', 250, 135, 8.0, 8.0, 8.5),
        const _SeedMeal(Meal.breakfast, 8, '全麦面包', 75, 185, 6.8, 1.2, 37.5),
      ];
      for (var i = 0; i < todayBreakfast.length; i++) {
        final m = todayBreakfast[i];
        await txn.insert('meal_items', {
          'day': todayStr,
          'meal': m.meal.name,
          'food_id': null,
          'name': m.name,
          'grams': m.grams,
          'kcal': m.kcal,
          'protein': m.protein,
          'fat': m.fat,
          'carbs': m.carbs,
          'created_at_ms': today
              .add(Duration(hours: m.hour, minutes: 5 + i * 2))
              .millisecondsSinceEpoch,
        });
      }
    });

    // 4. 分层立体记忆（L1 长期特质 + L3 有效近期情景 + 1 条已过期旧情景演示衰减）
    final memRepo = const MemoryRepository();
    await memRepo.add(
      category: MemoryCategory.healthNote,
      content: '对虾仁和贝类轻微过敏，推荐菜品时务必避开海鲜虾贝',
      source: 'demo',
      tier: MemoryTier.longTerm,
      importance: 3,
    );
    await memRepo.add(
      category: MemoryCategory.preference,
      content: '饮食偏清淡少油，不吃香菜，喜欢鸡胸肉、番茄炒蛋和清炒时蔬',
      source: 'demo',
      tier: MemoryTier.longTerm,
      importance: 3,
    );
    await memRepo.add(
      category: MemoryCategory.habit,
      content: '每周习惯在操场慢跑 2–3 次，晚饭后喜欢散步消食',
      source: 'demo',
      tier: MemoryTier.longTerm,
      importance: 2,
    );
    await memRepo.add(
      category: MemoryCategory.goalContext,
      content: '身高 172 cm，希望在不掉肌肉的前提下把体脂慢慢降下来，目标体重 60.5 kg',
      source: 'demo',
      tier: MemoryTier.longTerm,
      importance: 2,
    );
    await memRepo.add(
      category: MemoryCategory.healthNote,
      content: '这周忙着准备课程答辩，偶尔晚睡、久坐偏多，下午容易忘记喝水',
      source: 'demo',
      tier: MemoryTier.episodic,
      importance: 3,
      ttlDays: 7,
    );
    await memRepo.add(
      category: MemoryCategory.goalContext,
      content: '正在执行两周碳水渐降方案，午餐希望吃得饱但主食不过量',
      source: 'demo',
      tier: MemoryTier.episodic,
      importance: 2,
      ttlDays: 10,
    );

    // 写入 1 条已过期情景记忆（20 天前记录、6 天前到期，w = 0.0），用于验证时间衰减自动淘汰
    await _insertExpiredEpisodicMemory(db, current);
  }

  static Future<void> _insertExpiredEpisodicMemory(
    Database db,
    DateTime now,
  ) async {
    final created = now.subtract(const Duration(days: 20)).millisecondsSinceEpoch;
    final expires = now.subtract(const Duration(days: 6)).millisecondsSinceEpoch;
    final id = await db.insert('memory_items', {
      'category': MemoryCategory.healthNote.dbValue,
      'content': '上个月打羽毛球右脚踝轻微扭伤（已完全康复）',
      'source': 'demo',
      'status': 'active',
      'created_at_ms': created,
      'updated_at_ms': created,
    });
    final rows = await db.query(
      'kv',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [_memoryMetaKey],
    );
    final map = <String, dynamic>{};
    if (rows.isNotEmpty) {
      final raw = rows.first['value'] as String?;
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) => map['$k'] = v);
        }
      }
    }
    map['$id'] = {
      'tier': MemoryTier.episodic.dbValue,
      'importance': 2,
      'expires_at_ms': expires,
    };
    await db.insert('kv', {
      'key': _memoryMetaKey,
      'value': jsonEncode(map),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static List<_SeedMeal> _dayMenu(int daysAgo) {
    // 碳水渐降趋势：越靠近今天，主食克重略减、蛋白略高
    final lowerCarb = daysAgo <= 4;
    final riceG = lowerCarb ? 130.0 : 180.0;
    final riceKcal = riceG * 1.16;
    final riceCarbs = riceG * 0.256;
    final riceProt = riceG * 0.026;
    final riceFat = riceG * 0.003;

    switch (daysAgo % 4) {
      case 0:
        return [
          const _SeedMeal(Meal.breakfast, 8, '煮鸡蛋', 100, 144, 13.3, 8.8, 2.8),
          const _SeedMeal(Meal.breakfast, 8, '燕麦片', 50, 189, 7.5, 3.4, 33.4),
          const _SeedMeal(Meal.breakfast, 8, '纯牛奶', 250, 135, 8.0, 8.0, 8.5),
          _SeedMeal(Meal.lunch, 12, '米饭(熟)', riceG, riceKcal, riceProt, riceFat, riceCarbs),
          const _SeedMeal(Meal.lunch, 12, '香煎鸡胸肉', 160, 224, 39.0, 5.2, 1.5),
          const _SeedMeal(Meal.lunch, 12, '清炒西兰花', 180, 96, 7.2, 3.6, 8.4),
          const _SeedMeal(Meal.dinner, 18, '番茄炒蛋', 200, 210, 11.4, 13.2, 11.6),
          const _SeedMeal(Meal.dinner, 18, '卤牛肉', 120, 216, 34.0, 7.2, 1.2),
          const _SeedMeal(Meal.dinner, 18, '蒸红薯', 120, 108, 1.8, 0.2, 24.8),
          const _SeedMeal(Meal.snack, 16, '无糖酸奶', 150, 96, 6.2, 4.5, 7.6),
        ];
      case 1:
        return [
          const _SeedMeal(Meal.breakfast, 8, '全麦吐司', 80, 198, 7.2, 1.6, 40.0),
          const _SeedMeal(Meal.breakfast, 8, '煮鸡蛋', 100, 144, 13.3, 8.8, 2.8),
          const _SeedMeal(Meal.breakfast, 8, '无糖豆浆', 300, 93, 9.0, 4.8, 3.6),
          _SeedMeal(Meal.lunch, 12, '米饭(熟)', riceG, riceKcal, riceProt, riceFat, riceCarbs),
          const _SeedMeal(Meal.lunch, 12, '青椒肉丝', 180, 265, 19.5, 16.4, 9.5),
          const _SeedMeal(Meal.lunch, 12, '蒜蓉油麦菜', 160, 76, 2.8, 4.2, 5.6),
          const _SeedMeal(Meal.dinner, 18, '清蒸鲈鱼', 180, 198, 33.6, 6.1, 0.8),
          const _SeedMeal(Meal.dinner, 18, '嫩豆腐汤', 200, 92, 9.4, 4.4, 3.8),
          const _SeedMeal(Meal.dinner, 18, '玉米(煮)', 150, 159, 6.0, 1.8, 31.2),
          const _SeedMeal(Meal.snack, 15, '苹果', 180, 94, 0.4, 0.4, 24.3),
        ];
      case 2:
        return [
          const _SeedMeal(Meal.breakfast, 8, '煮鸡蛋', 100, 144, 13.3, 8.8, 2.8),
          const _SeedMeal(Meal.breakfast, 8, '鲜肉小包', 100, 227, 8.2, 7.6, 31.4),
          const _SeedMeal(Meal.breakfast, 8, '纯牛奶', 250, 135, 8.0, 8.0, 8.5),
          _SeedMeal(Meal.lunch, 12, '米饭(熟)', riceG, riceKcal, riceProt, riceFat, riceCarbs),
          const _SeedMeal(Meal.lunch, 12, '宫保鸡丁', 190, 298, 24.6, 15.2, 14.8),
          const _SeedMeal(Meal.lunch, 12, '清炒空心菜', 160, 74, 3.2, 3.8, 6.2),
          const _SeedMeal(Meal.dinner, 18, '鸡胸肉沙拉', 240, 252, 34.5, 8.4, 10.5),
          const _SeedMeal(Meal.dinner, 18, '紫菜蛋花汤', 220, 68, 5.2, 2.8, 5.0),
          const _SeedMeal(Meal.snack, 16, '香蕉', 120, 107, 1.3, 0.2, 26.4),
        ];
      default:
        return [
          const _SeedMeal(Meal.breakfast, 8, '杂粮馒头', 90, 205, 6.8, 1.0, 42.5),
          const _SeedMeal(Meal.breakfast, 8, '煮鸡蛋', 100, 144, 13.3, 8.8, 2.8),
          const _SeedMeal(Meal.breakfast, 8, '纯牛奶', 250, 135, 8.0, 8.0, 8.5),
          _SeedMeal(Meal.lunch, 12, '米饭(熟)', riceG, riceKcal, riceProt, riceFat, riceCarbs),
          const _SeedMeal(Meal.lunch, 12, '番茄牛腩', 200, 312, 26.4, 16.8, 12.6),
          const _SeedMeal(Meal.lunch, 12, '凉拌黄瓜', 150, 48, 1.2, 2.4, 4.8),
          const _SeedMeal(Meal.dinner, 18, '香煎鸡胸肉', 160, 224, 39.0, 5.2, 1.5),
          const _SeedMeal(Meal.dinner, 18, '清炒上海青', 180, 78, 3.2, 4.0, 6.4),
          const _SeedMeal(Meal.dinner, 18, '蒸南瓜', 150, 54, 1.1, 0.2, 12.5),
          const _SeedMeal(Meal.snack, 16, '无糖酸奶', 150, 96, 6.2, 4.5, 7.6),
        ];
    }
  }
}

class _SeedMeal {
  const _SeedMeal(
    this.meal,
    this.hour,
    this.name,
    this.grams,
    this.kcal,
    this.protein,
    this.fat,
    this.carbs,
  );

  final Meal meal;
  final int hour;
  final String name;
  final double grams;
  final double kcal;
  final double protein;
  final double fat;
  final double carbs;
}
