import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/assistant/assistant_tools.dart';
import 'package:lifelens/features/assistant/chat_repository.dart';
import 'package:lifelens/features/assistant/context_builder.dart';
import 'package:lifelens/features/assistant/fast_path.dart';
import 'package:lifelens/features/assistant/memory_repository.dart';
import 'package:lifelens/features/assistant/nutrition_rules.dart';
import 'package:lifelens/features/assistant/tool_router.dart';
import 'package:lifelens/features/food/food_repository.dart';
import 'package:lifelens/features/profile/goal_repository.dart';
import 'package:lifelens/features/profile/profile_repository.dart';
import 'package:lifelens/features/sleep/sleep_repository.dart';
import 'package:lifelens/features/trends/trend_stats.dart';
import 'package:lifelens/features/water/water_repository.dart';

void main() {
  group('L1–L4 立体分层记忆与衰减预算算法', () {
    final now = DateTime(2026, 12, 23, 12, 0);

    test('线性时间衰减公式 w = max(0, 1 - elapsed / ttl) 准确验算', () {
      final longTerm = MemoryItem(
        id: 1,
        category: MemoryCategory.preference,
        content: '不吃鸡胸肉',
        source: 'chat',
        createdAt: now.subtract(const Duration(days: 60)),
        updatedAt: now.subtract(const Duration(days: 60)),
        tier: MemoryTier.longTerm,
        importance: 2,
      );
      expect(longTerm.freshnessWeight(now), 1.0);

      final halfFresh = MemoryItem(
        id: 2,
        category: MemoryCategory.habit,
        content: '这周备考熬夜',
        source: 'chat',
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now.subtract(const Duration(days: 5)),
        tier: MemoryTier.episodic,
        importance: 2,
        expiresAt: now.add(const Duration(days: 5)),
      );
      expect(halfFresh.freshnessWeight(now), closeTo(0.5, 0.001));

      final expired = MemoryItem(
        id: 3,
        category: MemoryCategory.healthNote,
        content: '上个月感冒',
        source: 'chat',
        createdAt: now.subtract(const Duration(days: 10)),
        updatedAt: now.subtract(const Duration(days: 10)),
        tier: MemoryTier.episodic,
        importance: 3,
        expiresAt: now.subtract(const Duration(hours: 1)),
      );
      expect(expired.freshnessWeight(now), 0.0);
      expect(expired.isExpired(now), isTrue);
    });

    test('召回排序：跳过过期，主题优先，再按 importance×w 与时间倒序，整条装入预算', () {
      final items = [
        MemoryItem(
          id: 1,
          category: MemoryCategory.habit,
          content: '周末喜欢骑车',
          source: 'chat',
          createdAt: now.subtract(const Duration(days: 2)),
          updatedAt: now.subtract(const Duration(days: 2)),
          importance: 2,
        ),
        MemoryItem(
          id: 2,
          category: MemoryCategory.preference,
          content: '对虾过敏不能吃海鲜',
          source: 'chat',
          createdAt: now.subtract(const Duration(days: 5)),
          updatedAt: now.subtract(const Duration(days: 5)),
          importance: 3,
        ),
        MemoryItem(
          id: 3,
          category: MemoryCategory.preference,
          content: '午饭偏爱清淡少油',
          source: 'chat',
          createdAt: now.subtract(const Duration(days: 1)),
          updatedAt: now.subtract(const Duration(days: 1)),
          importance: 2,
        ),
        MemoryItem(
          id: 4,
          category: MemoryCategory.preference,
          content: '早饭喜欢豆浆油条',
          source: 'chat',
          createdAt: now.subtract(const Duration(days: 3)),
          updatedAt: now.subtract(const Duration(days: 3)),
          importance: 2,
        ),
        MemoryItem(
          id: 5,
          category: MemoryCategory.healthNote,
          content: '上月旧伤已好',
          source: 'chat',
          createdAt: now.subtract(const Duration(days: 10)),
          updatedAt: now.subtract(const Duration(days: 10)),
          tier: MemoryTier.episodic,
          importance: 3,
          expiresAt: now.subtract(const Duration(days: 1)),
        ),
      ];

      final selected = AssistantContextBuilder.selectMemoriesForPrompt(
        memories: items,
        now: now,
        userQuery: '中午吃什么好？',
        budgetChars: 18,
      );

      // 过期 #5 被过滤；“中午吃什么”命中饮食类别，#2(imp=3) 排第一，#3(imp=2, 较新) 排第二，
      // 合计 9+8=17 字 <= 18，后续条目整条丢弃不截半条
      expect(selected.map((m) => m.id).toList(), [2, 3]);
    });

    test('分层上下文压缩率：模拟 40 条长聊天 vs 分层记忆显著降低上下文体积', () {
      final rawHistoryChars = List.generate(
        40,
        (i) => '用户第 $i 轮聊了很多饮食和生活细节，包括今天吃了牛肉面鸡蛋牛奶还有下午散步的感受。'
            '助手回复了一段两百字左右的健康饮食搭配建议和作息提醒内容。',
      ).join('\n').length;

      final memories = List.generate(
        15,
        (i) => MemoryItem(
          id: i + 1,
          category: MemoryCategory.values[i % 4],
          content: '个人长期健康特征与习惯条目编号$i，平时饮食偏清淡注重蛋白质均衡搭配',
          source: 'chat',
          createdAt: now.subtract(Duration(days: i)),
          updatedAt: now.subtract(Duration(days: i)),
          importance: (i % 3) + 1,
        ),
      );
      final bundle = AssistantContextBuilder.assembleBundle(
        profile: const Profile(sex: Sex.male, birthYear: 2002, heightMm: 1760),
        goals: const Goals(type: GoalType.fat, waterMl: 2000),
        memories: memories,
        behavior: BehavioralSnapshot.empty,
        currentYear: 2026,
        now: now,
        userQuery: '今天中午吃什么',
      );

      final ratio = 1 - (bundle.promptBlock.length / rawHistoryChars);
      expect(ratio, greaterThan(0.75));
      expect(bundle.usedMemoryIds, isNotEmpty);
    });
  });

  group('L2 近 7 天行为画像与确定性规则预检', () {
    test('严守 n/7 覆盖率、缺记不补零、营养缺项日不混入蛋白均值、去数字味问候', () {
      final today = DateTime(2026, 12, 23);
      final range = DayRange.lastDays(7, today: today);
      final meals = [
        MealItem(
          id: 1,
          day: range.days[4],
          meal: Meal.breakfast,
          name: '水煮鸡蛋',
          grams: 100,
          nutrients: const Nutrients(kcal: 144, protein: 13, fat: 9, carbs: 1),
          createdAt: range.days[4],
        ),
        MealItem(
          id: 2,
          day: range.days[5],
          meal: Meal.breakfast,
          name: '水煮鸡蛋',
          grams: 100,
          nutrients: const Nutrients(kcal: 144, protein: 13, fat: 9, carbs: 1),
          createdAt: range.days[5],
        ),
        MealItem(
          id: 3,
          day: range.days[6],
          meal: Meal.lunch,
          name: '未知汤面',
          grams: 300,
          nutrients: const Nutrients(kcal: null, protein: null, fat: null, carbs: null),
          createdAt: range.days[6],
        ),
      ];
      final waters = [
        WaterRecord(id: 1, amountMl: 1200, recordedAt: range.days[5]),
        WaterRecord(id: 2, amountMl: 1000, recordedAt: range.days[6]),
      ];
      final sleeps = [
        SleepRecord(
          id: 1,
          bedAt: range.days[5].subtract(const Duration(hours: 1)),
          wakeAt: range.days[5].add(const Duration(hours: 5)),
        ),
        SleepRecord(
          id: 2,
          bedAt: range.days[6].subtract(const Duration(hours: 1)),
          wakeAt: range.days[6].add(const Duration(hours: 5)),
        ),
      ];

      final snap = NutritionRules.buildBehavioralSnapshot(
        range: range,
        meals: meals,
        waters: waters,
        sleeps: sleeps,
        exercises: const [],
        weights: const [],
        goals: const Goals(waterMl: 2000),
      );

      expect(snap.hasAnyData, isTrue);
      expect(snap.summaryForPrompt, contains('3/7 天'));
      expect(snap.summaryForPrompt, contains('水煮鸡蛋'));
      // 第 6 天蛋白缺失，不混入蛋白均值，仅用 2/7 完整日算得 13.0 g
      expect(snap.summaryForPrompt, contains('13.0 g（2/7 天）'));
      expect(snap.ruleInsights.join(' '), contains('覆盖率'));
      expect(snap.ruleInsights.join(' '), contains('下限'));
      expect(snap.greetingLine, isNotNull);
      // 问候语生活化，不暴露冰冷精确克数/次数
      expect(snap.greetingLine!, isNot(contains('13 g')));
      expect(snap.greetingLine!, isNot(contains('2/7')));
    });
  });

  group('弱模型增强：智能按需工具裁剪、快路径与容错解析', () {
    test('单意图显著裁剪 Schema 字符数，指代/复合句自动回退全量 35 工具', () {
      final all = assistantToolDefinitions();

      final waterDecision = ToolRouter.route(
        userText: '我刚才喝了300ml水',
        allTools: all,
      );
      // 包含“刚才”指代，必须安全回退全量
      expect(waterDecision.isPruned, isFalse);
      expect(waterDecision.selectedCount, 35);

      final simpleWater = ToolRouter.route(
        userText: '喝了300ml水',
        allTools: all,
      );
      expect(simpleWater.isPruned, isTrue);
      expect(simpleWater.selectedCount, lessThanOrEqualTo(10));
      expect(simpleWater.savedRatio, greaterThan(0.70));

      final simpleFood = ToolRouter.route(
        userText: '早饭吃了两个鸡蛋',
        allTools: all,
      );
      expect(simpleFood.isPruned, isTrue);
      expect(simpleFood.selectedCount, lessThanOrEqualTo(12));
      expect(simpleFood.savedRatio, greaterThan(0.55));
    });

    test('本地快路径命中明确查账白名单（不限会话是否为空），放行模糊泛化与复杂追问', () {
      expect(
        LocalFastPath.matchIntent('今天喝了多少水？', isEmptySession: true),
        'water_today',
      );
      expect(
        LocalFastPath.matchIntent('今天喝了多少水？', isEmptySession: false),
        'water_today',
      );
      expect(
        LocalFastPath.matchIntent('我今天喝了多少水', isEmptySession: false),
        'water_today',
      );
      // 泛化短句“今天喝了多少”仅空会话命中，非空会话防误截
      expect(
        LocalFastPath.matchIntent('今天喝了多少', isEmptySession: true),
        'water_today',
      );
      expect(
        LocalFastPath.matchIntent('今天喝了多少', isEmptySession: false),
        isNull,
      );
      expect(
        LocalFastPath.matchIntent('今天喝了多少水，够不够？', isEmptySession: true),
        isNull,
      );
      expect(
        LocalFastPath.matchIntent('今日汇总', isEmptySession: false),
        'summary_today',
      );
      expect(
        LocalFastPath.matchIntent('今天吃了多少', isEmptySession: false),
        'food_today',
      );
    });

    test('弱模型参数容错：支持带单位字符串与中文餐次，兼容情景记忆确认卡', () async {
      final water = await buildAction('add_water_record', {
        'amount_ml': '250ml',
      });
      expect(water!.requiresConfirmation, isTrue);
      expect(water.description, '新增饮水 250ml');

      final episodic = await buildAction('propose_memory', {
        'category': 'habit',
        'content': '这周备考熬夜',
        'tier': 'episodic',
        'ttl_days': '10天',
      });
      expect(episodic!.requiresConfirmation, isTrue);
      expect(episodic.description, contains('近期情景'));
      expect(episodic.description, contains('10 天有效'));
    });

    test('actions_json 编码与旧版纯字符串数组 100% 向下兼容', () {
      final legacy = ChatRepository.decodeActionsAndEvidence(
        '["新增饮水 200ml","删除体重记录"]',
      );
      expect(legacy.actions, ['新增饮水 200ml', '删除体重记录']);
      expect(legacy.evidence, isNull);

      final encoded = ChatRepository.encodeActionsAndEvidence(
        const ['新增饮水 200ml'],
        const MessageEvidence(
          memoryIds: [2],
          memoryLabels: ['[饮食偏好] 不吃鸡胸肉'],
          stats: ['近 7 天饮水(5/7天)'],
        ),
      );
      final parsed = ChatRepository.decodeActionsAndEvidence(encoded);
      expect(parsed.actions, ['新增饮水 200ml']);
      expect(parsed.evidence, isNotNull);
      expect(parsed.evidence!.memoryIds, [2]);
      expect(parsed.evidence!.stats, ['近 7 天饮水(5/7天)']);
    });
  });
}
