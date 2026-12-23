import '../profile/goal_repository.dart';
import '../profile/profile_repository.dart';
import '../weight/weight_repository.dart';
import 'assistant_client.dart';
import 'chat_repository.dart';
import 'memory_repository.dart';
import 'nutrition_rules.dart';

/// 一次对话组装出来的分层上下文及其可追溯证据。
class ContextBundle {
  const ContextBundle({
    this.promptBlock = '',
    this.usedMemoryIds = const [],
    this.usedMemoryLabels = const [],
    this.behaviorEvidenceTags = const [],
    this.greetingLine,
  });

  final String promptBlock;
  final List<int> usedMemoryIds;
  final List<String> usedMemoryLabels;
  final List<String> behaviorEvidenceTags;
  final String? greetingLine;

  MessageEvidence? toEvidence() {
    final ev = MessageEvidence(
      memoryIds: usedMemoryIds,
      memoryLabels: usedMemoryLabels,
      stats: behaviorEvidenceTags,
    );
    return ev.isEmpty ? null : ev;
  }
}

/// 四层立体上下文构建器（对应开发文档第 8 节 + 答辩架构评审定案）。
///
/// - L1 稳定身份层：基础档案 + 健康目标 + 长期特质记忆（w = 1）
/// - L2 行为画像层：本地确定性引擎自动生成的近 7 天真实生活节律（含 n/7 覆盖率）
/// - L3 近期情景层：带线性时间衰减 w = max(0, 1 - elapsed / ttl) 的近期状态
/// - L4 预算受控召回：主题匹配优先 -> importance(1–3) × w 降序 -> updatedAt 倒序，整条装入 450 字预算
class AssistantContextBuilder {
  const AssistantContextBuilder();

  static const defaultMemoryBudgetChars = 450;

  Future<String> build({
    DateTime? now,
    String userQuery = '',
    int maxMemories = 50,
  }) async {
    final bundle = await buildBundle(
      now: now,
      userQuery: userQuery,
      maxMemories: maxMemories,
    );
    return bundle.promptBlock;
  }

  Future<ContextBundle> buildBundle({
    DateTime? now,
    String userQuery = '',
    int maxMemories = 50,
    int memoryBudgetChars = defaultMemoryBudgetChars,
  }) async {
    final current = now ?? DateTime.now();
    final profile = await const ProfileRepository().load();
    final goals = await const GoalRepository().load();
    final memories = await const MemoryRepository().listActive(
      now: current,
      limit: maxMemories,
    );
    final behavior = await NutritionRules.loadBehavioralSnapshot(now: current);

    return assembleBundle(
      profile: profile,
      goals: goals,
      memories: memories,
      behavior: behavior,
      currentYear: current.year,
      now: current,
      userQuery: userQuery,
      memoryBudgetChars: memoryBudgetChars,
    );
  }

  /// 兼容旧调用的纯函数格式化入口。
  static String formatContextBlock({
    required Profile profile,
    required Goals goals,
    required List<MemoryItem> memories,
    required int currentYear,
    DateTime? now,
    String userQuery = '',
    BehavioralSnapshot behavior = BehavioralSnapshot.empty,
    int memoryBudgetChars = defaultMemoryBudgetChars,
  }) => assembleBundle(
    profile: profile,
    goals: goals,
    memories: memories,
    behavior: behavior,
    currentYear: currentYear,
    now: now ?? DateTime(currentYear),
    userQuery: userQuery,
    memoryBudgetChars: memoryBudgetChars,
  ).promptBlock;

  /// 纯函数：按 L1–L4 组装上下文与可追溯证据，便于单元测试与量化对比。
  static ContextBundle assembleBundle({
    required Profile profile,
    required Goals goals,
    required List<MemoryItem> memories,
    required BehavioralSnapshot behavior,
    required int currentYear,
    required DateTime now,
    String userQuery = '',
    int memoryBudgetChars = defaultMemoryBudgetChars,
  }) {
    final sections = <String>[];

    // L1a：个人档案
    final dietNote = profile.dietNote?.replaceAll(RegExp(r'\s+'), ' ').trim();
    final profileParts = <String>[
      if (profile.sex != null) '性别：${profile.sex == Sex.male ? '男' : '女'}',
      if (profile.birthYear != null) '年龄约 ${profile.ageIn(currentYear)} 岁',
      if (profile.heightMm != null) '身高 ${formatHeight(profile.heightMm!)} cm',
      if (profile.activity != null) '活动水平：${profile.activity!.label}',
      if (dietNote != null && dietNote.isNotEmpty) '饮食备注：$dietNote',
    ];
    if (profileParts.isNotEmpty) {
      sections.add('个人档案：${profileParts.join('；')}');
    }

    // L1b：健康目标与当日生效营养方案
    final eff = goals.nutritionFor(now);
    final goalParts = <String>[
      if (goals.type != null) '方向：${goals.type!.label}',
      if (goals.targetWeightG != null)
        '目标体重 ${WeightRepository.formatGrams(goals.targetWeightG!)} kg',
      if (goals.waterMl != null) '每日饮水目标 ${goals.waterMl} ml',
      if (eff.displayKcal != null) '今日热量目标 ${eff.displayKcal} kcal',
      if (eff.carbsG != null) '碳水 ${eff.carbsG} g',
      if (eff.proteinG != null) '蛋白 ${eff.proteinG} g',
      if (eff.fatG != null) '脂肪 ${eff.fatG} g',
      if (eff.activePhase != null)
        '当前饮食计划：${eff.activePhase!.plan.name}（${eff.activePhase!.phase.title}，第 ${eff.activePhase!.dayInPlan}/${eff.activePhase!.totalDays} 天）',
    ];
    if (goalParts.isNotEmpty) {
      sections.add('健康目标：${goalParts.join('；')}');
    }

    // L1c + L3 + L4：分层记忆排序 + 450 字整条装入预算
    final selected = selectMemoriesForPrompt(
      memories: memories,
      now: now,
      userQuery: userQuery,
      budgetChars: memoryBudgetChars,
    );

    final usedIds = <int>[];
    final usedLabels = <String>[];
    if (selected.isNotEmpty) {
      final grouped = <MemoryCategory, List<String>>{};
      for (final m in selected) {
        final text = m.content.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (text.isEmpty) continue;
        usedIds.add(m.id);
        final tag = m.tier == MemoryTier.episodic
            ? '${m.category.label}·近期'
            : m.category.label;
        usedLabels.add('[$tag] $text');
        final suffix = m.tier == MemoryTier.episodic ? '（近期情景）' : '';
        grouped.putIfAbsent(m.category, () => []).add('$text$suffix');
      }
      if (grouped.isNotEmpty) {
        final lines = <String>['长期记忆：'];
        for (final category in MemoryCategory.values) {
          final items = grouped[category];
          if (items == null || items.isEmpty) continue;
          lines.add('- ${category.label}：${items.join('；')}');
        }
        sections.add(lines.join('\n'));
      }
    }

    // L2：近 7 天真实行为画像
    if (behavior.summaryForPrompt.trim().isNotEmpty) {
      sections.add(behavior.summaryForPrompt.trim());
    }

    // 空会话主动问候：优先结合近期情景 + 行为画像
    String? greeting = behavior.greetingLine;
    final activeEpisodic = selected
        .where((m) => m.tier == MemoryTier.episodic)
        .firstOrNull;
    if (activeEpisodic != null) {
      final ep = activeEpisodic.content.trim();
      greeting = greeting == null
          ? '记得你最近提到“$ep”，今天状态怎么样？随时跟我说。'
          : '记得你最近“$ep”；$greeting';
    }

    return ContextBundle(
      promptBlock: sections.join('\n'),
      usedMemoryIds: List.unmodifiable(usedIds),
      usedMemoryLabels: List.unmodifiable(usedLabels),
      behaviorEvidenceTags: behavior.evidenceTags,
      greetingLine: greeting,
    );
  }

  /// L4 召回排序算法（确定性、整条装入、不截断半条）：
  /// 1. 过滤空白与已过期（w <= 0）的记忆；
  /// 2. 主题相关性匹配优先（命中当前问题关键词或对应类别）；
  /// 3. 按 `importance(1–3) × w` 降序；
  /// 4. 平局按 `updatedAt` 倒序、`id` 倒序；
  /// 5. 逐条装入 `budgetChars`（默认 450 字），单条超额跳过、不截半条。
  static List<MemoryItem> selectMemoriesForPrompt({
    required List<MemoryItem> memories,
    required DateTime now,
    String userQuery = '',
    int budgetChars = defaultMemoryBudgetChars,
  }) {
    final query = userQuery.trim().toLowerCase();
    final matchedCats = _matchedCategories(query);

    final scored = <({MemoryItem item, int order, bool topicHit, double score})>[];
    for (var i = 0; i < memories.length; i++) {
      final m = memories[i];
      final text = m.content.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      final w = m.freshnessWeight(now);
      if (w <= 0) continue;
      final hit = query.isNotEmpty &&
          (matchedCats.contains(m.category) || _sharesKeyword(query, text));
      scored.add((item: m, order: i, topicHit: hit, score: m.importance * w));
    }

    scored.sort((a, b) {
      if (a.topicHit != b.topicHit) return a.topicHit ? -1 : 1;
      final scoreCmp = b.score.compareTo(a.score);
      if (scoreCmp != 0) return scoreCmp;
      final timeCmp = b.item.updatedAt.compareTo(a.item.updatedAt);
      if (timeCmp != 0) return timeCmp;
      return a.order.compareTo(b.order);
    });

    final kept = <MemoryItem>[];
    var usedChars = 0;
    for (final entry in scored) {
      final len = entry.item.content.replaceAll(RegExp(r'\s+'), ' ').trim().runes.length;
      if (usedChars + len > budgetChars) continue;
      kept.add(entry.item);
      usedChars += len;
    }
    return kept;
  }

  static Set<MemoryCategory> _matchedCategories(String lowerQuery) {
    if (lowerQuery.isEmpty) return const {};
    final cats = <MemoryCategory>{};
    if (RegExp(r'吃|饭|餐|菜|肉|蛋白|热量|食物|忌口|口味').hasMatch(lowerQuery)) {
      cats.add(MemoryCategory.preference);
      cats.add(MemoryCategory.healthNote);
    }
    if (RegExp(r'睡|熬夜|运动|跑|作息|习惯|水|锻炼').hasMatch(lowerQuery)) {
      cats.add(MemoryCategory.habit);
      cats.add(MemoryCategory.healthNote);
    }
    if (RegExp(r'过敏|痛|酸|不舒服|胃|膝盖|病|药').hasMatch(lowerQuery)) {
      cats.add(MemoryCategory.healthNote);
    }
    if (RegExp(r'目标|减重|减脂|增肌|考试|备考|计划').hasMatch(lowerQuery)) {
      cats.add(MemoryCategory.goalContext);
    }
    return cats;
  }

  static bool _sharesKeyword(String lowerQuery, String content) {
    final lowerContent = content.toLowerCase();
    if (lowerContent.length >= 2 && lowerQuery.contains(lowerContent)) {
      return true;
    }
    // 2-gram 中文短词重叠检测（纯本地 0 依赖）
    for (var i = 0; i + 2 <= lowerContent.length; i++) {
      final gram = lowerContent.substring(i, i + 2);
      if (RegExp(r'^[\u4e00-\u9fa5]{2}$').hasMatch(gram) &&
          lowerQuery.contains(gram)) {
        return true;
      }
    }
    return false;
  }

  /// 当前会话的滑窗裁剪，避免上下文 token 无限膨胀。
  static List<ChatMessage> trimHistory(
    List<ChatMessage> messages, {
    int maxMessages = 16,
  }) {
    if (maxMessages <= 0) return const [];
    final valid = messages
        .where((m) => m.content.trim().isNotEmpty)
        .toList(growable: false);
    if (valid.length <= maxMessages) return valid;
    return valid.sublist(valid.length - maxMessages);
  }
}
