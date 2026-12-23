import 'dart:convert';

/// 按意图智能裁剪工具集合的决策结果（含可量化压缩指标）。
class ToolRouteDecision {
  const ToolRouteDecision({
    required this.tools,
    required this.isPruned,
    required this.reason,
    required this.fullCount,
    required this.selectedCount,
    required this.fullSchemaChars,
    required this.selectedSchemaChars,
  });

  final List<Map<String, dynamic>> tools;
  final bool isPruned;
  final String reason;
  final int fullCount;
  final int selectedCount;
  final int fullSchemaChars;
  final int selectedSchemaChars;

  double get savedRatio => fullSchemaChars == 0
      ? 0.0
      : (fullSchemaChars - selectedSchemaChars) / fullSchemaChars;
}

/// 智能按需工具路由器：
/// 明确命中一至两个模块时，保留对应模块和近期工具的依赖组。
class ToolRouter {
  const ToolRouter._();

  static const _alwaysKeep = <String>{'list_memories', 'propose_memory'};

  static const _groups = <String, Set<String>>{
    'food': {
      'search_foods',
      'find_food_record',
      'add_food_record',
      'update_food_record',
      'delete_food_record',
      'add_custom_food',
      'list_meal_templates',
      'apply_meal_template',
    },
    'water': {
      'find_water_record',
      'add_water_record',
      'update_water_record',
      'delete_water_record',
    },
    'weight': {
      'find_weight_record',
      'add_weight_record',
      'update_weight_record',
      'delete_weight_record',
    },
    'exercise': {
      'find_exercise_record',
      'add_custom_exercise',
      'add_exercise_record',
      'update_exercise_record',
      'delete_exercise_record',
    },
    'sleep': {
      'find_sleep_record',
      'add_sleep_record',
      'update_sleep_record',
      'delete_sleep_record',
    },
    'stats': {'get_daily_summary', 'get_date_range_stats', 'get_goal'},
    'goal_profile': {'get_goal', 'set_goal', 'get_profile', 'update_profile'},
    'memory': {
      'list_memories',
      'propose_memory',
      'update_memory',
      'delete_memory',
    },
  };

  /// 指代或复合追问触发词：命中时优先保召回，自动回退全量工具。
  static const _ambiguousTokens = <String>[
    '刚才',
    '刚刚',
    '上一条',
    '那条',
    '那个',
    '这个',
    '这条',
    '上次',
    '顺便',
    '也记',
    '也帮我',
    '再帮我',
    '再查',
    '再记',
    '一起',
    '全部',
    '都帮我',
    '全都',
    '另外',
    '然后',
    '同时',
    '还有',
    '以及',
  ];

  static const _groupKeywords = <String, List<String>>{
    'food': [
      '吃',
      '早饭',
      '早餐',
      '午饭',
      '午餐',
      '晚饭',
      '晚餐',
      '加餐',
      '夜宵',
      '饮食',
      '热量',
      '卡路里',
      '蛋白',
      '碳水',
      '脂肪',
      '鸡蛋',
      '牛奶',
      '米饭',
      '面条',
      '菜',
      '肉',
      '水果',
      '面包',
      '套餐',
      '组合',
      '模板',
      '食物',
    ],
    'water': ['水', '饮水', '喝', 'ml', '毫升', '半升', '一升'],
    'weight': ['体重', '体脂', '斤', '公斤', '千克', 'kg', '称了', '瘦了', '胖了'],
    'exercise': [
      '运动',
      '跑',
      '走',
      '步',
      '骑车',
      '游泳',
      '健身',
      '撸铁',
      '力量',
      '瑜伽',
      '跳绳',
      '打球',
      '羽毛球',
      '篮球',
      '锻炼',
    ],
    'sleep': ['睡', '熬夜', '起床', '醒', '失眠', '午睡', '作息', '通宵'],
    'stats': [
      '统计',
      '汇总',
      '总结',
      '趋势',
      '最近',
      '这周',
      '本周',
      '七天',
      '7天',
      '30天',
      '够不够',
      '够吗',
      '怎么样',
      '分析',
      '达标',
      '均',
      '记录了什么',
      '对比',
      '比较',
    ],
    'goal_profile': [
      '目标',
      '减重',
      '减脂',
      '增肌',
      '计划',
      '方案',
      '渐降',
      '碳循环',
      '大卡',
      '配比',
      '碳蛋脂',
      '档案',
      '身高',
      '性别',
      '年龄',
      '出生',
      '活动水平',
      '饮食备注',
    ],
    'memory': ['记住', '别推荐', '不喜欢', '不吃', '过敏', '忌口', '记忆', '忘掉', '遗忘'],
  };

  static ToolRouteDecision route({
    required String userText,
    List<String> recentToolNames = const [],
    required List<Map<String, dynamic>> allTools,
  }) {
    final fullChars = jsonEncode(allTools).length;
    final clean = userText.trim();
    final lower = clean.toLowerCase();

    ToolRouteDecision fallback(String reason) => ToolRouteDecision(
      tools: allTools,
      isPruned: false,
      reason: reason,
      fullCount: allTools.length,
      selectedCount: allTools.length,
      fullSchemaChars: fullChars,
      selectedSchemaChars: fullChars,
    );

    if (clean.isEmpty) return fallback('空输入回退全量');
    if (clean.runes.length > 60) return fallback('长句复合意图回退全量');
    for (final token in _ambiguousTokens) {
      if (clean.contains(token)) return fallback('含指代或复合追问“$token”回退全量');
    }

    final matchedGroups = <String>{};
    for (final entry in _groupKeywords.entries) {
      for (final kw in entry.value) {
        if (lower.contains(kw)) {
          matchedGroups.add(entry.key);
          break;
        }
      }
    }

    if (matchedGroups.isEmpty) return fallback('未命中明确模块回退全量');
    if (matchedGroups.length >= 3) {
      return fallback('跨多模块(${matchedGroups.length})回退全量');
    }

    final allowed = <String>{..._alwaysKeep};
    for (final g in matchedGroups) {
      allowed.addAll(_groups[g] ?? const {});
    }
    // 并入上一轮使用过的工具所属整组，确保连续对话不断链
    for (final recent in recentToolNames) {
      final groups = _groups.values.where((group) => group.contains(recent));
      if (groups.isEmpty) return fallback('近期工具所属模块未知');
      for (final group in groups) {
        allowed.addAll(group);
      }
    }

    final selected = <Map<String, dynamic>>[];
    for (final def in allTools) {
      final name = _toolName(def);
      if (name == null) return fallback('工具定义缺少名称');
      if (allowed.contains(name)) selected.add(def);
    }

    final selectedChars = jsonEncode(selected).length;
    return ToolRouteDecision(
      tools: selected,
      isPruned: true,
      reason: '命中 ${matchedGroups.join('+')}',
      fullCount: allTools.length,
      selectedCount: selected.length,
      fullSchemaChars: fullChars,
      selectedSchemaChars: selectedChars,
    );
  }

  static String? _toolName(Map<String, dynamic> def) {
    final fn = def['function'];
    final name = fn is Map ? fn['name'] : def['name'];
    return name is String && name.isNotEmpty ? name : null;
  }
}
