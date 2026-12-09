import 'dart:convert';

import '../exercise/exercise_repository.dart';
import '../food/food_repository.dart';
import '../sleep/sleep_repository.dart';
import '../water/water_repository.dart';
import '../weight/weight_repository.dart';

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

/// 五个记录模块的 AI 工具。工具只调用仓储层，不直接碰 SQL。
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
      default:
        return _error('没有这个工具：${action.name}');
    }
  } on ArgumentError catch (error) {
    return _error(error.message?.toString() ?? '参数不对');
  } catch (_) {
    return _error('执行失败，请重试');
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
  for (final meal in Meal.values) {
    if (meal.name == value) return meal;
  }
  return null;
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
    kcalManual: kcal != null,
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

num? _num(Object? value) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value.trim());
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
