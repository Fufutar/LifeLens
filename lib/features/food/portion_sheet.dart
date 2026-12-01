import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'food_repository.dart';
import 'food_widgets.dart';
import 'food_lookup.dart';

/// 选好食物后填份量。返回可食部克数。
/// 默认按可食部（实际吃进去的）；带皮带壳的食物可切到“整个/带壳”，按可食部比例换算。
class PortionSheet extends StatefulWidget {
  const PortionSheet({
    super.key,
    required this.food,
    this.initialGrams,
    this.confirmLabel = '加入',
  });

  final Food food;
  final double? initialGrams;
  final String confirmLabel;

  @override
  State<PortionSheet> createState() => _PortionSheetState();
}

class _PortionSheetState extends State<PortionSheet> {
  late final Food f = widget.food;
  late final bool _hasWaste = f.ediblePct < 100;
  late final double _start = widget.initialGrams ?? f.servingG ?? 100;
  late final _controller = TextEditingController(text: fmtG(_start));

  /// true：输入框里是带皮带壳的毛重
  bool _whole = false;
  (String, double)? _size;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double? get _typed =>
      double.tryParse(_controller.text.trim().replaceAll(',', '.'));

  double? get _edibleGrams {
    final t = _typed;
    if (t == null || !t.isFinite || t > 100000 || t < 0) return null;
    if (_size != null) return f.edibleFromWhole(t * _size!.$2);
    return _whole ? f.edibleFromWhole(t) : t;
  }

  void _set(double g) => setState(() {
    _size = null;
    _controller.text = fmtG(g);
    _error = null;
  });

  void _toggleWhole(bool whole) {
    if (whole == _whole) return;
    // 切换时把数字一起换算，保持吃进去的量不变
    final t = _typed;
    setState(() {
      _whole = whole;
      if (t != null) {
        _controller.text = fmtG(
          whole
              ? (t * 100 / f.ediblePct).roundToDouble()
              : f.edibleFromWhole(t).roundToDouble(),
        );
      }
    });
  }

  void _submit() {
    final g = _edibleGrams;
    if (g == null || !g.isFinite || g <= 0 || g > FoodLimits.maxGrams) {
      setState(() => _error = '请输入 1–5000 克');
      return;
    }
    Navigator.pop(context, (g * 10).round() / 10);
  }

  @override
  Widget build(BuildContext context) {
    final g = _edibleGrams;
    final n = g == null || !g.isFinite ? null : f.forGrams(g);
    final sum = NutrientSum();
    if (n != null) sum.add(n);
    final quick = <(String, double)>[
      if (f.servingG != null) ('一${f.servingName ?? '份'}', f.servingG!),
      ('50 g', 50),
      ('100 g', 100),
      ('200 g', 200),
    ];
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(f.displayName, style: LL.title),
          const SizedBox(height: 2),
          Text(
            f.per100.kcal == null
                ? '这个食物没有热量数据'
                : '每 100 g ${f.per100.kcal!.round()} kcal'
                      '${f.flags & flagDerived != 0 ? '（估算）' : ''}',
            style: LL.caption,
          ),
          const SizedBox(height: 14),
          if (portionSizes(f.code).isNotEmpty) ...[
            Wrap(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('克'),
                  selected: _size == null,
                  onSelected: (_) {
                    final grams = _edibleGrams;
                    setState(() {
                      _size = null;
                      _whole = false;
                      _controller.text = fmtG(grams ?? 100);
                      _error = null;
                    });
                  },
                ),
                for (final size in portionSizes(f.code))
                  ChoiceChip(
                    label: Text(size.$1),
                    selected: _size == size,
                    onSelected: (_) => setState(() {
                      if (_size == null) _controller.text = '1';
                      _size = size;
                      _whole = false;
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (_hasWaste && _size == null) ...[
            Row(
              children: [
                Expanded(
                  child: _Toggle(
                    label: '吃进去的',
                    selected: !_whole,
                    onTap: () => _toggleWhole(false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Toggle(
                    label: '整个 / 带壳称重',
                    selected: _whole,
                    onTap: () => _toggleWhole(true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (_size == null)
            Row(
              children: [
                for (var i = 0; i < quick.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Pressable(
                      onTap: () => _set(quick[i].$2),
                      child: Container(
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: LL.surfaceMuted,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          quick[i].$1,
                          maxLines: 1,
                          style: const TextStyle(fontSize: 13, color: LL.ink),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: portionSizes(f.code).isEmpty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
            style: LL.number(26),
            decoration: InputDecoration(
              suffixText: _size?.$1 ?? 'g',
              errorText: _error,
              helperText: _size != null && g != null
                  ? '约 ${fmtG((_typed! * _size!.$2).roundToDouble())} g · 可食部约 ${fmtG(g.roundToDouble())} g'
                  : _whole && g != null
                  ? '可食部 ${f.ediblePct}%，实际吃进去约 ${fmtG(g.roundToDouble())} g'
                  : null,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: LL.foodSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: n == null
                ? const Text('输入克数后显示营养', style: LL.caption)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        n.kcal == null ? '热量未知' : '${n.kcal!.round()} kcal',
                        style: LL.number(22, color: LL.food),
                      ),
                      const SizedBox(height: 6),
                      MacroLine(
                        protein: gText(n.protein),
                        fat: gText(n.fat),
                        carbs: gText(n.carbs),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(vertical: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? LL.foodSoft : LL.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? LL.food : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: selected ? LL.food : LL.inkSoft,
        ),
      ),
    ),
  );
}
