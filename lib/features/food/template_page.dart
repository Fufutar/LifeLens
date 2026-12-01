import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'food_picker_page.dart';
import 'food_repository.dart';
import 'food_widgets.dart';
import 'portion_sheet.dart';

/// 我的组合列表：新建、修改、删除。
class TemplatesPage extends StatefulWidget {
  const TemplatesPage({super.key});

  @override
  State<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends State<TemplatesPage> {
  List<MealTemplate> _list = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await const FoodRepository().templates();
    if (mounted) {
      setState(() {
        _list = l;
        _loading = false;
      });
    }
  }

  Future<void> _open([MealTemplate? t]) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => TemplateEditPage(editing: t)),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('我的组合')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _open,
      backgroundColor: LL.brand,
      foregroundColor: Colors.white,
      elevation: 2,
      icon: const Icon(Icons.add_rounded),
      label: const Text('新建组合'),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 100),
      children: [
        const Text(
          '经常一起吃的几样存成一个组合，例如“工作日早餐：鸡蛋 + 牛奶 + 全麦面包”。记饮食时一下全部加入。',
          style: LL.caption,
        ),
        const SizedBox(height: 16),
        if (!_loading && _list.isEmpty)
          const LLCard(
            child: EmptyHint(
              icon: Icons.bookmarks_outlined,
              text: '还没有组合',
              color: LL.food,
            ),
          ),
        for (final t in _list) ...[
          LLCard(
            onTap: () => _open(t),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(t.name, style: LL.title)),
                    Text(
                      '${kcalText(t.total.kcal, t.total.kcalPartial)} kcal',
                      style: LL.number(16),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  t.items
                      .map((i) => '${i.food.displayName} ${fmtG(i.grams)}g')
                      .join('、'),
                  style: LL.caption,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    ),
  );
}

/// 新建 / 修改一个组合
class TemplateEditPage extends StatefulWidget {
  const TemplateEditPage({super.key, this.editing, this.initialItems});

  final MealTemplate? editing;

  /// 从某一餐“存为组合”时带进来的食物
  final List<TemplateItem>? initialItems;

  @override
  State<TemplateEditPage> createState() => _TemplateEditPageState();
}

class _TemplateEditPageState extends State<TemplateEditPage> {
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final List<TemplateItem> _items = [
    ...?widget.editing?.items,
    ...?widget.initialItems,
  ];
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final r = await Navigator.of(context).push<Object>(
      MaterialPageRoute(builder: (_) => const FoodPickerPage(title: '加入组合')),
    );
    if (r is TemplateItem) {
      setState(() {
        _items.add(r);
        _error = null;
      });
    }
  }

  Future<void> _editGrams(int i) async {
    final g = await showLLSheet<double>(
      context,
      builder: (_) => PortionSheet(
        food: _items[i].food,
        initialGrams: _items[i].grams,
        confirmLabel: '确定',
      ),
    );
    if (g != null) {
      setState(() => _items[i] = TemplateItem(food: _items[i].food, grams: g));
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      return setState(() => _error = '给组合起个名字');
    }
    if (_items.isEmpty) return setState(() => _error = '至少加一样食物');
    try {
      await const FoodRepository().saveTemplate(
        id: widget.editing?.id,
        name: _name.text,
        items: _items,
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _error = '保存失败，请重试');
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('删除“${widget.editing!.name}”？'),
        content: const Text('只删除这个组合，已经记过的饮食不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await const FoodRepository().deleteTemplate(widget.editing!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final sum = NutrientSum();
    for (final i in _items) {
      sum.add(i.food.forGrams(i.grams));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editing == null ? '新建组合' : '修改组合'),
        actions: [
          if (widget.editing != null)
            TextButton(
              onPressed: _delete,
              style: TextButton.styleFrom(foregroundColor: LL.danger),
              child: const Text('删除'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
        children: [
          TextField(
            controller: _name,
            maxLength: FoodLimits.maxNamelen,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: const InputDecoration(
              hintText: '组合名称，例如 工作日早餐',
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          if (_items.isNotEmpty) ...[
            LLCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Column(
                children: [
                  for (var i = 0; i < _items.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: LL.line),
                    _ItemRow(
                      item: _items[i],
                      onTap: () => _editGrams(i),
                      onRemove: () => setState(() => _items.removeAt(i)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('合计', style: LL.caption),
                const Spacer(),
                Text(
                  '${kcalText(sum.kcal, sum.kcalPartial)} kcal',
                  style: LL.number(16),
                ),
              ],
            ),
            const SizedBox(height: 6),
            MacroLegend(sum: sum),
            const SizedBox(height: 16),
          ],
          Pressable(
            onTap: _add,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(LL.rMd),
                border: Border.all(color: LL.line, width: 1.5),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, color: LL.food, size: 20),
                  SizedBox(width: 6),
                  Text('加一样食物', style: TextStyle(fontSize: 14, color: LL.food)),
                ],
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: LL.danger, fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(onPressed: _save, child: const Text('保存组合')),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.onTap,
    required this.onRemove,
  });

  final TemplateItem item;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final k = item.food.forGrams(item.grams).kcal;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.food.displayName,
                    style: const TextStyle(fontSize: 15),
                  ),
                  Text('${fmtG(item.grams)} g', style: LL.caption),
                ],
              ),
            ),
            Text(
              k == null ? '—' : '${k.round()} kcal',
              style: const TextStyle(fontSize: 13, color: LL.inkSoft),
            ),
            IconButton(
              tooltip: '从组合里去掉',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: LL.inkFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
