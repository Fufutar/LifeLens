import 'dart:convert';

import '../exercise/exercise_repository.dart';
import '../food/food_repository.dart';
import '../profile/goal_repository.dart';
import '../profile/profile_repository.dart';
import '../sleep/sleep_repository.dart';
import '../trends/trend_stats.dart';
import '../water/water_repository.dart';
import '../weight/weight_repository.dart';
import 'memory_repository.dart';
import 'nutrition_rules.dart';

/// 一个待执行或待确认的工具动作。
class AgentToolAction {
  const AgentToolAction({
    required this.name,
    required this.args,
    required this.description,
    this.requiresConfirmation = false,
  });

  final String name;
  final Map<String, dynamic> args;

  /// 展示给用户的动作说明。
  final String description;
  final bool requiresConfirmation;
}

/// 助手工具只调用仓储层。
List<Map<String, dynamic>> assistantToolDefinitions() => [
  // ---- 饮食 ----
  _function(
    'search_foods',
    '在食物库里搜索食物，拿到 food_id。返回 id、名称、每 100g 的营养和是否自定义食物。',
    {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'description': '食物名称，例如 鸡蛋、牛肉面'},
        'limit': {'type': 'integer', 'description': '最多返回条数，默认 6'},
      },
      'required': ['query'],
    },
  ),
  _function(
    'find_food_record',
    '按名称查找用户最近的饮食记录，或直接列出最近记录，用于定位要修改、删除的记录。',
    {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'description': '食物名称；留空则返回最近记录'},
        'limit': {'type': 'integer', 'description': '最多返回条数，默认 8'},
      },
    },
  ),
  _function(
    'add_food_record',
    '新增一条饮食记录。food_id 一般先通过 search_foods 拿到；没有 food_id 时可用 query 自动找最匹配的食物。',
    {
      'type': 'object',
      'properties': {
        'food_id': {'type': 'integer'},
        'query': {'type': 'string', 'description': '食物名称，food_id 缺失时用来查找'},
        'grams': {'type': 'number'},
        'meal': {'type': 'string', 'enum': ['breakfast', 'lunch', 'dinner', 'snack']},
        'day': {'type': 'string', 'description': 'YYYY-MM-DD，默认今天'},
      },
      'required': ['grams'],
    },
  ),
  _function(
    'update_food_record',
    '修改一条已存在的饮食记录：可以改食物种类、克数、餐次或日期。record_id 必须先通过 find_food_record 查出来。',
    {
      'type': 'object',
      'properties': {
        'record_id': {'type': 'integer'},
        'food_id': {'type': 'integer'},
        'query': {'type': 'string', 'description': '新食物名称，food_id 缺失时用来查找'},
        'grams': {'type': 'number'},
        'meal': {'type': 'string', 'enum': ['breakfast', 'lunch', 'dinner', 'snack']},
        'day': {'type': 'string', 'description': 'YYYY-MM-DD'},
      },
      'required': ['record_id'],
    },
  ),
  _function(
    'delete_food_record',
    '删除一条饮食记录。record_id 必须先通过 find_food_record 查出来。',
    {
      'type': 'object',
      'properties': {
        'record_id': {'type': 'integer'},
      },
      'required': ['record_id'],
    },
  ),
  _function(
    'add_custom_food',
    '新建一个用户自定义食物。营养按每 100g 填写，热量必填，其余可空。',
    {
      'type': 'object',
      'properties': {
        'name': {'type': 'string'},
        'kcal': {'type': 'number', 'description': '每 100g 热量'},
        'protein': {'type': 'number'},
        'fat': {'type': 'number'},
        'carbs': {'type': 'number'},
        'serving_g': {'type': 'number'},
        'serving_name': {'type': 'string'},
      },
      'required': ['name', 'kcal'],
    },
  ),
  // ---- 饮水 ----
  _function(
    'find_water_record',
    '查找用户最近的饮水记录，用于定位要修改、删除的记录。可指定日期。',
    {
      'type': 'object',
      'properties': {
        'day': {'type': 'string', 'description': 'YYYY-MM-DD，可选'},
        'limit': {'type': 'integer'},
      },
    },
  ),
  _function(
    'add_water_record',
    '新增一条饮水记录。',
    {
      'type': 'object',
      'properties': {
        'amount_ml': {'type': 'integer', 'description': '毫升，1–5000'},
        'recorded_at': {'type': 'string', 'description': 'ISO 时间，默认现在'},
      },
      'required': ['amount_ml'],
    },
  ),
  _function(
    'update_water_record',
    '修改一条饮水记录的毫升数。record_id 必须先通过 find_water_record 查出来。',
    {
      'type': 'object',
      'properties': {
        'record_id': {'type': 'integer'},
        'amount_ml': {'type': 'integer'},
      },
      'required': ['record_id', 'amount_ml'],
    },
  ),
  _function(
    'delete_water_record',
    '删除一条饮水记录。record_id 必须先通过 find_water_record 查出来。',
    {
      'type': 'object',
      'properties': {'record_id': {'type': 'integer'}},
      'required': ['record_id'],
    },
  ),
  // ---- 体重 ----
  _function(
    'find_weight_record',
    '查找用户最近的体重记录，用于定位要修改、删除的记录。',
    {
      'type': 'object',
      'properties': {
        'limit': {'type': 'integer'},
      },
    },
  ),
  _function(
    'add_weight_record',
    '新增一条体重记录。',
    {
      'type': 'object',
      'properties': {
        'kilograms': {'type': 'number', 'description': '千克，20–500'},
        'recorded_at': {'type': 'string', 'description': 'ISO 时间，默认现在'},
      },
      'required': ['kilograms'],
    },
  ),
  _function(
    'update_weight_record',
    '修改一条体重记录的千克数。record_id 必须先通过 find_weight_record 查出来。',
    {
      'type': 'object',
      'properties': {
        'record_id': {'type': 'integer'},
        'kilograms': {'type': 'number'},
      },
      'required': ['record_id', 'kilograms'],
    },
  ),
  _function(
    'delete_weight_record',
    '删除一条体重记录。record_id 必须先通过 find_weight_record 查出来。',
    {
      'type': 'object',
      'properties': {'record_id': {'type': 'integer'}},
      'required': ['record_id'],
    },
  ),
  // ---- 运动 ----
  _function(
    'find_exercise_record',
    '查找用户最近的运动记录，用于定位要修改、删除的记录。可指定日期。',
    {
      'type': 'object',
      'properties': {
        'day': {'type': 'string', 'description': 'YYYY-MM-DD，可选'},
        'limit': {'type': 'integer'},
      },
    },
  ),
  _function(
    'add_custom_exercise',
    '新建一个自定义运动，例如“羽毛球双打 按分钟 6”。mode 为 per_minute 或 per_session。',
    {
      'type': 'object',
      'properties': {
        'name': {'type': 'string'},
        'mode': {'type': 'string', 'enum': ['per_minute', 'per_session']},
        'value': {'type': 'number', 'description': '每分钟 kcal 或每次 kcal'},
      },
      'required': ['name', 'mode', 'value'],
    },
  ),
  _function(
    'add_exercise_record',
    '新增一条运动记录。type 从 walk/run/cycle/swim/strength/ball/yoga/rope/other 里选；intensity 从 easy/medium/hard 里选。',
    {
      'type': 'object',
      'properties': {
        'type': {'type': 'string', 'enum': ['walk', 'run', 'cycle', 'swim', 'strength', 'ball', 'yoga', 'rope', 'other']},
        'minutes': {'type': 'integer'},
        'intensity': {'type': 'string', 'enum': ['easy', 'medium', 'hard']},
        'started_at': {'type': 'string', 'description': 'ISO 时间，默认现在'},
        'kcal': {'type': 'integer', 'description': '用户手填消耗，可选'},
        'note': {'type': 'string'},
        'custom_id': {'type': 'integer', 'description': '自定义运动 id，可选'},
      },
      'required': ['type', 'minutes', 'intensity'],
    },
  ),
  _function(
    'update_exercise_record',
    '修改一条运动记录：可改类型、时长、强度、开始时间、消耗、备注或自定义运动。record_id 必须先通过 find_exercise_record 查出来。',
    {
      'type': 'object',
      'properties': {
        'record_id': {'type': 'integer'},
        'type': {'type': 'string', 'enum': ['walk', 'run', 'cycle', 'swim', 'strength', 'ball', 'yoga', 'rope', 'other']},
        'minutes': {'type': 'integer'},
        'intensity': {'type': 'string', 'enum': ['easy', 'medium', 'hard']},
        'started_at': {'type': 'string'},
        'kcal': {'type': 'integer'},
        'note': {'type': 'string'},
        'custom_id': {'type': 'integer'},
      },
      'required': ['record_id'],
    },
  ),
  _function(
    'delete_exercise_record',
    '删除一条运动记录。record_id 必须先通过 find_exercise_record 查出来。',
    {
      'type': 'object',
      'properties': {'record_id': {'type': 'integer'}},
      'required': ['record_id'],
    },
  ),
  // ---- 睡眠 ----
  _function(
    'find_sleep_record',
    '查找用户最近的睡眠记录，用于定位要修改、删除的记录。可指定醒来日期。',
    {
      'type': 'object',
      'properties': {
        'day': {'type': 'string', 'description': '醒来那天 YYYY-MM-DD，可选'},
        'limit': {'type': 'integer'},
      },
    },
  ),
  _function(
    'add_sleep_record',
    '新增一条睡眠记录。bed_at 和 wake_at 都是 ISO 时间，跨午夜时 bed_at 在前一天。',
    {
      'type': 'object',
      'properties': {
        'bed_at': {'type': 'string'},
        'wake_at': {'type': 'string'},
      },
      'required': ['bed_at', 'wake_at'],
    },
  ),
  _function(
    'update_sleep_record',
    '修改一条睡眠记录的入睡/起床时间。record_id 必须先通过 find_sleep_record 查出来。',
    {
      'type': 'object',
      'properties': {
        'record_id': {'type': 'integer'},
        'bed_at': {'type': 'string'},
        'wake_at': {'type': 'string'},
      },
      'required': ['record_id'],
    },
  ),
  _function(
    'delete_sleep_record',
    '删除一条睡眠记录。record_id 必须先通过 find_sleep_record 查出来。',
    {
      'type': 'object',
      'properties': {'record_id': {'type': 'integer'}},
      'required': ['record_id'],
    },
  ),
  // ---- 餐食模板 ----
  _function(
    'list_meal_templates',
    '列出用户保存的所有常用餐食组合（模板），包含 template_id、名称和里面的食物与克数。',
    {'type': 'object', 'properties': {}},
  ),
  _function(
    'apply_meal_template',
    '按 template_id 一键把常用餐食组合里的全部食物记入饮食记录。template_id 须先通过 list_meal_templates 查出。',
    {
      'type': 'object',
      'properties': {
        'template_id': {'type': 'integer'},
        'meal': {'type': 'string', 'enum': ['breakfast', 'lunch', 'dinner', 'snack']},
        'day': {'type': 'string', 'description': 'YYYY-MM-DD，默认今天'},
      },
      'required': ['template_id'],
    },
  ),
  // ---- 统计与趋势（复用本地确定性算法） ----
  _function(
    'get_daily_summary',
    '获取某一天的健康汇总（饮食热量与三大营养素、缺热量标记、饮水与目标、运动、睡眠、最新体重）。默认今天。',
    {
      'type': 'object',
      'properties': {
        'day': {'type': 'string', 'description': 'YYYY-MM-DD，默认今天'},
      },
    },
  ),
  _function(
    'get_date_range_stats',
    '获取最近 N 天（1–30 天，默认 7）的本地确定性统计：记录天数、日均、合计、三大营养素供能比例和记录完整度。',
    {
      'type': 'object',
      'properties': {
        'days': {'type': 'integer', 'description': '天数，1–30，默认 7'},
      },
    },
  ),
  // ---- 健康目标 ----
  _function(
    'get_goal',
    '查看用户当前的健康目标（方向、目标体重、每日饮水、每日热量与碳水/蛋白/脂肪克数，以及正在执行的阶段饮食计划）。',
    {'type': 'object', 'properties': {}},
  ),
  _function(
    'set_goal',
    '修改用户的健康目标或制定阶段饮食计划（如碳水渐降、碳循环、减脂分期）。只需传要改的字段，未传的保持不变。',
    {
      'type': 'object',
      'properties': {
        'type': {'type': 'string', 'enum': ['lose', 'fat', 'maintain', 'gain']},
        'target_weight_kg': {'type': 'number', 'description': '目标体重（千克），20–500'},
        'water_ml': {'type': 'integer', 'description': '每日饮水目标（毫升），500–5000'},
        'kcal': {'type': 'integer', 'description': '每日基础热量目标（千卡），800–6000'},
        'carbs_g': {'type': 'integer', 'description': '每日碳水目标（克），0–1000'},
        'protein_g': {'type': 'integer', 'description': '每日蛋白质目标（克），0–500'},
        'fat_g': {'type': 'integer', 'description': '每日脂肪目标（克），0–300'},
        'diet_plan': {
          'type': 'object',
          'description':
              '多阶段饮食计划（例如碳水渐降），包含 name、start_date(YYYY-MM-DD，默认今天)、note(可选)、phases(每项含 title、days、kcal、carbs_g、protein_g、fat_g)',
          'properties': {
            'name': {'type': 'string'},
            'start_date': {
              'type': 'string',
              'description': '开始日期 YYYY-MM-DD，不传默认今天',
            },
            'note': {'type': 'string'},
            'phases': {
              'type': 'array',
              'items': {
                'type': 'object',
                'properties': {
                  'title': {'type': 'string'},
                  'days': {'type': 'integer', 'description': '阶段持续天数，1–90'},
                  'kcal': {'type': 'integer'},
                  'carbs_g': {'type': 'integer'},
                  'protein_g': {'type': 'integer'},
                  'fat_g': {'type': 'integer'},
                },
                'required': ['title', 'days'],
              },
            },
          },
          'required': ['name', 'phases'],
        },
        'clear_diet_plan': {
          'type': 'boolean',
          'description': '传 true 表示停用当前阶段饮食计划',
        },
      },
    },
  ),
  // ---- 个人档案 ----
  _function(
    'get_profile',
    '查看用户个人档案（性别、出生年份、年龄、身高、活动水平、饮食备注）。',
    {'type': 'object', 'properties': {}},
  ),
  _function(
    'update_profile',
    '更新用户个人档案，只需传要改的字段，未传的保持不变。',
    {
      'type': 'object',
      'properties': {
        'sex': {'type': 'string', 'enum': ['male', 'female']},
        'birth_year': {'type': 'integer'},
        'height_cm': {'type': 'number', 'description': '身高（厘米），80–250'},
        'activity_level': {'type': 'string', 'enum': ['sedentary', 'light', 'moderate', 'active']},
        'diet_note': {'type': 'string', 'description': '饮食偏好或忌口备注'},
      },
    },
  ),
  // ---- 长期记忆 ----
  _function(
    'list_memories',
    '查看有效的长期记忆及其 memory_id，可按类别筛选。',
    {
      'type': 'object',
      'properties': {'category': _memoryCategorySchema},
    },
  ),
  _function(
    'propose_memory',
    '征求用户确认后记住明确表达的长期特质（tier=long_term）或近期情景状态（tier=episodic，如这周备考/膝盖酸，带有效期）。',
    {
      'type': 'object',
      'properties': {
        'category': _memoryCategorySchema,
        'content': _memoryContentSchema,
        'tier': {
          'type': 'string',
          'enum': ['long_term', 'episodic'],
          'description': 'long_term 长期特质（默认）或 episodic 近期情景',
        },
        'importance': {
          'type': 'integer',
          'minimum': 1,
          'maximum': 3,
          'description': '重要度 1–3，默认 2，过敏或核心忌口填 3',
        },
        'ttl_days': {
          'type': 'integer',
          'minimum': 1,
          'maximum': 30,
          'description': '仅 episodic 生效，默认 7 天',
        },
      },
      'required': ['category', 'content'],
    },
  ),
  _function(
    'update_memory',
    '征求用户确认后修改已有记忆。先通过 list_memories 获取 memory_id。',
    {
      'type': 'object',
      'properties': {
        'memory_id': _memoryIdSchema,
        'content': _memoryContentSchema,
        'category': _memoryCategorySchema,
      },
      'required': ['memory_id', 'content'],
    },
  ),
  _function(
    'delete_memory',
    '征求用户确认后归档已有记忆。先通过 list_memories 获取 memory_id。',
    {
      'type': 'object',
      'properties': {'memory_id': _memoryIdSchema},
      'required': ['memory_id'],
    },
  ),
];

Map<String, dynamic> _function(
  String name,
  String description,
  Map<String, dynamic> parameters,
) => {
  'type': 'function',
  'function': {
    'name': name,
    'description': description,
    'parameters': parameters,
  },
};

/// 把模型给出的工具调用构造成可执行动作。
Future<AgentToolAction?> buildAction(
  String name,
  Map<String, dynamic> args,
) async {
  switch (name) {
    // 饮食
    case 'search_foods':
      return _simpleRead(name, args, '搜索食物“${_s(args['query'])}”');
    case 'find_food_record':
      return _simpleRead(
        name,
        args,
        _s(args['query']).isEmpty ? '查看最近饮食记录' : '查找“${_s(args['query'])}”的饮食记录',
      );
    case 'add_food_record':
      return _buildAddFood(args);
    case 'update_food_record':
      return _buildUpdateFood(args);
    case 'delete_food_record':
      return _buildDeleteFood(args);
    case 'add_custom_food':
      return _buildAddCustomFood(args);
    // 饮水
    case 'find_water_record':
      return _simpleRead(name, args, '查看饮水记录');
    case 'add_water_record':
      return _buildAddWater(args);
    case 'update_water_record':
      return _buildUpdateWater(args);
    case 'delete_water_record':
      return _buildDeleteWater(args);
    // 体重
    case 'find_weight_record':
      return _simpleRead(name, args, '查看体重记录');
    case 'add_weight_record':
      return _buildAddWeight(args);
    case 'update_weight_record':
      return _buildUpdateWeight(args);
    case 'delete_weight_record':
      return _buildDeleteWeight(args);
    // 运动
    case 'find_exercise_record':
      return _simpleRead(name, args, '查看运动记录');
    case 'add_custom_exercise':
      return _buildAddCustomExercise(args);
    case 'add_exercise_record':
      return _buildAddExercise(args);
    case 'update_exercise_record':
      return _buildUpdateExercise(args);
    case 'delete_exercise_record':
      return _buildDeleteExercise(args);
    // 睡眠
    case 'find_sleep_record':
      return _simpleRead(name, args, '查看睡眠记录');
    case 'add_sleep_record':
      return _buildAddSleep(args);
    case 'update_sleep_record':
      return _buildUpdateSleep(args);
    case 'delete_sleep_record':
      return _buildDeleteSleep(args);
    // 餐食模板
    case 'list_meal_templates':
      return _simpleRead(name, args, '查看常用餐食组合');
    case 'apply_meal_template':
      return _buildApplyMealTemplate(args);
    // 统计与趋势
    case 'get_daily_summary':
      return _simpleRead(
        name,
        args,
        _s(args['day']).isEmpty ? '统计今日数据' : '统计 ${_s(args['day'])} 数据',
      );
    case 'get_date_range_stats':
      final d = (_num(args['days'])?.toInt() ?? 7).clamp(1, 30);
      return _simpleRead(name, args, '统计近 $d 天趋势');
    // 目标与档案
    case 'get_goal':
      return _simpleRead(name, args, '查看健康目标');
    case 'set_goal':
      return _buildSetGoal(args);
    case 'get_profile':
      return _simpleRead(name, args, '查看个人档案');
    case 'update_profile':
      return _buildUpdateProfile(args);
    // 长期记忆
    case 'list_memories':
    case 'propose_memory':
    case 'update_memory':
    case 'delete_memory':
      return _buildMemoryAction(name, args);
    default:
      return null;
  }
}

/// 真正执行工具。
Future<String> executeAction(AgentToolAction action) async {
  try {
    switch (action.name) {
      case 'search_foods':
        return await _searchFoods(action.args);
      case 'find_food_record':
        return await _findFoodRecord(action.args);
      case 'add_food_record':
        return await _addFoodRecord(action.args);
      case 'update_food_record':
        return await _updateFoodRecord(action.args);
      case 'delete_food_record':
        return await _deleteFoodRecord(action.args);
      case 'add_custom_food':
        return await _addCustomFood(action.args);
      case 'find_water_record':
        return await _findWaterRecord(action.args);
      case 'add_water_record':
        return await _addWaterRecord(action.args);
      case 'update_water_record':
        return await _updateWaterRecord(action.args);
      case 'delete_water_record':
        return await _deleteWaterRecord(action.args);
      case 'find_weight_record':
        return await _findWeightRecord(action.args);
      case 'add_weight_record':
        return await _addWeightRecord(action.args);
      case 'update_weight_record':
        return await _updateWeightRecord(action.args);
      case 'delete_weight_record':
        return await _deleteWeightRecord(action.args);
      case 'find_exercise_record':
        return await _findExerciseRecord(action.args);
      case 'add_custom_exercise':
        return await _addCustomExercise(action.args);
      case 'add_exercise_record':
        return await _addExerciseRecord(action.args);
      case 'update_exercise_record':
        return await _updateExerciseRecord(action.args);
      case 'delete_exercise_record':
        return await _deleteExerciseRecord(action.args);
      case 'find_sleep_record':
        return await _findSleepRecord(action.args);
      case 'add_sleep_record':
        return await _addSleepRecord(action.args);
      case 'update_sleep_record':
        return await _updateSleepRecord(action.args);
      case 'delete_sleep_record':
        return await _deleteSleepRecord(action.args);
      case 'list_meal_templates':
        return await _listMealTemplates();
      case 'apply_meal_template':
        return await _applyMealTemplate(action.args);
      case 'get_daily_summary':
        return await _getDailySummary(action.args);
      case 'get_date_range_stats':
        return await _getDateRangeStats(action.args);
      case 'get_goal':
        return await _getGoal();
      case 'set_goal':
        return await _setGoal(action.args);
      case 'get_profile':
        return await _getProfile();
      case 'update_profile':
        return await _updateProfile(action.args);
      case 'list_memories':
      case 'propose_memory':
      case 'update_memory':
      case 'delete_memory':
        return await _executeMemoryAction(action);
      default:
        return _error('没有这个工具：${action.name}');
    }
  } on ArgumentError catch (error) {
    return _error(error.message?.toString() ?? '参数不对');
  } catch (error) {
    return _error('执行失败：$error');
  }
}

// ===== 饮食 =====

AgentToolAction _simpleRead(String name, Map<String, dynamic> args, String desc) =>
    AgentToolAction(name: name, args: args, description: desc);

Future<AgentToolAction> _buildAddFood(Map<String, dynamic> args) async {
  final grams = _num(args['grams'])?.toDouble();
  if (!_validGrams(grams)) {
    return AgentToolAction(name: 'add_food_record', args: args, description: '新增饮食记录（份量不对）');
  }
  final food = await _resolveFood(args);
  if (food == null) {
    return AgentToolAction(name: 'add_food_record', args: args, description: '新增饮食记录（还没确定食物）');
  }
  final meal = _parseMeal(args['meal']) ?? Meal.guess(DateTime.now());
  final day = _parseDayKey(args['day']) ?? DateTime.now();
  final suffix = dayKey(day) == dayKey(DateTime.now()) ? '' : ' · ${dayKey(day)}';
  return AgentToolAction(
    name: 'add_food_record',
    args: args,
    description: '新增“${food.displayName}” ${fmtG(grams!)}g · ${meal.label}$suffix',
    requiresConfirmation: true,
  );
}

Future<AgentToolAction> _buildUpdateFood(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) {
    return AgentToolAction(name: 'update_food_record', args: args, description: '修改饮食记录（缺少 record_id）');
  }
  final item = await const FoodRepository().itemById(id);
  if (item == null) {
    return AgentToolAction(name: 'update_food_record', args: args, description: '修改饮食记录 #$id（记录不存在）');
  }
  final changes = <String>[];
  final food = await _resolveFood(args);
  if (food != null && food.id != item.foodId) changes.add('食物：${item.name} → ${food.displayName}');
  final grams = _num(args['grams'])?.toDouble();
  if (grams != null) {
    if (!_validGrams(grams)) {
      return AgentToolAction(name: 'update_food_record', args: args, description: '修改“${item.name}”（份量不对）');
    }
    changes.add('${fmtG(item.grams)}g → ${fmtG(grams)}g');
  }
  final meal = _parseMeal(args['meal']);
  if (meal != null && meal != item.meal) changes.add('餐次 → ${meal.label}');
  final day = _parseDayKey(args['day']);
  if (day != null && dayKey(day) != dayKey(item.day)) changes.add('日期 → ${dayKey(day)}');
  if (changes.isEmpty) {
    return AgentToolAction(name: 'update_food_record', args: args, description: '修改“${item.name}”（没有要修改的内容）');
  }
  return AgentToolAction(
    name: 'update_food_record',
    args: args,
    description: '修改“${item.name}”：${changes.join('，')}',
    requiresConfirmation: true,
  );
}

Future<AgentToolAction> _buildDeleteFood(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return AgentToolAction(name: 'delete_food_record', args: args, description: '删除饮食记录（缺少 record_id）');
  final item = await const FoodRepository().itemById(id);
  if (item == null) return AgentToolAction(name: 'delete_food_record', args: args, description: '删除饮食记录 #$id（记录不存在）');
  return AgentToolAction(
    name: 'delete_food_record',
    args: args,
    description: '删除“${item.name}”这条饮食记录',
    requiresConfirmation: true,
  );
}

Future<AgentToolAction> _buildAddCustomFood(Map<String, dynamic> args) async {
  final name = _s(args['name']);
  final kcal = _num(args['kcal'])?.toDouble();
  final ok = name.isNotEmpty &&
      name.length <= FoodLimits.maxNamelen &&
      kcal != null &&
      kcal.isFinite &&
      kcal >= 0 &&
      kcal <= FoodLimits.maxKcalPer100;
  return AgentToolAction(
    name: 'add_custom_food',
    args: args,
    description: ok ? '新建自定义食物“$name”（每 100g ${fmtG(kcal)} kcal）' : '新建自定义食物（名称或热量不对）',
    requiresConfirmation: ok,
  );
}

Future<String> _searchFoods(Map<String, dynamic> args) async {
  final query = _s(args['query']);
  final limit = (_num(args['limit'])?.toInt() ?? 6).clamp(1, 10);
  final foods = await const FoodRepository().search(query, limit: limit);
  return jsonEncode({
    'found': foods.isNotEmpty,
    'foods': [
      for (final f in foods)
        {
          'id': f.id,
          'name': f.displayName,
          'is_custom': f.isCustom,
          'kcal_per_100g': f.per100.kcal,
          'protein_per_100g': f.per100.protein,
          'fat_per_100g': f.per100.fat,
          'carbs_per_100g': f.per100.carbs,
          'serving': f.servingName == null ? null : '${f.servingName} ${fmtG(f.servingG!)}g',
        },
    ],
  });
}

Future<String> _findFoodRecord(Map<String, dynamic> args) async {
  final query = _s(args['query']);
  final limit = (_num(args['limit'])?.toInt() ?? 8).clamp(1, 15);
  final items = await const FoodRepository().recentItems(limit: 30);
  final matched = (query.isEmpty
          ? items
          : items.where((i) => i.name.contains(query) || query.contains(i.name)).toList())
      .take(limit)
      .toList();
  return jsonEncode({
    'found': matched.isNotEmpty,
    'records': [
      for (final i in matched)
        {
          'id': i.id,
          'name': i.name,
          'meal': i.meal.name,
          'grams': i.grams,
          'day': dayKey(i.day),
          'created_at': i.createdAt.toIso8601String(),
        },
    ],
  });
}

Future<String> _addFoodRecord(Map<String, dynamic> args) async {
  final grams = _num(args['grams'])?.toDouble();
  if (!_validGrams(grams)) return _error('份量应在 0–${FoodLimits.maxGrams} 克之间');
  final food = await _resolveFood(args);
  if (food == null) return _error('没找到这个食物，请先用 search_foods 拿到 food_id');
  final meal = _parseMeal(args['meal']) ?? Meal.guess(DateTime.now());
  final day = _parseDayKey(args['day']) ?? DateTime.now();
  if (_isFutureDay(day)) return _error('不能记到未来');
  final id = await const FoodRepository().addItem(day: day, meal: meal, food: food, grams: grams!);
  return jsonEncode({'ok': true, 'id': id, 'name': food.displayName, 'grams': grams, 'meal': meal.name, 'day': dayKey(day)});
}

Future<String> _updateFoodRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return _error('缺少 record_id');
  final repo = const FoodRepository();
  final item = await repo.itemById(id);
  if (item == null) return _error('找不到这条饮食记录');
  final grams = _num(args['grams'])?.toDouble();
  if (grams != null && !_validGrams(grams)) return _error('份量应在 0–${FoodLimits.maxGrams} 克之间');
  final food = await _resolveFood(args);
  final meal = _parseMeal(args['meal']);
  final day = _parseDayKey(args['day']);
  if (day != null && _isFutureDay(day)) return _error('不能改到未来');
  await repo.updateItem(item, grams: grams, meal: meal, foodId: food?.id, day: day);
  final updated = await repo.itemById(id);
  return jsonEncode({
    'ok': true,
    'id': id,
    'name': updated?.name ?? item.name,
    'grams': updated?.grams ?? grams ?? item.grams,
    'meal': (updated?.meal ?? meal ?? item.meal).name,
    'day': dayKey(updated?.day ?? day ?? item.day),
  });
}

Future<String> _deleteFoodRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return _error('缺少 record_id');
  final repo = const FoodRepository();
  final item = await repo.itemById(id);
  if (item == null) return _error('找不到这条饮食记录');
  await repo.deleteItems([id]);
  return jsonEncode({'ok': true, 'deleted': id, 'name': item.name});
}

Future<String> _addCustomFood(Map<String, dynamic> args) async {
  final name = _s(args['name']);
  final kcal = _num(args['kcal'])?.toDouble();
  if (name.isEmpty || name.length > FoodLimits.maxNamelen || kcal == null || !kcal.isFinite || kcal < 0 || kcal > FoodLimits.maxKcalPer100) {
    return _error('名称 1–30 个字，每 100g 热量应在 0–900 kcal');
  }
  final food = await const FoodRepository().saveCustom(
    name: name,
    per100: Nutrients(kcal: kcal, protein: _optDouble(args['protein']), fat: _optDouble(args['fat']), carbs: _optDouble(args['carbs'])),
    servingG: _optDouble(args['serving_g']),
    servingName: args['serving_name'] as String?,
  );
  return jsonEncode({'ok': true, 'id': food.id, 'name': food.displayName, 'kcal_per_100g': food.per100.kcal});
}

Future<Food?> _resolveFood(Map<String, dynamic> args) async {
  final repo = const FoodRepository();
  final id = _num(args['food_id'])?.toInt();
  if (id != null) return repo.byId(id);
  final query = _s(args['query']);
  if (query.isEmpty) return null;
  final foods = await repo.search(query, limit: 3);
  return foods.isEmpty ? null : foods.first;
}

Meal? _parseMeal(Object? value) {
  if (value is! String) return null;
  final clean = value.trim().toLowerCase();
  for (final meal in Meal.values) {
    if (meal.name == clean || meal.label == clean) return meal;
  }
  return switch (clean) {
    '早饭' || '早上' => Meal.breakfast,
    '午饭' || '中饭' || '中午' => Meal.lunch,
    '晚饭' || '晚上' => Meal.dinner,
    '夜宵' || '零食' || '下午茶' => Meal.snack,
    _ => null,
  };
}

// ===== 饮水 =====

Future<AgentToolAction> _buildAddWater(Map<String, dynamic> args) async {
  final amount = _num(args['amount_ml'])?.toInt();
  final ok = amount != null && amount > 0 && amount <= 5000;
  return AgentToolAction(
    name: 'add_water_record',
    args: args,
    description: ok ? '新增饮水 ${amount}ml' : '新增饮水（毫升数不对）',
    requiresConfirmation: ok,
  );
}

Future<AgentToolAction> _buildUpdateWater(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  final amount = _num(args['amount_ml'])?.toInt();
  if (id == null || amount == null) {
    return AgentToolAction(name: 'update_water_record', args: args, description: '修改饮水（缺少 record_id 或毫升数）');
  }
  final record = await const WaterRepository().byId(id);
  if (record == null) return AgentToolAction(name: 'update_water_record', args: args, description: '修改饮水 #$id（记录不存在）');
  return AgentToolAction(
    name: 'update_water_record',
    args: args,
    description: '修改饮水：${record.amountMl}ml → ${amount}ml',
    requiresConfirmation: true,
  );
}

Future<AgentToolAction> _buildDeleteWater(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return AgentToolAction(name: 'delete_water_record', args: args, description: '删除饮水（缺少 record_id）');
  final record = await const WaterRepository().byId(id);
  if (record == null) return AgentToolAction(name: 'delete_water_record', args: args, description: '删除饮水 #$id（记录不存在）');
  return AgentToolAction(
    name: 'delete_water_record',
    args: args,
    description: '删除 ${record.amountMl}ml 饮水记录',
    requiresConfirmation: true,
  );
}

Future<String> _findWaterRecord(Map<String, dynamic> args) async {
  final repo = const WaterRepository();
  final day = _parseDayKey(args['day']);
  final limit = (_num(args['limit'])?.toInt() ?? 10).clamp(1, 20);
  final List<WaterRecord> records;
  if (day != null) {
    records = await repo.forDay(day);
  } else {
    final now = DateTime.now();
    records = await repo.between(DateTime(now.year, now.month, now.day - 6), now.add(const Duration(days: 1)));
  }
  final list = records.take(limit).toList();
  return jsonEncode({
    'found': list.isNotEmpty,
    'records': [
      for (final r in list)
        {'id': r.id, 'amount_ml': r.amountMl, 'recorded_at': r.recordedAt.toIso8601String()},
    ],
  });
}

Future<String> _addWaterRecord(Map<String, dynamic> args) async {
  final amount = _num(args['amount_ml'])?.toInt();
  if (amount == null || amount <= 0 || amount > 5000) return _error('毫升数应在 1–5000');
  final at = _parseDateTime(args['recorded_at']);
  if (at != null && _isFuture(at)) return _error('不能记到未来');
  final id = await const WaterRepository().add(amount, recordedAt: at);
  return jsonEncode({'ok': true, 'id': id, 'amount_ml': amount});
}

Future<String> _updateWaterRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  final amount = _num(args['amount_ml'])?.toInt();
  if (id == null || amount == null) return _error('缺少 record_id 或 amount_ml');
  if (amount <= 0 || amount > 5000) return _error('毫升数应在 1–5000');
  await const WaterRepository().updateAmount(id, amount);
  return jsonEncode({'ok': true, 'id': id, 'amount_ml': amount});
}

Future<String> _deleteWaterRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return _error('缺少 record_id');
  await const WaterRepository().delete(id);
  return jsonEncode({'ok': true, 'deleted': id});
}

// ===== 体重 =====

Future<AgentToolAction> _buildAddWeight(Map<String, dynamic> args) async {
  final kg = _num(args['kilograms'])?.toDouble();
  final ok = kg != null && kg.isFinite && kg >= 20 && kg <= 500;
  return AgentToolAction(
    name: 'add_weight_record',
    args: args,
    description: ok ? '新增体重 ${kg}kg' : '新增体重（千克数不对）',
    requiresConfirmation: ok,
  );
}

Future<AgentToolAction> _buildUpdateWeight(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  final kg = _num(args['kilograms'])?.toDouble();
  if (id == null || kg == null) {
    return AgentToolAction(name: 'update_weight_record', args: args, description: '修改体重（缺少 record_id 或千克数）');
  }
  final record = await const WeightRepository().byId(id);
  if (record == null) return AgentToolAction(name: 'update_weight_record', args: args, description: '修改体重 #$id（记录不存在）');
  return AgentToolAction(
    name: 'update_weight_record',
    args: args,
    description: '修改体重：${record.label}kg → ${kg}kg',
    requiresConfirmation: true,
  );
}

Future<AgentToolAction> _buildDeleteWeight(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return AgentToolAction(name: 'delete_weight_record', args: args, description: '删除体重（缺少 record_id）');
  final record = await const WeightRepository().byId(id);
  if (record == null) return AgentToolAction(name: 'delete_weight_record', args: args, description: '删除体重 #$id（记录不存在）');
  return AgentToolAction(
    name: 'delete_weight_record',
    args: args,
    description: '删除 ${record.label}kg 体重记录',
    requiresConfirmation: true,
  );
}

Future<String> _findWeightRecord(Map<String, dynamic> args) async {
  final limit = (_num(args['limit'])?.toInt() ?? 10).clamp(1, 20);
  final records = await const WeightRepository().recent(limit: limit);
  return jsonEncode({
    'found': records.isNotEmpty,
    'records': [
      for (final r in records)
        {'id': r.id, 'kilograms': r.kilograms, 'recorded_at': r.recordedAt.toIso8601String()},
    ],
  });
}

Future<String> _addWeightRecord(Map<String, dynamic> args) async {
  final kg = _num(args['kilograms'])?.toDouble();
  if (kg == null || !kg.isFinite || kg < 20 || kg > 500) return _error('体重应在 20–500 千克');
  final at = _parseDateTime(args['recorded_at']);
  if (at != null && _isFuture(at)) return _error('不能记到未来');
  final id = await const WeightRepository().add(kg, recordedAt: at);
  return jsonEncode({'ok': true, 'id': id, 'kilograms': kg});
}

Future<String> _updateWeightRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  final kg = _num(args['kilograms'])?.toDouble();
  if (id == null || kg == null) return _error('缺少 record_id 或 kilograms');
  if (kg < 20 || kg > 500) return _error('体重应在 20–500 千克');
  await const WeightRepository().update(id, kg);
  return jsonEncode({'ok': true, 'id': id, 'kilograms': kg});
}

Future<String> _deleteWeightRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return _error('缺少 record_id');
  await const WeightRepository().delete(id);
  return jsonEncode({'ok': true, 'deleted': id});
}

// ===== 运动 =====

Future<AgentToolAction> _buildAddCustomExercise(Map<String, dynamic> args) async {
  final name = _s(args['name']);
  final mode = _parseKcalMode(args['mode']);
  final value = _num(args['value'])?.toDouble();
  final ok = name.isNotEmpty && name.length <= 20 && mode != null && value != null && value > 0;
  return AgentToolAction(
    name: 'add_custom_exercise',
    args: args,
    description: ok ? '新建自定义运动“$name”（${mode.label} ${fmtG(value)}）' : '新建自定义运动（参数不对）',
    requiresConfirmation: ok,
  );
}

Future<AgentToolAction> _buildAddExercise(Map<String, dynamic> args) async {
  final type = _parseExerciseType(args['type']);
  final minutes = _num(args['minutes'])?.toInt();
  final intensity = _parseIntensity(args['intensity']);
  if (type == null || minutes == null || intensity == null || minutes < 1 || minutes > 600) {
    return AgentToolAction(name: 'add_exercise_record', args: args, description: '新增运动（类型、时长或强度不对）');
  }
  final customId = _num(args['custom_id'])?.toInt();
  final custom = customId == null ? null : await const ExerciseRepository().customById(customId);
  final title = custom?.name ?? (_s(args['note']).isNotEmpty ? _s(args['note']) : type.label);
  final desc = '新增“$title” ${formatMinutes(minutes)} · ${intensity.label}';
  return AgentToolAction(
    name: 'add_exercise_record',
    args: args,
    description: desc,
    requiresConfirmation: true,
  );
}

Future<AgentToolAction> _buildUpdateExercise(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return AgentToolAction(name: 'update_exercise_record', args: args, description: '修改运动（缺少 record_id）');
  final record = await const ExerciseRepository().byId(id);
  if (record == null) return AgentToolAction(name: 'update_exercise_record', args: args, description: '修改运动 #$id（记录不存在）');
  final changes = <String>[];
  final type = _parseExerciseType(args['type']);
  if (type != null && type != record.type) changes.add('类型 → ${type.label}');
  final minutes = _num(args['minutes'])?.toInt();
  if (minutes != null) {
    if (minutes < 1 || minutes > 600) return AgentToolAction(name: 'update_exercise_record', args: args, description: '修改“${record.title}”（时长不对）');
    changes.add('${formatMinutes(record.minutes)} → ${formatMinutes(minutes)}');
  }
  final intensity = _parseIntensity(args['intensity']);
  if (intensity != null && intensity != record.intensity) changes.add('强度 → ${intensity.label}');
  final startedAt = _parseDateTime(args['started_at']);
  if (startedAt != null && startedAt != record.startedAt) changes.add('时间 → ${_fmtDt(startedAt)}');
  if (args['kcal'] != null) changes.add('消耗 → ${_num(args['kcal'])?.toInt()} kcal');
  if (_s(args['note']).isNotEmpty) changes.add('备注 → ${_s(args['note'])}');
  if (changes.isEmpty) {
    return AgentToolAction(name: 'update_exercise_record', args: args, description: '修改“${record.title}”（没有要修改的内容）');
  }
  return AgentToolAction(
    name: 'update_exercise_record',
    args: args,
    description: '修改“${record.title}”：${changes.join('，')}',
    requiresConfirmation: true,
  );
}

Future<AgentToolAction> _buildDeleteExercise(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return AgentToolAction(name: 'delete_exercise_record', args: args, description: '删除运动（缺少 record_id）');
  final record = await const ExerciseRepository().byId(id);
  if (record == null) return AgentToolAction(name: 'delete_exercise_record', args: args, description: '删除运动 #$id（记录不存在）');
  return AgentToolAction(
    name: 'delete_exercise_record',
    args: args,
    description: '删除“${record.title}”这条运动记录',
    requiresConfirmation: true,
  );
}

Future<String> _findExerciseRecord(Map<String, dynamic> args) async {
  final repo = const ExerciseRepository();
  final day = _parseDayKey(args['day']);
  final limit = (_num(args['limit'])?.toInt() ?? 10).clamp(1, 20);
  final records = day != null ? await repo.forDay(day) : await repo.recent(limit: limit);
  final list = records.take(limit).toList();
  return jsonEncode({
    'found': list.isNotEmpty,
    'records': [
      for (final r in list)
        {
          'id': r.id,
          'type': r.type.name,
          'title': r.title,
          'minutes': r.minutes,
          'intensity': r.intensity.name,
          'started_at': r.startedAt.toIso8601String(),
          'kcal': r.kcal,
          'kcal_manual': r.kcalManual,
          'custom_id': r.customId,
        },
    ],
  });
}

Future<String> _addCustomExercise(Map<String, dynamic> args) async {
  final name = _s(args['name']);
  final mode = _parseKcalMode(args['mode']);
  final value = _num(args['value'])?.toDouble();
  if (name.isEmpty || name.length > 20 || mode == null || value == null || !value.isFinite || value <= 0) {
    return _error('名称 1–20 个字，热量要大于 0');
  }
  final id = await const ExerciseRepository().addCustom(name, mode, value);
  return jsonEncode({'ok': true, 'id': id, 'name': name, 'mode': mode.db, 'value': value});
}

Future<String> _addExerciseRecord(Map<String, dynamic> args) async {
  final type = _parseExerciseType(args['type']);
  final minutes = _num(args['minutes'])?.toInt();
  final intensity = _parseIntensity(args['intensity']);
  if (type == null || minutes == null || intensity == null) return _error('缺少类型、时长或强度');
  if (minutes < 1 || minutes > 600) return _error('时长应在 1–600 分钟');
  final startedAt = _parseDateTime(args['started_at']) ?? DateTime.now();
  if (_isFuture(startedAt)) return _error('不能记到未来');
  final kcal = _num(args['kcal'])?.toInt();
  final note = _s(args['note']);
  final customId = _num(args['custom_id'])?.toInt();
  if (customId != null && await const ExerciseRepository().customById(customId) == null) return _error('自定义运动不存在');
  final id = await const ExerciseRepository().add(
    type: type,
    minutes: minutes,
    intensity: intensity,
    startedAt: startedAt,
    kcal: kcal,
    note: note.isEmpty ? null : note,
    customId: customId,
    kcalManual: kcal != null,
  );
  return jsonEncode({'ok': true, 'id': id, 'title': type.label, 'minutes': minutes, 'intensity': intensity.name});
}

Future<String> _updateExerciseRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return _error('缺少 record_id');
  final repo = const ExerciseRepository();
  final record = await repo.byId(id);
  if (record == null) return _error('找不到这条运动记录');
  final type = _parseExerciseType(args['type']) ?? record.type;
  final minutes = _num(args['minutes'])?.toInt() ?? record.minutes;
  if (minutes < 1 || minutes > 600) return _error('时长应在 1–600 分钟');
  final intensity = _parseIntensity(args['intensity']) ?? record.intensity;
  final startedAt = _parseDateTime(args['started_at']) ?? record.startedAt;
  if (_isFuture(startedAt)) return _error('不能改到未来');
  final kcal = _num(args['kcal'])?.toInt();
  final note = _s(args['note']).isEmpty ? record.note : _s(args['note']);
  final customId = _num(args['custom_id'])?.toInt() ?? record.customId;
  if (customId != null && await repo.customById(customId) == null) return _error('自定义运动不存在');
  await repo.update(
    id,
    type: type,
    minutes: minutes,
    intensity: intensity,
    startedAt: startedAt,
    kcal: kcal ?? record.kcal,
    note: note,
    customId: customId,
    kcalManual: kcal != null ? true : record.kcalManual,
  );
  return jsonEncode({'ok': true, 'id': id, 'title': record.title});
}

Future<String> _deleteExerciseRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return _error('缺少 record_id');
  await const ExerciseRepository().delete(id);
  return jsonEncode({'ok': true, 'deleted': id});
}

ExerciseType? _parseExerciseType(Object? value) {
  if (value is! String) return null;
  for (final t in ExerciseType.values) {
    if (t.name == value || t.label == value) return t;
  }
  return null;
}

Intensity? _parseIntensity(Object? value) {
  if (value is! String) return null;
  for (final i in Intensity.values) {
    if (i.name == value || i.label == value) return i;
  }
  return null;
}

KcalMode? _parseKcalMode(Object? value) {
  if (value is! String) return null;
  for (final m in KcalMode.values) {
    if (m.db == value || m.label == value) return m;
  }
  return null;
}

// ===== 睡眠 =====

Future<AgentToolAction> _buildAddSleep(Map<String, dynamic> args) async {
  final bed = _parseDateTime(args['bed_at']);
  final wake = _parseDateTime(args['wake_at']);
  final error = bed == null || wake == null ? '睡眠时间不对' : SleepRepository.validate(bed, wake);
  return AgentToolAction(
    name: 'add_sleep_record',
    args: args,
    description: error == null ? '新增睡眠 ${_fmtDt(bed!)} – ${_fmtDt(wake!)}' : '新增睡眠（$error）',
    requiresConfirmation: error == null,
  );
}

Future<AgentToolAction> _buildUpdateSleep(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return AgentToolAction(name: 'update_sleep_record', args: args, description: '修改睡眠（缺少 record_id）');
  final record = await const SleepRepository().byId(id);
  if (record == null) return AgentToolAction(name: 'update_sleep_record', args: args, description: '修改睡眠 #$id（记录不存在）');
  final bed = _parseDateTime(args['bed_at']) ?? record.bedAt;
  final wake = _parseDateTime(args['wake_at']) ?? record.wakeAt;
  final error = SleepRepository.validate(bed, wake);
  return AgentToolAction(
    name: 'update_sleep_record',
    args: args,
    description: error == null ? '修改睡眠：${_fmtDt(record.bedAt)} – ${_fmtDt(record.wakeAt)} → ${_fmtDt(bed)} – ${_fmtDt(wake)}' : '修改睡眠（$error）',
    requiresConfirmation: error == null,
  );
}

Future<AgentToolAction> _buildDeleteSleep(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return AgentToolAction(name: 'delete_sleep_record', args: args, description: '删除睡眠（缺少 record_id）');
  final record = await const SleepRepository().byId(id);
  if (record == null) return AgentToolAction(name: 'delete_sleep_record', args: args, description: '删除睡眠 #$id（记录不存在）');
  return AgentToolAction(
    name: 'delete_sleep_record',
    args: args,
    description: '删除 ${_fmtDt(record.bedAt)} – ${_fmtDt(record.wakeAt)} 这段睡眠',
    requiresConfirmation: true,
  );
}

Future<String> _findSleepRecord(Map<String, dynamic> args) async {
  final repo = const SleepRepository();
  final day = _parseDayKey(args['day']);
  final limit = (_num(args['limit'])?.toInt() ?? 10).clamp(1, 20);
  final records = day != null
      ? await repo.wokeBetween(day, DateTime(day.year, day.month, day.day + 1))
      : await repo.recent(limit: limit);
  final list = records.take(limit).toList();
  return jsonEncode({
    'found': list.isNotEmpty,
    'records': [
      for (final r in list)
        {
          'id': r.id,
          'bed_at': r.bedAt.toIso8601String(),
          'wake_at': r.wakeAt.toIso8601String(),
          'duration_minutes': r.duration.inMinutes,
        },
    ],
  });
}

Future<String> _addSleepRecord(Map<String, dynamic> args) async {
  final bed = _parseDateTime(args['bed_at']);
  final wake = _parseDateTime(args['wake_at']);
  if (bed == null || wake == null) return _error('入睡和起床时间要用完整 ISO 时间');
  final error = SleepRepository.validate(bed, wake);
  if (error != null) return _error(error);
  final conflict = await const SleepRepository().conflict(bed, wake);
  if (conflict != null) return _error(conflict);
  final id = await const SleepRepository().add(bed, wake);
  return jsonEncode({'ok': true, 'id': id});
}

Future<String> _updateSleepRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return _error('缺少 record_id');
  final repo = const SleepRepository();
  final record = await repo.byId(id);
  if (record == null) return _error('找不到这条睡眠记录');
  final bed = _parseDateTime(args['bed_at']) ?? record.bedAt;
  final wake = _parseDateTime(args['wake_at']) ?? record.wakeAt;
  final error = SleepRepository.validate(bed, wake);
  if (error != null) return _error(error);
  final conflict = await repo.conflict(bed, wake, excludeId: id);
  if (conflict != null) return _error(conflict);
  await repo.update(id, bed, wake);
  return jsonEncode({'ok': true, 'id': id});
}

Future<String> _deleteSleepRecord(Map<String, dynamic> args) async {
  final id = _num(args['record_id'])?.toInt();
  if (id == null) return _error('缺少 record_id');
  await const SleepRepository().delete(id);
  return jsonEncode({'ok': true, 'deleted': id});
}

// ===== 通用 =====

String _s(Object? value) => (value as String?)?.trim() ?? '';

/// 弱模型参数容错：支持纯数字及常见确定单位后缀（如 "250ml"、"150g"、"30分钟"、"65.5kg"）。
num? _num(Object? value) {
  if (value is num) return value;
  if (value is String) {
    final clean = value.trim();
    final direct = num.tryParse(clean);
    if (direct != null) return direct;
    final match = RegExp(
      r'^(-?\d+(?:\.\d+)?)\s*(?:g|克|ml|毫升|kg|千克|公斤|cm|厘米|kcal|千卡|大卡|分钟|min|小时|h|天)?$',
      caseSensitive: false,
    ).firstMatch(clean);
    if (match != null) return num.tryParse(match.group(1)!);
  }
  return null;
}

double? _optDouble(Object? value) {
  final d = _num(value)?.toDouble();
  return d == null || !d.isFinite ? null : d;
}

DateTime? _parseDayKey(Object? value) {
  if (value is! String) return null;
  try {
    return parseDayKey(value);
  } catch (_) {
    return null;
  }
}

DateTime? _parseDateTime(Object? value) {
  if (value is! String) return null;
  return DateTime.tryParse(value);
}

bool _validGrams(double? grams) =>
    grams != null && grams.isFinite && grams > 0 && grams <= FoodLimits.maxGrams;

bool _isFutureDay(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return day.isAfter(today);
}

bool _isFuture(DateTime t) => t.isAfter(DateTime.now());

String _fmtDt(DateTime t) {
  final l = t.toLocal();
  final h = l.hour.toString().padLeft(2, '0');
  final m = l.minute.toString().padLeft(2, '0');
  return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')} $h:$m';
}

String _error(String message) => jsonEncode({'ok': false, 'error': message});

// ===== 餐食模板 =====

Future<AgentToolAction> _buildApplyMealTemplate(
  Map<String, dynamic> args,
) async {
  final id = _num(args['template_id'])?.toInt();
  if (id == null) {
    return AgentToolAction(
      name: 'apply_meal_template',
      args: args,
      description: '记入餐食组合（缺少 template_id）',
    );
  }
  final all = await const FoodRepository().templates();
  final template = all.where((t) => t.id == id).firstOrNull;
  if (template == null) {
    return AgentToolAction(
      name: 'apply_meal_template',
      args: args,
      description: '记入餐食组合 #$id（组合不存在）',
    );
  }
  final archived = template.items
      .where((i) => i.food.archived)
      .map((i) => i.food.displayName)
      .toList();
  if (archived.isNotEmpty) {
    return AgentToolAction(
      name: 'apply_meal_template',
      args: args,
      description: '记入餐食组合“${template.name}”（含已删除食物：${archived.join('、')}）',
    );
  }
  final day = _parseDayKey(args['day']) ?? DateTime.now();
  if (_isFutureDay(day)) {
    return AgentToolAction(
      name: 'apply_meal_template',
      args: args,
      description: '记入餐食组合“${template.name}”（不能记到未来）',
    );
  }
  final meal = _parseMeal(args['meal']) ?? Meal.guess(DateTime.now());
  final suffix = dayKey(day) == dayKey(DateTime.now()) ? '' : ' · ${dayKey(day)}';
  return AgentToolAction(
    name: 'apply_meal_template',
    args: args,
    description:
        '记入组合“${template.name}”（共 ${template.items.length} 项）· ${meal.label}$suffix',
    requiresConfirmation: true,
  );
}

Future<String> _listMealTemplates() async {
  final list = await const FoodRepository().templates();
  return jsonEncode({
    'found': list.isNotEmpty,
    'templates': [
      for (final t in list)
        {
          'id': t.id,
          'name': t.name,
          'items': [
            for (final i in t.items)
              {
                'food_id': i.food.id,
                'name': i.food.displayName,
                'grams': i.grams,
                'archived': i.food.archived,
              },
          ],
        },
    ],
  });
}

Future<String> _applyMealTemplate(Map<String, dynamic> args) async {
  final id = _num(args['template_id'])?.toInt();
  if (id == null) return _error('缺少 template_id');
  final repo = const FoodRepository();
  final all = await repo.templates();
  final template = all.where((t) => t.id == id).firstOrNull;
  if (template == null) return _error('找不到这个餐食组合');
  if (template.items.isEmpty) return _error('这个餐食组合里没有食物');
  final archived = template.items
      .where((i) => i.food.archived)
      .map((i) => i.food.displayName)
      .toList();
  if (archived.isNotEmpty) {
    return _error('组合里包含已删除的食物：${archived.join('、')}，无法一键记入');
  }
  final day = _parseDayKey(args['day']) ?? DateTime.now();
  if (_isFutureDay(day)) return _error('不能记到未来');
  final meal = _parseMeal(args['meal']) ?? Meal.guess(DateTime.now());
  final ids = await repo.addItems(
    day: day,
    meal: meal,
    items: template.items,
  );
  return jsonEncode({
    'ok': true,
    'template_id': template.id,
    'name': template.name,
    'added_count': ids.length,
    'meal': meal.name,
    'day': dayKey(day),
  });
}

// ===== 统计与趋势 =====

Future<String> _getDailySummary(Map<String, dynamic> args) async {
  final rawDay = _s(args['day']);
  final day = rawDay.isEmpty ? DateTime.now() : _parseDayKey(rawDay);
  if (day == null) return _error('日期格式应为 YYYY-MM-DD');
  final localDay = DateTime(day.year, day.month, day.day);
  if (_isFutureDay(localDay)) return _error('不能查询未来的统计');
  final nextDay = DateTime(localDay.year, localDay.month, localDay.day + 1);

  final meals = await const FoodRepository().itemsForDay(localDay);
  final waterMl = await const WaterRepository().totalForDay(localDay);
  final exercises = await const ExerciseRepository().forDay(localDay);
  final sleeps = await const SleepRepository().wokeBetween(localDay, nextDay);
  final weights = await const WeightRepository().recent(limit: 1);
  final goals = await const GoalRepository().load();

  final macros = NutrientSum();
  var missingKcalCount = 0;
  for (final item in meals) {
    macros.add(item.nutrients);
    if (item.nutrients.kcal == null) missingKcalCount++;
  }
  final totalExerciseMin = exercises.fold<int>(0, (s, e) => s + e.minutes);
  final knownExerciseKcal = exercises
      .where((e) => e.kcal != null)
      .fold<int>(0, (s, e) => s + e.kcal!);
  final sleepMin = sleeps.fold<int>(0, (s, e) => s + e.duration.inMinutes);
  final latestWeight = weights.firstOrNull;

  final dailyRules = NutritionRules.evaluateDailyRules(
    foodItems: meals.length,
    kcal: meals.isEmpty ? null : macros.kcal,
    proteinG: meals.isEmpty ? null : macros.protein,
    hasMissingKcal: missingKcalCount > 0,
    waterMl: waterMl,
    waterGoalMl: goals.waterOrDefault,
    sleepHours: sleeps.isEmpty ? null : sleepMin / 60,
    exerciseMinutes: totalExerciseMin,
  );

  return jsonEncode({
    'day': dayKey(localDay),
    'food': {
      'item_count': meals.length,
      'kcal': meals.isEmpty ? null : double.parse(macros.kcal.toStringAsFixed(1)),
      'protein_g': meals.isEmpty ? null : double.parse(macros.protein.toStringAsFixed(1)),
      'fat_g': meals.isEmpty ? null : double.parse(macros.fat.toStringAsFixed(1)),
      'carbs_g': meals.isEmpty ? null : double.parse(macros.carbs.toStringAsFixed(1)),
      'has_missing_kcal': missingKcalCount > 0,
      'missing_kcal_items': missingKcalCount,
    },
    'water': {
      'total_ml': waterMl,
      'goal_ml': goals.waterOrDefault,
      'goal_is_default': goals.waterIsDefault,
    },
    'exercise': {
      'count': exercises.length,
      'total_minutes': totalExerciseMin,
      'known_kcal': exercises.any((e) => e.kcal != null) ? knownExerciseKcal : null,
    },
    'sleep': {
      'count': sleeps.length,
      'total_minutes': sleeps.isEmpty ? null : sleepMin,
      'total_hours': sleeps.isEmpty
          ? null
          : double.parse((sleepMin / 60).toStringAsFixed(2)),
    },
    'latest_weight_kg': latestWeight?.kilograms,
    'target_weight_kg': goals.targetWeightG == null
        ? null
        : goals.targetWeightG! / 1000,
    'rule_insights': dailyRules,
  });
}

Future<String> _getDateRangeStats(Map<String, dynamic> args) async {
  final rawDays = _num(args['days'])?.toInt() ?? 7;
  if (rawDays < 1 || rawDays > 30) return _error('days 应在 1–30 之间');
  final r = DayRange.lastDays(rawDays);

  final water = await const WaterRepository().between(r.first, r.endExclusive);
  final sleep = await const SleepRepository().wokeBetween(r.first, r.endExclusive);
  final ex = await const ExerciseRepository().between(r.first, r.endExclusive);
  final meals = await const FoodRepository().itemsBetween(r.first, r.last);
  final weights = await const WeightRepository().recent(limit: rawDays);
  final goals = await const GoalRepository().load();

  final waterS = waterSeries(r, water);
  final sleepS = sleepSeries(r, sleep);
  final exS = exerciseSeries(r, ex);
  final foodS = foodStats(r, meals);
  final share = energyShare(foodS.macros);
  final comp = completeness(foodS.kcal, waterS, sleepS, exS);
  final rangeWeights = weights
      .where((w) => !w.recordedAt.isBefore(r.first))
      .toList();

  double? round1(double? v) => v == null ? null : double.parse(v.toStringAsFixed(1));
  double? round2(double? v) => v == null ? null : double.parse(v.toStringAsFixed(2));

  return jsonEncode({
    'days': rawDays,
    'start_day': dayKey(r.first),
    'end_day': dayKey(r.last),
    'food': {
      'recorded_days': foodS.kcal.recordedDays,
      'daily_avg_kcal': round1(foodS.kcal.average),
      'partial_kcal_days': foodS.partialDays.length,
      'total_protein_g': round1(foodS.macros.protein),
      'total_fat_g': round1(foodS.macros.fat),
      'total_carbs_g': round1(foodS.macros.carbs),
      'daily_avg_protein_g': foodS.kcal.recordedDays == 0
          ? null
          : round1(foodS.macros.protein / foodS.kcal.recordedDays),
      'energy_share': share == null
          ? null
          : {
              'protein_pct': round1(share.protein * 100),
              'fat_pct': round1(share.fat * 100),
              'carbs_pct': round1(share.carbs * 100),
            },
    },
    'water': {
      'recorded_days': waterS.recordedDays,
      'daily_avg_ml': round1(waterS.average),
      'goal_ml': goals.waterOrDefault,
      'goal_is_default': goals.waterIsDefault,
    },
    'sleep': {
      'recorded_days': sleepS.recordedDays,
      'daily_avg_hours': round2(sleepS.average),
    },
    'exercise': {
      'recorded_days': exS.recordedDays,
      'total_minutes': exS.total.round(),
      'daily_avg_minutes': round1(exS.average),
    },
    'weight': {
      'count': rangeWeights.length,
      'latest_kg': rangeWeights.isEmpty ? null : rangeWeights.first.kilograms,
      'earliest_kg': rangeWeights.isEmpty ? null : rangeWeights.last.kilograms,
    },
    'avg_categories_per_day': round2(
      comp.fold<int>(0, (a, b) => a + b) / comp.length,
    ),
    'rule_insights': NutritionRules.evaluateRangeRules(
      days: rawDays,
      foodDays: foodS.kcal.recordedDays,
      partialKcalDays: foodS.partialDays.length,
      proteinSharePct: share == null ? null : share.protein * 100,
      waterDays: waterS.recordedDays,
      avgWaterMl: waterS.average,
      waterGoalMl: goals.waterOrDefault,
      sleepDays: sleepS.recordedDays,
      avgSleepHours: sleepS.average,
      exerciseDays: exS.recordedDays,
    ),
  });
}

// ===== 健康目标 =====

Future<String> _getGoal() async {
  final g = await const GoalRepository().load();
  final eff = g.nutritionFor(DateTime.now());
  return jsonEncode({
    'type': g.type?.name,
    'type_label': g.type?.label,
    'target_weight_kg': g.targetWeightG == null ? null : g.targetWeightG! / 1000,
    'water_ml': g.waterMl,
    'water_effective_ml': g.waterOrDefault,
    'water_is_default': g.waterIsDefault,
    'kcal': g.kcal,
    'carbs_g': g.carbsG,
    'protein_g': g.proteinG,
    'fat_g': g.fatG,
    'today_effective_nutrition': {
      'kcal': eff.displayKcal,
      'carbs_g': eff.carbsG,
      'protein_g': eff.proteinG,
      'fat_g': eff.fatG,
      if (eff.activePhase != null)
        'active_phase': {
          'plan_name': eff.activePhase!.plan.name,
          'phase_title': eff.activePhase!.phase.title,
          'day_in_plan': eff.activePhase!.dayInPlan,
          'total_days': eff.activePhase!.totalDays,
        },
    },
    'diet_plan': g.dietPlan?.toJson(),
  });
}

(DietPlan?, String?) _parseDietPlanArg(Object? raw) {
  if (raw is! Map) return (null, '饮食计划格式不对，需要包含 name 和 phases');
  final name = (raw['name'] ?? '').toString().trim();
  if (name.isEmpty) return (null, '饮食计划缺少名称 name');
  final rawStart = (raw['start_date'] ?? '').toString().trim();
  final startDate =
      rawStart.isEmpty || rawStart == '今天' || rawStart == 'today'
      ? DietPlan.formatDay(DateTime.now())
      : rawStart;
  final rawPhases = raw['phases'];
  if (rawPhases is! List || rawPhases.isEmpty) {
    return (null, '饮食计划至少需要 1 个阶段（phases）');
  }
  final phases = <DietPlanPhase>[];
  for (var i = 0; i < rawPhases.length; i++) {
    final item = rawPhases[i];
    if (item is! Map) return (null, '第 ${i + 1} 个阶段格式不对');
    final title = (item['title'] ?? '第 ${i + 1} 阶段').toString().trim();
    final days = _num(item['days'])?.round();
    if (days == null ||
        days < GoalLimits.minPhaseDays ||
        days > GoalLimits.maxPhaseDays) {
      return (
        null,
        '「$title」天数应在 ${GoalLimits.minPhaseDays}–${GoalLimits.maxPhaseDays} 天',
      );
    }
    final kcal = _num(item['kcal'])?.round();
    final carbs = _num(item['carbs_g'])?.round();
    final protein = _num(item['protein_g'])?.round();
    final fat = _num(item['fat_g'])?.round();
    if (kcal == null && carbs == null && protein == null && fat == null) {
      return (null, '「$title」至少需要设置热量或一项碳蛋脂克数');
    }
    phases.add(
      DietPlanPhase(
        title: title.isEmpty ? '第 ${i + 1} 阶段' : title,
        days: days,
        kcal: kcal,
        carbsG: carbs,
        proteinG: protein,
        fatG: fat,
      ),
    );
  }
  final note = raw['note']?.toString().trim();
  final plan = DietPlan(
    name: name,
    startDate: startDate,
    note: note == null || note.isEmpty ? null : note,
    phases: phases,
  );
  try {
    GoalRepository.validateDietPlan(plan);
  } on ArgumentError catch (e) {
    return (null, e.message?.toString() ?? '饮食计划参数超出范围');
  }
  return (plan, null);
}

Future<AgentToolAction> _buildSetGoal(Map<String, dynamic> args) async {
  final current = await const GoalRepository().load();
  final changes = <String>[];

  if (args.containsKey('type') && args['type'] != null) {
    final t = _parseGoalType(args['type']);
    if (t == null) {
      return AgentToolAction(
        name: 'set_goal',
        args: args,
        description: '修改健康目标（目标类型不对）',
      );
    }
    if (t != current.type) changes.add('方向 → ${t.label}');
  }

  if (args.containsKey('target_weight_kg') && args['target_weight_kg'] != null) {
    final kg = _num(args['target_weight_kg'])?.toDouble();
    if (kg == null || !kg.isFinite || kg < 20 || kg > 500) {
      return AgentToolAction(
        name: 'set_goal',
        args: args,
        description: '修改健康目标（目标体重应在 20–500 kg）',
      );
    }
    final nextG = (kg * 1000).round();
    if (nextG != current.targetWeightG) {
      changes.add('目标体重 → ${WeightRepository.formatGrams(nextG)} kg');
    }
  }

  if (args.containsKey('water_ml') && args['water_ml'] != null) {
    final ml = _num(args['water_ml'])?.toInt();
    if (ml == null || ml < GoalLimits.minWaterMl || ml > GoalLimits.maxWaterMl) {
      return AgentToolAction(
        name: 'set_goal',
        args: args,
        description:
            '修改健康目标（饮水目标应在 ${GoalLimits.minWaterMl}–${GoalLimits.maxWaterMl} ml）',
      );
    }
    if (ml != current.waterMl) changes.add('每日饮水 → $ml ml');
  }

  if (args.containsKey('kcal') && args['kcal'] != null) {
    final v = _num(args['kcal'])?.round();
    if (v == null || v < GoalLimits.minKcal || v > GoalLimits.maxKcal) {
      return AgentToolAction(
        name: 'set_goal',
        args: args,
        description:
            '修改健康目标（热量目标应在 ${GoalLimits.minKcal}–${GoalLimits.maxKcal} kcal）',
      );
    }
    if (v != current.kcal) changes.add('每日热量 → $v kcal');
  }

  if (args.containsKey('carbs_g') && args['carbs_g'] != null) {
    final v = _num(args['carbs_g'])?.round();
    if (v == null || v < GoalLimits.minCarbsG || v > GoalLimits.maxCarbsG) {
      return AgentToolAction(
        name: 'set_goal',
        args: args,
        description:
            '修改健康目标（碳水目标应在 ${GoalLimits.minCarbsG}–${GoalLimits.maxCarbsG} g）',
      );
    }
    if (v != current.carbsG) changes.add('碳水 → $v g');
  }

  if (args.containsKey('protein_g') && args['protein_g'] != null) {
    final v = _num(args['protein_g'])?.round();
    if (v == null || v < GoalLimits.minProteinG || v > GoalLimits.maxProteinG) {
      return AgentToolAction(
        name: 'set_goal',
        args: args,
        description:
            '修改健康目标（蛋白目标应在 ${GoalLimits.minProteinG}–${GoalLimits.maxProteinG} g）',
      );
    }
    if (v != current.proteinG) changes.add('蛋白 → $v g');
  }

  if (args.containsKey('fat_g') && args['fat_g'] != null) {
    final v = _num(args['fat_g'])?.round();
    if (v == null || v < GoalLimits.minFatG || v > GoalLimits.maxFatG) {
      return AgentToolAction(
        name: 'set_goal',
        args: args,
        description:
            '修改健康目标（脂肪目标应在 ${GoalLimits.minFatG}–${GoalLimits.maxFatG} g）',
      );
    }
    if (v != current.fatG) changes.add('脂肪 → $v g');
  }

  if (args['clear_diet_plan'] == true) {
    if (current.dietPlan != null) changes.add('停用饮食计划');
  } else if (args.containsKey('diet_plan') && args['diet_plan'] != null) {
    final (plan, err) = _parseDietPlanArg(args['diet_plan']);
    if (err != null || plan == null) {
      return AgentToolAction(
        name: 'set_goal',
        args: args,
        description: '制定饮食计划（${err ?? '参数不对'}）',
      );
    }
    if (plan != current.dietPlan) {
      changes.add(
        '启用计划「${plan.name}」（${plan.phases.length} 阶段共 ${plan.totalDays} 天）',
      );
    }
  }

  if (changes.isEmpty) {
    return AgentToolAction(
      name: 'set_goal',
      args: args,
      description: '修改健康目标（没有变化）',
    );
  }
  return AgentToolAction(
    name: 'set_goal',
    args: args,
    description: '更新健康目标：${changes.join('，')}',
    requiresConfirmation: true,
  );
}

Future<String> _setGoal(Map<String, dynamic> args) async {
  final repo = const GoalRepository();
  final current = await repo.load();
  var next = current;

  if (args.containsKey('type') && args['type'] != null) {
    final t = _parseGoalType(args['type']);
    if (t == null) return _error('目标类型应为 lose / fat / maintain / gain');
    next = next.copyWith(type: t);
  }
  if (args.containsKey('target_weight_kg') && args['target_weight_kg'] != null) {
    final kg = _num(args['target_weight_kg'])?.toDouble();
    if (kg == null || !kg.isFinite || kg < 20 || kg > 500) {
      return _error('目标体重应在 20–500 千克');
    }
    next = next.copyWith(targetWeightG: (kg * 1000).round());
  }
  if (args.containsKey('water_ml') && args['water_ml'] != null) {
    final ml = _num(args['water_ml'])?.toInt();
    if (ml == null || ml < GoalLimits.minWaterMl || ml > GoalLimits.maxWaterMl) {
      return _error('饮水目标应在 ${GoalLimits.minWaterMl}–${GoalLimits.maxWaterMl} 毫升');
    }
    next = next.copyWith(waterMl: ml);
  }
  if (args.containsKey('kcal') && args['kcal'] != null) {
    final v = _num(args['kcal'])?.round();
    if (v == null || v < GoalLimits.minKcal || v > GoalLimits.maxKcal) {
      return _error('热量目标应在 ${GoalLimits.minKcal}–${GoalLimits.maxKcal} kcal');
    }
    next = next.copyWith(kcal: v);
  }
  if (args.containsKey('carbs_g') && args['carbs_g'] != null) {
    final v = _num(args['carbs_g'])?.round();
    if (v == null || v < GoalLimits.minCarbsG || v > GoalLimits.maxCarbsG) {
      return _error('碳水目标应在 ${GoalLimits.minCarbsG}–${GoalLimits.maxCarbsG} g');
    }
    next = next.copyWith(carbsG: v);
  }
  if (args.containsKey('protein_g') && args['protein_g'] != null) {
    final v = _num(args['protein_g'])?.round();
    if (v == null || v < GoalLimits.minProteinG || v > GoalLimits.maxProteinG) {
      return _error('蛋白目标应在 ${GoalLimits.minProteinG}–${GoalLimits.maxProteinG} g');
    }
    next = next.copyWith(proteinG: v);
  }
  if (args.containsKey('fat_g') && args['fat_g'] != null) {
    final v = _num(args['fat_g'])?.round();
    if (v == null || v < GoalLimits.minFatG || v > GoalLimits.maxFatG) {
      return _error('脂肪目标应在 ${GoalLimits.minFatG}–${GoalLimits.maxFatG} g');
    }
    next = next.copyWith(fatG: v);
  }
  if (args['clear_diet_plan'] == true) {
    next = next.copyWith(dietPlan: null);
  } else if (args.containsKey('diet_plan') && args['diet_plan'] != null) {
    final (plan, err) = _parseDietPlanArg(args['diet_plan']);
    if (err != null || plan == null) return _error(err ?? '饮食计划参数不对');
    next = next.copyWith(dietPlan: plan);
  }

  await repo.save(next);
  return jsonEncode({
    'ok': true,
    'type': next.type?.name,
    'target_weight_kg': next.targetWeightG == null ? null : next.targetWeightG! / 1000,
    'water_ml': next.waterMl,
    'kcal': next.kcal,
    'carbs_g': next.carbsG,
    'protein_g': next.proteinG,
    'fat_g': next.fatG,
    'diet_plan': next.dietPlan?.toJson(),
  });
}

GoalType? _parseGoalType(Object? value) {
  if (value is! String) return null;
  for (final t in GoalType.values) {
    if (t.name == value || t.label == value) return t;
  }
  return null;
}

// ===== 个人档案 =====

Future<String> _getProfile() async {
  final p = await const ProfileRepository().load();
  final year = DateTime.now().year;
  return jsonEncode({
    'sex': p.sex?.name,
    'birth_year': p.birthYear,
    'age': p.ageIn(year),
    'height_cm': p.heightCm,
    'activity_level': p.activity?.name,
    'activity_label': p.activity?.label,
    'diet_note': p.dietNote,
  });
}

Future<AgentToolAction> _buildUpdateProfile(Map<String, dynamic> args) async {
  final current = await const ProfileRepository().load();
  final changes = <String>[];
  final thisYear = DateTime.now().year;

  if (args.containsKey('sex') && args['sex'] != null) {
    final s = _parseSex(args['sex']);
    if (s == null) {
      return AgentToolAction(
        name: 'update_profile',
        args: args,
        description: '更新个人档案（性别应为 male 或 female）',
      );
    }
    if (s != current.sex) changes.add('性别 → ${s == Sex.male ? '男' : '女'}');
  }

  if (args.containsKey('birth_year') && args['birth_year'] != null) {
    final y = _num(args['birth_year'])?.toInt();
    final age = y == null ? null : thisYear - y;
    if (y == null ||
        age == null ||
        age < ProfileLimits.minAge ||
        age > ProfileLimits.maxAge) {
      return AgentToolAction(
        name: 'update_profile',
        args: args,
        description: '更新个人档案（出生年份不在合理范围）',
      );
    }
    if (y != current.birthYear) changes.add('出生年份 → $y');
  }

  if (args.containsKey('height_cm') && args['height_cm'] != null) {
    final h = _num(args['height_cm'])?.toDouble();
    if (h == null ||
        !h.isFinite ||
        h < ProfileLimits.minHeightCm ||
        h > ProfileLimits.maxHeightCm) {
      return AgentToolAction(
        name: 'update_profile',
        args: args,
        description: '更新个人档案（身高应在 80–250 厘米）',
      );
    }
    final mm = (h * 10).round();
    if (mm != current.heightMm) changes.add('身高 → ${formatHeight(mm)} cm');
  }

  if (args.containsKey('activity_level') && args['activity_level'] != null) {
    final a = _parseActivity(args['activity_level']);
    if (a == null) {
      return AgentToolAction(
        name: 'update_profile',
        args: args,
        description: '更新个人档案（活动水平不对）',
      );
    }
    if (a != current.activity) changes.add('活动水平 → ${a.label}');
  }

  if (args.containsKey('diet_note') && args['diet_note'] != null) {
    final note = _s(args['diet_note']);
    if (note != (current.dietNote ?? '')) {
      changes.add(note.isEmpty ? '清空饮食备注' : '饮食备注 → $note');
    }
  }

  if (changes.isEmpty) {
    return AgentToolAction(
      name: 'update_profile',
      args: args,
      description: '更新个人档案（没有变化）',
    );
  }
  return AgentToolAction(
    name: 'update_profile',
    args: args,
    description: '更新个人档案：${changes.join('，')}',
    requiresConfirmation: true,
  );
}

Future<String> _updateProfile(Map<String, dynamic> args) async {
  final repo = const ProfileRepository();
  final current = await repo.load();
  final thisYear = DateTime.now().year;

  var sex = current.sex;
  var birthYear = current.birthYear;
  var heightMm = current.heightMm;
  var activity = current.activity;
  var dietNote = current.dietNote;

  if (args.containsKey('sex') && args['sex'] != null) {
    final s = _parseSex(args['sex']);
    if (s == null) return _error('性别应为 male 或 female');
    sex = s;
  }
  if (args.containsKey('birth_year') && args['birth_year'] != null) {
    final y = _num(args['birth_year'])?.toInt();
    final age = y == null ? null : thisYear - y;
    if (y == null ||
        age == null ||
        age < ProfileLimits.minAge ||
        age > ProfileLimits.maxAge) {
      return _error('出生年份对应的年龄应在 ${ProfileLimits.minAge}–${ProfileLimits.maxAge} 岁');
    }
    birthYear = y;
  }
  if (args.containsKey('height_cm') && args['height_cm'] != null) {
    final h = _num(args['height_cm'])?.toDouble();
    if (h == null ||
        !h.isFinite ||
        h < ProfileLimits.minHeightCm ||
        h > ProfileLimits.maxHeightCm) {
      return _error('身高应在 80–250 厘米');
    }
    heightMm = (h * 10).round();
  }
  if (args.containsKey('activity_level') && args['activity_level'] != null) {
    final a = _parseActivity(args['activity_level']);
    if (a == null) return _error('活动水平应为 sedentary / light / moderate / active');
    activity = a;
  }
  if (args.containsKey('diet_note') && args['diet_note'] != null) {
    final note = _s(args['diet_note']);
    dietNote = note.isEmpty ? null : note;
  }

  final next = Profile(
    sex: sex,
    birthYear: birthYear,
    heightMm: heightMm,
    activity: activity,
    dietNote: dietNote,
  );
  await repo.save(next);
  return jsonEncode({
    'ok': true,
    'sex': next.sex?.name,
    'birth_year': next.birthYear,
    'height_cm': next.heightCm,
    'activity_level': next.activity?.name,
    'diet_note': next.dietNote,
  });
}

Sex? _parseSex(Object? value) {
  if (value is! String) return null;
  if (value == 'male' || value == '男') return Sex.male;
  if (value == 'female' || value == '女') return Sex.female;
  return null;
}

ActivityLevel? _parseActivity(Object? value) {
  if (value is! String) return null;
  for (final a in ActivityLevel.values) {
    if (a.name == value || a.label == value) return a;
  }
  return null;
}

// ===== 长期记忆 =====

Map<String, Object> get _memoryCategorySchema => {
  'type': 'string',
  'enum': [for (final category in MemoryCategory.values) category.dbValue],
};

const _memoryContentSchema = {
  'type': 'string',
  'minLength': 1,
  'maxLength': MemoryLimits.maxContentLength,
};

const _memoryIdSchema = {'type': 'integer', 'minimum': 1};

({
  MemoryCategory? category,
  String? content,
  int? id,
  MemoryTier tier,
  int importance,
  int? ttlDays,
}) _memoryArguments(
  String name,
  Map<String, dynamic> args,
) {
  final rawCategory = args['category'];
  final category = rawCategory is String
      ? MemoryCategory.fromDb(rawCategory.trim())
      : null;
  if ((name == 'propose_memory' || rawCategory != null) && category == null) {
    throw ArgumentError('记忆类别应为 preference / habit / health_note / goal_context');
  }

  final content = name == 'propose_memory' || name == 'update_memory'
      ? MemoryLimits.validateContent(args['content'])
      : null;
  final needsId = name == 'update_memory' || name == 'delete_memory';
  final parsedId = needsId ? _num(args['memory_id'])?.toInt() : null;
  if (needsId && (parsedId == null || parsedId < 1)) {
    throw ArgumentError('memory_id 应为正整数');
  }

  final tier =
      MemoryTier.fromDb(args['tier'] as String?) ?? MemoryTier.longTerm;
  final importance = (_num(args['importance'])?.toInt() ?? 2).clamp(1, 3);
  final rawTtl = _num(args['ttl_days'])?.toInt();
  final ttlDays = tier == MemoryTier.episodic
      ? (rawTtl ?? MemoryLimits.defaultEpisodicTtlDays).clamp(
          1,
          MemoryLimits.maxEpisodicTtlDays,
        )
      : null;

  return (
    category: category,
    content: content,
    id: parsedId,
    tier: tier,
    importance: importance,
    ttlDays: ttlDays,
  );
}

Future<AgentToolAction> _buildMemoryAction(
  String name,
  Map<String, dynamic> args,
) async {
  final snapshot = Map<String, dynamic>.unmodifiable(args);
  try {
    final (:category, :content, :id, :tier, :importance, :ttlDays) =
        _memoryArguments(name, snapshot);
    if (name == 'list_memories') {
      return _simpleRead(name, snapshot, '查看${category?.label ?? '长期记忆'}');
    }

    final current = id == null ? null : await const MemoryRepository().byId(id);
    if (name != 'propose_memory' && current == null) {
      return _simpleRead(name, snapshot, '找不到这条有效记忆');
    }
    String proposeDesc() {
      if (tier == MemoryTier.episodic) {
        return '记住近期情景 · ${ttlDays ?? MemoryLimits.defaultEpisodicTtlDays} 天有效：“$content”';
      }
      final impSuffix = importance >= 3 ? '（高重要度）' : '';
      return '记住${category!.label}$impSuffix：“$content”';
    }

    final description = switch (name) {
      'propose_memory' => proposeDesc(),
      'update_memory' =>
        '将${current!.category.label}“${current.content}”改为'
            '${(category ?? current.category).label}：“$content”',
      _ => '删除${current!.category.label}：“${current.content}”',
    };
    return AgentToolAction(
      name: name,
      args: snapshot,
      description: description,
      requiresConfirmation: true,
    );
  } on ArgumentError catch (error) {
    return _simpleRead(name, snapshot, error.message.toString());
  }
}

Future<String> _executeMemoryAction(AgentToolAction action) async {
  final name = action.name;
  final (:category, :content, :id, :tier, :importance, :ttlDays) =
      _memoryArguments(name, action.args);
  const repo = MemoryRepository();
  if (name == 'list_memories') {
    final items = await repo.listActive(category: category);
    return jsonEncode({
      'ok': true,
      'memories': items.map(_memoryJson).toList(),
    });
  }
  if (!action.requiresConfirmation) return _error('记忆操作尚未确认');

  switch (name) {
    case 'propose_memory':
      final item = await repo.add(
        category: category!,
        content: content!,
        tier: tier,
        importance: importance,
        ttlDays: ttlDays,
      );
      return jsonEncode({'ok': true, ..._memoryJson(item)});
    case 'update_memory':
      await repo.update(
        id!,
        category: category,
        content: content!,
        tier: action.args.containsKey('tier') ? tier : null,
        importance: action.args.containsKey('importance') ? importance : null,
        ttlDays: action.args.containsKey('ttl_days') ? ttlDays : null,
      );
      break;
    case 'delete_memory':
      if (await repo.byId(id!) == null) return _error('找不到这条有效记忆');
      await repo.delete(id);
      break;
  }
  return jsonEncode({'ok': true, 'memory_id': id});
}

Map<String, Object> _memoryJson(MemoryItem item) => {
  'memory_id': item.id,
  'category': item.category.dbValue,
  'tier': item.tier.dbValue,
  'importance': item.importance,
  'content': item.content,
  if (item.expiresAt != null) 'expires_at': item.expiresAt!.toIso8601String(),
};
