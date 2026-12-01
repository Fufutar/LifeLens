import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'custom_food_page.dart';
import 'food_repository.dart';
import 'food_widgets.dart';
import 'portion_sheet.dart';

/// 选食物 + 填份量。返回 TemplateItem（食物和可食部克数）。
/// 记饮食和编辑组合都用这一页；showTemplates 为 true 时顶部显示“我的组合”，
/// 选中组合返回 MealTemplate。
class FoodPickerPage extends StatefulWidget {
  const FoodPickerPage({
    super.key,
    required this.title,
    this.showTemplates = false,
  });

  final String title;
  final bool showTemplates;

  @override
  State<FoodPickerPage> createState() => _FoodPickerPageState();
}

class _FoodPickerPageState extends State<FoodPickerPage> {
  final _repo = const FoodRepository();
  final _query = TextEditingController();
  Timer? _debounce;
  List<Food> _results = const [];
  List<Food> _recent = const [];
  List<Food> _custom = const [];
  List<MealTemplate> _templates = const [];
  bool _searched = false;

  @override
  void initState() {
    super.initState();
    _loadLists();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadLists() async {
    // 启动时的后台导入如果还没跑完或失败了，这里再确保一次；版本已导入时会立即返回
    try {
      await _repo.ensureBuiltin();
    } catch (_) {
      if (mounted) showLLToast(context, '食物库加载失败，可以先用自定义食物');
    }
    final recent = await _repo.recentFoods();
    final custom = await _repo.customFoods();
    final templates = widget.showTemplates
        ? await _repo.templates()
        : const <MealTemplate>[];
    if (mounted) {
      setState(() {
        _recent = recent;
        _custom = custom;
        _templates = templates;
      });
      if (_query.text.isNotEmpty) _onQuery(_query.text);
    }
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () async {
      final r = await _repo.search(q);
      if (mounted && _query.text == q) {
        setState(() {
          _results = r;
          _searched = q.trim().isNotEmpty;
        });
      }
    });
  }

  Future<void> _pick(Food f) async {
    final last = await _repo.lastGrams(f.id);
    if (!mounted) return;
    final g = await showLLSheet<double>(
      context,
      builder: (_) => PortionSheet(food: f, initialGrams: last),
    );
    if (g != null && mounted) {
      Navigator.pop(context, TemplateItem(food: f, grams: g));
    }
  }

  Future<void> _newCustom() async {
    final f = await Navigator.of(context).push<Food>(
      MaterialPageRoute(
        builder: (_) => CustomFoodPage(initialName: _query.text.trim()),
      ),
    );
    if (f == null || !mounted) return;
    await _loadLists();
    await _pick(f);
  }

  Future<void> _editCustom(Food f) async {
    await Navigator.of(
      context,
    ).push<Food>(MaterialPageRoute(builder: (_) => CustomFoodPage(editing: f)));
    await _loadLists();
    if (_searched) _onQuery(_query.text);
  }

  Widget _section(String title, List<Widget> rows, {Widget? action}) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: LL.overline)),
            ?action,
          ],
        ),
        const SizedBox(height: 6),
        LLCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: LL.line),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _foodRow(Food f) => FoodRow(
    food: f,
    onTap: () => _pick(f),
    trailing: f.isCustom
        ? IconButton(
            tooltip: '修改',
            visualDensity: VisualDensity.compact,
            onPressed: () => _editCustom(f),
            icon: const Icon(Icons.edit_outlined, size: 18, color: LL.inkFaint),
          )
        : null,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 10),
          child: TextField(
            controller: _query,
            autofocus: _recent.isEmpty && _custom.isEmpty,
            onChanged: _onQuery,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: '搜索食物，例如 米饭、鸡蛋',
              prefixIcon: const Icon(Icons.search_rounded, color: LL.inkFaint),
              suffixIcon: _query.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _query.clear();
                        _onQuery('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: _searched ? _searchView() : _browseView(),
          ),
        ),
      ],
    ),
  );

  List<Widget> _searchView() => [
    if (_results.isEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(
          '食物库里没有“${_query.text.trim()}”。\n菜品、外卖、包装食品可以自己建一个。',
          textAlign: TextAlign.center,
          style: LL.caption,
        ),
      )
    else
      _section('找到 ${_results.length >= 40 ? '40+' : _results.length} 个', [
        for (final f in _results) _foodRow(f),
      ]),
    _NewCustomButton(
      label: _query.text.trim().isEmpty
          ? '新建自定义食物'
          : '新建“${_query.text.trim()}”',
      onTap: _newCustom,
    ),
  ];

  List<Widget> _browseView() => [
    if (widget.showTemplates && _templates.isNotEmpty)
      _section('我的组合', [
        for (final t in _templates)
          InkWell(
            onTap: () => Navigator.pop(context, t),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.items.map((i) => i.food.displayName).join(' + '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LL.caption,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${kcalText(t.total.kcal, t.total.kcalPartial)} kcal',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ]),
    if (_recent.isNotEmpty)
      _section('最近吃过', [for (final f in _recent) _foodRow(f)]),
    if (_custom.isNotEmpty)
      _section('我的食物', [for (final f in _custom) _foodRow(f)]),
    if (_recent.isEmpty && _custom.isEmpty && _templates.isEmpty)
      const Padding(
        padding: EdgeInsets.only(bottom: 18),
        child: Text(
          '食物库收录了 1600 多种常见食材，直接搜就行。\n菜品和外卖可以新建自定义食物，存一次以后都能用。',
          style: TextStyle(fontSize: 13, height: 1.6, color: LL.inkSoft),
        ),
      ),
    _NewCustomButton(label: '新建自定义食物', onTap: _newCustom),
  ];
}

class _NewCustomButton extends StatelessWidget {
  const _NewCustomButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LL.rMd),
        border: Border.all(color: LL.line, width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.add_rounded, color: LL.food, size: 20),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, color: LL.food),
            ),
          ),
        ],
      ),
    ),
  );
}
