import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';

import '../../data/app_database.dart';
import 'food_lookup.dart';

const builtinAsset = 'assets/foods_cn6.json';
const builtinSource = 'cn6';
const customSource = 'custom';

/// flags 位，和 tool/build_food_db.py 一致
const flagTrace = 1;
const flagDerived = 2;

enum Meal {
  breakfast('早餐'),
  lunch('午餐'),
  dinner('晚餐'),
  snack('加餐');

  const Meal(this.label);
  final String label;

  /// 按当前时间猜一个默认餐次，用户可以改
  static Meal guess(DateTime t) {
    final h = t.hour;
    if (h >= 5 && h < 10) return breakfast;
    if (h >= 10 && h < 15) return lunch;
    if (h >= 17 && h < 21) return dinner;
    return snack;
  }
}

/// 营养四项。值为 null 表示“不知道”，求和时会传染：只要有一项未知，合计就标成不完整。
class Nutrients {
  const Nutrients({this.kcal, this.protein, this.fat, this.carbs});

  final double? kcal;
  final double? protein;
  final double? fat;
  final double? carbs;

  static const zero = Nutrients(kcal: 0, protein: 0, fat: 0, carbs: 0);

  Nutrients scale(double f) => Nutrients(
    kcal: kcal == null ? null : kcal! * f,
    protein: protein == null ? null : protein! * f,
    fat: fat == null ? null : fat! * f,
    carbs: carbs == null ? null : carbs! * f,
  );
}

/// 一组营养的合计，同时记住哪些项有缺失，界面据此写“至少”。
class NutrientSum {
  double kcal = 0, protein = 0, fat = 0, carbs = 0;
  bool kcalPartial = false,
      proteinPartial = false,
      fatPartial = false,
      carbsPartial = false;
  int count = 0;

  void add(Nutrients n) {
    count++;
    n.kcal == null ? kcalPartial = true : kcal += n.kcal!;
    n.protein == null ? proteinPartial = true : protein += n.protein!;
    n.fat == null ? fatPartial = true : fat += n.fat!;
    n.carbs == null ? carbsPartial = true : carbs += n.carbs!;
  }
}

class Food {
  const Food({
    required this.id,
    required this.source,
    required this.name,
    required this.per100,
    this.code,
    this.category,
    this.ediblePct = 100,
    this.fiber,
    this.sodium,
    this.flags = 0,
    this.servingG,
    this.servingName,
    this.archived = false,
  });

  final int id;
  final String source;
  final String? code;
  final String name;
  final String? category;

  /// 可食部比例。鸡蛋 87 表示带壳 100 g 里能吃的是 87 g
  final int ediblePct;

  /// 每 100 g 可食部
  final Nutrients per100;
  final double? fiber;
  final double? sodium;
  final int flags;

  /// 自定义食物可以设“一份”的克数，例如“一碗 250 g”
  final double? servingG;
  final String? servingName;
  final bool archived;

  bool get isCustom => source == customSource;

  /// 名称里的“（代表值）”对用户没有意义，展示时去掉
  String get displayName => name.replaceAll('（代表值）', '').replaceAll('，代表值', '');

  Nutrients forGrams(double edibleGrams) => per100.scale(edibleGrams / 100);

  /// 带皮带壳的毛重换算成可食部
  double edibleFromWhole(double wholeGrams) => wholeGrams * ediblePct / 100;
}

class MealItem {
  const MealItem({
    required this.id,
    required this.day,
    required this.meal,
    required this.name,
    required this.grams,
    required this.nutrients,
    required this.createdAt,
    this.foodId,
  });

  final int id;
  final DateTime day;
  final Meal meal;
  final int? foodId;
  final String name;

  /// 可食部克数
  final double grams;
  final Nutrients nutrients;
  final DateTime createdAt;
}

class TemplateItem {
  const TemplateItem({required this.food, required this.grams});
  final Food food;
  final double grams;
}

class MealTemplate {
  const MealTemplate({
    required this.id,
    required this.name,
    required this.items,
  });

  final int id;
  final String name;
  final List<TemplateItem> items;

  NutrientSum get total {
    final s = NutrientSum();
    for (final i in items) {
      s.add(i.food.forGrams(i.grams));
    }
    return s;
  }
}

abstract final class FoodLimits {
  static const maxGrams = 5000.0;
  static const maxKcalPer100 = 900.0;
  static const maxNamelen = 30;
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDayKey(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String fmtG(double g) =>
    g == g.roundToDouble() ? g.round().toString() : g.toStringAsFixed(1);

class FoodRepository {
  const FoodRepository();

  /// 内置食物库导入。按 assets 里的版本号判断，版本没变就跳过。
  /// 已有数据用 code 匹配更新，不删除旧条目，保证历史记录和组合里引用的 id 不失效。
  Future<void> ensureBuiltin() async {
    final db = await AppDatabase.instance.database;
    final raw = await rootBundle.loadString(builtinAsset);
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final regional = jsonDecode(
      await rootBundle.loadString('assets/regional_dishes.json'),
    ) as Map<String, dynamic>;
    final version = "${data['version']}-daily1-${regional['version']}";
    final cur = await db.query(
      'kv',
      where: 'key = ?',
      whereArgs: ['foods_version'],
    );
    if (cur.isNotEmpty && cur.first['value'] == version) return;
    final foods = [
      ...(data['foods'] as List),
      ...(regional['foods'] as List),
      ...(jsonDecode(await rootBundle.loadString('assets/daily_foods.json'))
          as List),
    ].cast<List<dynamic>>();
    await db.transaction((txn) async {
      // 不用 REPLACE：它会先删再插，id 变了，历史和组合里的引用就断了。
      // 也不用 UPSERT 语法：老设备的 SQLite 不支持。先查已有的 code，再分别更新或插入。
      final existing = {
        for (final r in await txn.query(
          'foods',
          columns: ['code'],
          where: 'source = ?',
          whereArgs: [builtinSource],
        ))
          r['code'] as String,
      };
      final batch = txn.batch();
      for (final f in foods) {
        final row = {
          'source': builtinSource,
          'code': f[0],
          'name': f[1],
          'category': f[2],
          'edible_pct': f[3],
          'kcal': f[4],
          'protein': f[5],
          'fat': f[6],
          'carbs': f[7],
          'fiber': f[8],
          'sodium': f[9],
          'flags': f[10],
        };
        if (existing.contains(f[0])) {
          batch.update(
            'foods',
            row,
            where: 'source = ? AND code = ?',
            whereArgs: [builtinSource, f[0]],
          );
        } else {
          batch.insert('foods', row);
        }
      }
      await batch.commit(noResult: true);
      await txn.insert('kv', {
        'key': 'foods_version',
        'value': version,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<List<Food>> search(String query, {int limit = 40}) async {
    final queryKey = foodKey(query);
    if (queryKey.isEmpty || limit <= 0) return [];
    final db = await AppDatabase.instance.database;
    final index = await db.query(
      'foods',
      columns: ['id', 'name', 'source'],
      where: 'archived = 0',
    );
    final matches = <({int id, int score, bool custom, int length})>[];
    for (final row in index) {
      final name = row['name'] as String;
      final score = foodMatchKey(foodKey(name), queryKey);
      if (score > 0) {
        matches.add((
          id: row['id'] as int,
          score: score,
          custom: row['source'] == customSource,
          length: name.length,
        ));
      }
    }
    matches.sort((a, b) {
      if (a.score != b.score) return b.score.compareTo(a.score);
      if (a.custom != b.custom) return a.custom ? -1 : 1;
      if (a.length != b.length) return a.length.compareTo(b.length);
      return a.id.compareTo(b.id);
    });
    final ids = matches.take(limit).map((m) => m.id).toList();
    if (ids.isEmpty) return [];
    final rows = await db.query(
      'foods',
      where: 'id IN (${List.filled(ids.length, "?").join(",")})',
      whereArgs: ids,
    );
    final byId = {for (final r in rows) r['id']: _food(r)};
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  /// 最近吃过的食物，按最后一次出现排序，用于“常吃”
  Future<List<Food>> recentFoods({int limit = 12}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery(
      '''
      SELECT f.* FROM foods f
      JOIN (
        SELECT food_id, MAX(created_at_ms) AS t FROM meal_items
        WHERE food_id IS NOT NULL GROUP BY food_id
      ) m ON m.food_id = f.id
      WHERE f.archived = 0
      ORDER BY m.t DESC
      LIMIT ?
    ''',
      [limit],
    );
    return rows.map(_food).toList();
  }

  /// 某个食物上次吃了多少克，用来做默认值
  Future<double?> lastGrams(int foodId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'meal_items',
      columns: ['grams'],
      where: 'food_id = ?',
      whereArgs: [foodId],
      orderBy: 'created_at_ms DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : (rows.first['grams'] as num).toDouble();
  }

  Future<Food?> byId(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('foods', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _food(rows.first);
  }

  // ---- 自定义食物 ----

  Future<List<Food>> customFoods() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'foods',
      where: 'source = ? AND archived = 0',
      whereArgs: [customSource],
      orderBy: 'id DESC',
    );
    return rows.map(_food).toList();
  }

  /// 自定义食物按“每 100 g”或“每份”填写，这里统一换算成每 100 g 存。
  Future<Food> saveCustom({
    int? id,
    required String name,
    required Nutrients per100,
    double? servingG,
    String? servingName,
  }) async {
    final n = name.trim();
    if (n.isEmpty || n.length > FoodLimits.maxNamelen) {
      throw ArgumentError.value(name, 'name', '名称 1–30 个字');
    }
    final k = per100.kcal;
    if (k == null || k < 0 || k > FoodLimits.maxKcalPer100) {
      throw ArgumentError.value(k, 'kcal', '每 100 g 热量应在 0–900 kcal');
    }
    for (final v in [per100.protein, per100.fat, per100.carbs]) {
      if (v != null && (v < 0 || v > 100)) {
        throw ArgumentError.value(v, 'macro', '每 100 g 的营养素不能超过 100 g');
      }
    }
    final row = {
      'source': customSource,
      'name': n,
      'kcal': k,
      'protein': per100.protein,
      'fat': per100.fat,
      'carbs': per100.carbs,
      'serving_g': servingG,
      'serving_name': servingName?.trim().isEmpty ?? true
          ? null
          : servingName!.trim(),
    };
    final db = await AppDatabase.instance.database;
    final newId = id ?? await db.insert('foods', row);
    if (id != null) {
      await db.update('foods', row, where: 'id = ?', whereArgs: [id]);
    }
    return (await byId(newId))!;
  }

  /// 不真正删除：历史记录里存的是快照，组合里引用的会在组合里标出来
  Future<void> archiveCustom(int id) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'foods',
      {'archived': 1},
      where: 'id = ? AND source = ?',
      whereArgs: [id, customSource],
    );
  }

  // ---- 饮食记录 ----

  Future<int> addItem({
    required DateTime day,
    required Meal meal,
    required Food food,
    required double grams,
  }) async {
    _checkGrams(grams);
    final n = food.forGrams(grams);
    final db = await AppDatabase.instance.database;
    return db.insert('meal_items', _itemRow(day, meal, food, grams, n));
  }

  /// 一次加多项（来自组合），放在一个事务里，要么全成功要么全不写
  Future<List<int>> addItems({
    required DateTime day,
    required Meal meal,
    required List<TemplateItem> items,
  }) async {
    for (final i in items) {
      _checkGrams(i.grams);
    }
    final db = await AppDatabase.instance.database;
    final ids = <int>[];
    await db.transaction((txn) async {
      for (final i in items) {
        ids.add(
          await txn.insert(
            'meal_items',
            _itemRow(day, meal, i.food, i.grams, i.food.forGrams(i.grams)),
          ),
        );
      }
    });
    return ids;
  }

  /// 改克数、餐次、食物或日期。克数或食物变了会重新计算营养；
  /// 原食物已不存在且没指定新食物时，按比例缩放旧快照。
  Future<void> updateItem(
    MealItem item, {
    double? grams,
    Meal? meal,
    int? foodId,
    DateTime? day,
  }) async {
    final g = grams ?? item.grams;
    _checkGrams(g);
    final Food? food;
    if (foodId != null) {
      food = await byId(foodId);
      if (food == null) {
        throw ArgumentError.value(foodId, 'foodId', '食物不存在');
      }
    } else {
      food = item.foodId == null ? null : await byId(item.foodId!);
    }
    final n = food != null
        ? food.forGrams(g)
        : item.nutrients.scale(g / item.grams);
    final db = await AppDatabase.instance.database;
    await db.update(
      'meal_items',
      {
        'day': day != null ? dayKey(day) : dayKey(item.day),
        'grams': g,
        'meal': (meal ?? item.meal).name,
        'food_id': food?.id ?? item.foodId,
        'name': food?.displayName ?? item.name,
        'kcal': n.kcal,
        'protein': n.protein,
        'fat': n.fat,
        'carbs': n.carbs,
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteItems(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await AppDatabase.instance.database;
    await db.delete(
      'meal_items',
      where: 'id IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids,
    );
  }

  /// 撤销删除：按原样写回，包括创建时间
  Future<void> restoreItem(MealItem i) async {
    final db = await AppDatabase.instance.database;
    await db.insert('meal_items', {
      'day': dayKey(i.day),
      'meal': i.meal.name,
      'food_id': i.foodId,
      'name': i.name,
      'grams': i.grams,
      'kcal': i.nutrients.kcal,
      'protein': i.nutrients.protein,
      'fat': i.nutrients.fat,
      'carbs': i.nutrients.carbs,
      'created_at_ms': i.createdAt.millisecondsSinceEpoch,
    });
  }

  /// first 到 last（含）每天的饮食，趋势页用。day 是补零的 yyyy-MM-dd，可以直接比大小
  Future<List<MealItem>> itemsBetween(DateTime first, DateTime last) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'meal_items',
      where: 'day >= ? AND day <= ?',
      whereArgs: [dayKey(first), dayKey(last)],
    );
    return rows.map(_item).toList();
  }

  Future<List<MealItem>> itemsForDay(DateTime day) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'meal_items',
      where: 'day = ?',
      whereArgs: [dayKey(day)],
      orderBy: 'created_at_ms ASC, id ASC',
    );
    return rows.map(_item).toList();
  }

  /// 最近若干条饮食记录，给 AI 工具定位“刚才的牛奶”这类指代用。
  Future<List<MealItem>> recentItems({int limit = 30}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'meal_items',
      orderBy: 'created_at_ms DESC, id DESC',
      limit: limit,
    );
    return rows.map(_item).toList();
  }

  Future<MealItem?> itemById(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'meal_items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _item(rows.first);
  }

  // ---- 固定组合 ----

  Future<List<MealTemplate>> templates() async {
    final db = await AppDatabase.instance.database;
    final ts = await db.query('meal_templates', orderBy: 'id DESC');
    final out = <MealTemplate>[];
    for (final t in ts) {
      final rows = await db.rawQuery(
        '''
        SELECT f.*, i.grams AS t_grams FROM meal_template_items i
        JOIN foods f ON f.id = i.food_id
        WHERE i.template_id = ?
        ORDER BY i.position ASC, i.id ASC
      ''',
        [t['id']],
      );
      out.add(
        MealTemplate(
          id: t['id'] as int,
          name: t['name'] as String,
          items: [
            for (final r in rows)
              TemplateItem(
                food: _food(r),
                grams: (r['t_grams'] as num).toDouble(),
              ),
          ],
        ),
      );
    }
    return out;
  }

  Future<void> saveTemplate({
    int? id,
    required String name,
    required List<TemplateItem> items,
  }) async {
    final n = name.trim();
    if (n.isEmpty || n.length > FoodLimits.maxNamelen) {
      throw ArgumentError.value(name, 'name', '名称 1–30 个字');
    }
    if (items.isEmpty) throw ArgumentError('组合里至少要有一样食物');
    for (final i in items) {
      _checkGrams(i.grams);
    }
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final tid =
          id ??
          await txn.insert('meal_templates', {
            'name': n,
            'created_at_ms': DateTime.now().millisecondsSinceEpoch,
          });
      if (id != null) {
        await txn.update(
          'meal_templates',
          {'name': n},
          where: 'id = ?',
          whereArgs: [id],
        );
        await txn.delete(
          'meal_template_items',
          where: 'template_id = ?',
          whereArgs: [id],
        );
      }
      for (var k = 0; k < items.length; k++) {
        await txn.insert('meal_template_items', {
          'template_id': tid,
          'food_id': items[k].food.id,
          'grams': items[k].grams,
          'position': k,
        });
      }
    });
  }

  Future<void> deleteTemplate(int id) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      await txn.delete(
        'meal_template_items',
        where: 'template_id = ?',
        whereArgs: [id],
      );
      await txn.delete('meal_templates', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ----

  static void _checkGrams(double g) {
    if (!g.isFinite || g <= 0 || g > FoodLimits.maxGrams) {
      throw ArgumentError.value(g, 'grams', '份量应在 0–5000 克');
    }
  }

  static Map<String, Object?> _itemRow(
    DateTime day,
    Meal meal,
    Food food,
    double grams,
    Nutrients n,
  ) => {
    'day': dayKey(day),
    'meal': meal.name,
    'food_id': food.id,
    'name': food.displayName,
    'grams': grams,
    'kcal': n.kcal,
    'protein': n.protein,
    'fat': n.fat,
    'carbs': n.carbs,
    'created_at_ms': DateTime.now().millisecondsSinceEpoch,
  };

  static double? _d(Object? v) => v == null ? null : (v as num).toDouble();

  static Food _food(Map<String, Object?> r) => Food(
    id: r['id'] as int,
    source: r['source'] as String,
    code: r['code'] as String?,
    name: r['name'] as String,
    category: r['category'] as String?,
    ediblePct: r['edible_pct'] as int? ?? 100,
    per100: Nutrients(
      kcal: _d(r['kcal']),
      protein: _d(r['protein']),
      fat: _d(r['fat']),
      carbs: _d(r['carbs']),
    ),
    fiber: _d(r['fiber']),
    sodium: _d(r['sodium']),
    flags: r['flags'] as int? ?? 0,
    servingG: _d(r['serving_g']),
    servingName: r['serving_name'] as String?,
    archived: (r['archived'] as int? ?? 0) != 0,
  );

  static MealItem _item(Map<String, Object?> r) => MealItem(
    id: r['id'] as int,
    day: parseDayKey(r['day'] as String),
    meal:
        Meal.values.where((m) => m.name == r['meal']).firstOrNull ?? Meal.snack,
    foodId: r['food_id'] as int?,
    name: r['name'] as String,
    grams: (r['grams'] as num).toDouble(),
    nutrients: Nutrients(
      kcal: _d(r['kcal']),
      protein: _d(r['protein']),
      fat: _d(r['fat']),
      carbs: _d(r['carbs']),
    ),
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at_ms'] as int),
  );
}
