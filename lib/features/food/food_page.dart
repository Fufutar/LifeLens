import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'food_picker_page.dart';
import 'food_repository.dart';
import 'food_widgets.dart';
import 'portion_sheet.dart';
import 'template_page.dart';

class FoodPage extends StatefulWidget {
  const FoodPage({super.key, required this.onChanged, this.initialMeal});

  final VoidCallback onChanged;
  final Meal? initialMeal;

  @override
  State<FoodPage> createState() => _FoodPageState();
}

class _FoodPageState extends State<FoodPage> {
  final _repo = const FoodRepository();
  DateTime _day = _today();
  List<MealItem> _items = const [];
  bool _loading = true;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    _reload().then((_) {
      // 从首页“记一餐”进来时直接打开选食物
      if (widget.initialMeal != null && mounted) _add(widget.initialMeal!);
    });
  }

  Future<void> _reload() async {
    final items = await _repo.itemsForDay(_day);
    if (mounted) {
      setState(() {
        _items = items;
        _loading = false;
      });
    }
  }

  Future<void> _changed() async {
    await _reload();
    widget.onChanged();
  }

  void _shiftDay(int d) {
    final next = DateTime(_day.year, _day.month, _day.day + d);
    if (next.isAfter(_today())) return;
    setState(() => _day = next);
    _reload();
  }

  Future<void> _add(Meal meal) async {
    final r = await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (_) =>
            FoodPickerPage(title: '加到${meal.label}', showTemplates: true),
      ),
    );
    if (r == null || !mounted) return;
    try {
      final List<int> ids;
      String msg;
      if (r is TemplateItem) {
        ids = [
          await _repo.addItem(
            day: _day,
            meal: meal,
            food: r.food,
            grams: r.grams,
          ),
        ];
        msg = '已加入 ${r.food.displayName} ${fmtG(r.grams)}g';
      } else if (r is MealTemplate) {
        ids = await _repo.addItems(day: _day, meal: meal, items: r.items);
        msg = '已加入“${r.name}” ${r.items.length} 样';
      } else {
        return;
      }
      HapticFeedback.lightImpact();
      await _changed();
      if (mounted) {
        showLLToast(
          context,
          msg,
          onUndo: () async {
            await _repo.deleteItems(ids);
            await _changed();
          },
        );
      }
    } catch (_) {
      if (mounted) showLLToast(context, '保存失败，请重试');
    }
  }

  Future<void> _edit(MealItem item) async {
    final food = item.foodId == null ? null : await _repo.byId(item.foodId!);
    if (!mounted) return;
    if (food == null) {
      showLLToast(context, '这个食物已被移除，只能删除这条记录');
      return;
    }
    final g = await showLLSheet<double>(
      context,
      builder: (_) => PortionSheet(
        food: food,
        initialGrams: item.grams,
        confirmLabel: '保存',
      ),
    );
    if (g == null || g == item.grams) return;
    await _repo.updateItem(item, grams: g);
    await _changed();
  }

  Future<void> _delete(MealItem item) async {
    setState(() => _items = _items.where((i) => i.id != item.id).toList());
    await _repo.deleteItems([item.id]);
    await _changed();
    if (!mounted) return;
    showLLToast(
      context,
      '已删除 ${item.name}',
      onUndo: () async {
        await _repo.restoreItem(item);
        await _changed();
      },
    );
  }

  Future<void> _saveAsTemplate(Meal meal, List<MealItem> items) async {
    final foods = <TemplateItem>[];
    for (final i in items) {
      final f = i.foodId == null ? null : await _repo.byId(i.foodId!);
      if (f != null) foods.add(TemplateItem(food: f, grams: i.grams));
    }
    if (!mounted || foods.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => TemplateEditPage(initialItems: foods)),
    );
  }

  String get _dayTitle {
    final rel = relativeDay(_day);
    if (rel == '今天' || rel == '昨天') return rel;
    return '${_day.month}月${_day.day}日 ${weekdayNames[_day.weekday - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final total = NutrientSum();
    for (final i in _items) {
      total.add(i.nutrients);
    }
    final isToday = _day == _today();
    return Scaffold(
      appBar: AppBar(
        title: const Text('饮食'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const TemplatesPage()),
            ),
            style: TextButton.styleFrom(foregroundColor: LL.inkSoft),
            icon: const Icon(Icons.bookmarks_outlined, size: 18),
            label: const Text('我的组合'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
        children: [
          // 日期切换
          Row(
            children: [
              IconButton(
                tooltip: '前一天',
                onPressed: () => _shiftDay(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  _dayTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: '后一天',
                onPressed: isToday ? null : () => _shiftDay(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LLCard(
            color: LL.foodSoft,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    AnimatedNumber(value: total.kcal, style: LL.number(36)),
                    const SizedBox(width: 4),
                    const Text('kcal', style: LL.caption),
                    const Spacer(),
                    Text(
                      total.count == 0 ? '还没有记录' : '${total.count} 样食物',
                      style: const TextStyle(fontSize: 12, color: LL.food),
                    ),
                  ],
                ),
                if (total.kcalPartial)
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Text(
                      '有食物缺少热量数据，实际可能更多',
                      style: TextStyle(fontSize: 11, color: LL.inkSoft),
                    ),
                  ),
                const SizedBox(height: 12),
                MacroBar(sum: total),
                const SizedBox(height: 8),
                MacroLegend(sum: total),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (!_loading)
            for (final m in Meal.values) ...[
              _MealSection(
                meal: m,
                items: _items.where((i) => i.meal == m).toList(),
                onAdd: () => _add(m),
                onEdit: _edit,
                onDelete: _delete,
                onSaveTemplate: (items) => _saveAsTemplate(m, items),
              ),
              const SizedBox(height: 14),
            ],
          const Text(
            '食材参考《中国食物成分表》第 6 版。八大菜系菜品采用 Guan 等人的研究配方估算（Figshare 32721765 v2，CC BY 4.0）。'
            '标“—”的是原表未测定，不按 0 算。',
            style: TextStyle(fontSize: 11, height: 1.5, color: LL.inkFaint),
          ),
        ],
      ),
    );
  }
}

class _MealSection extends StatelessWidget {
  const _MealSection({
    required this.meal,
    required this.items,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onSaveTemplate,
  });

  final Meal meal;
  final List<MealItem> items;
  final VoidCallback onAdd;
  final ValueChanged<MealItem> onEdit;
  final ValueChanged<MealItem> onDelete;
  final ValueChanged<List<MealItem>> onSaveTemplate;

  @override
  Widget build(BuildContext context) {
    final sum = NutrientSum();
    for (final i in items) {
      sum.add(i.nutrients);
    }
    return LLCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LL.rLg),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 6),
              child: Row(
                children: [
                  Text(meal.label, style: LL.title),
                  const SizedBox(width: 8),
                  if (items.isNotEmpty)
                    Text(
                      '${kcalText(sum.kcal, sum.kcalPartial)} kcal',
                      style: const TextStyle(fontSize: 13, color: LL.inkSoft),
                    ),
                  const Spacer(),
                  if (items.length >= 2)
                    IconButton(
                      tooltip: '把这一餐存为组合',
                      onPressed: () => onSaveTemplate(items),
                      icon: const Icon(
                        Icons.bookmark_add_outlined,
                        size: 20,
                        color: LL.inkFaint,
                      ),
                    ),
                  IconButton(
                    tooltip: '添加到${meal.label}',
                    onPressed: onAdd,
                    style: IconButton.styleFrom(
                      backgroundColor: LL.foodSoft,
                      foregroundColor: LL.food,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 20),
                  ),
                ],
              ),
            ),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '还没记',
                    style: TextStyle(fontSize: 13, color: LL.inkFaint),
                  ),
                ),
              )
            else
              for (final i in items)
                _ItemRow(
                  key: ValueKey(i.id),
                  item: i,
                  onTap: () => onEdit(i),
                  onDelete: () => onDelete(i),
                ),
            if (items.isNotEmpty) const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.onTap,
    required this.onDelete,
  });

  final MealItem item;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final n = item.nutrients;
    return Dismissible(
      key: ValueKey('meal-${item.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        color: const Color(0xFFFBE9E6),
        child: const Icon(Icons.delete_outline_rounded, color: LL.danger),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${fmtG(item.grams)} g · 蛋白 ${gText(n.protein)} · 脂肪 ${gText(n.fat)} · 碳水 ${gText(n.carbs)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: LL.inkFaint),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                n.kcal == null ? '—' : '${n.kcal!.round()}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
