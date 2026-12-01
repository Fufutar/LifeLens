import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'food_repository.dart';

/// 新建 / 修改自定义食物。
/// 营养可以按“每 100 g”填（看包装营养表），也可以按“每份”填（例如一碗牛肉面 550 kcal），
/// 存的时候统一换成每 100 g。返回保存好的 Food。
class CustomFoodPage extends StatefulWidget {
  const CustomFoodPage({super.key, this.editing, this.initialName});

  final Food? editing;
  final String? initialName;

  @override
  State<CustomFoodPage> createState() => _CustomFoodPageState();
}

class _CustomFoodPageState extends State<CustomFoodPage> {
  late final Food? e = widget.editing;

  /// true：按“一份”填；false：按每 100 g 填
  late bool _perServing = e?.servingG != null;
  late final _name = TextEditingController(
    text: e?.name ?? widget.initialName ?? '',
  );
  late final _servingName = TextEditingController(text: e?.servingName ?? '份');
  late final _servingG = TextEditingController(
    text: e?.servingG == null ? '' : fmtG(e!.servingG!),
  );
  late final _kcal = TextEditingController(text: _initial(e?.per100.kcal));
  late final _protein = TextEditingController(
    text: _initial(e?.per100.protein),
  );
  late final _fat = TextEditingController(text: _initial(e?.per100.fat));
  late final _carbs = TextEditingController(text: _initial(e?.per100.carbs));
  String? _error;
  bool _saving = false;

  /// 编辑时把每 100 g 的值换回用户当初填写的口径
  String _initial(double? per100) {
    if (per100 == null) return '';
    final f = e?.servingG == null ? 1.0 : e!.servingG! / 100;
    final v = per100 * f;
    return v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _servingName,
      _servingG,
      _kcal,
      _protein,
      _fat,
      _carbs,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _error = '填一个名字');
    final kcal = _num(_kcal);
    if (kcal == null) return setState(() => _error = '热量必填');
    double factor = 1;
    double? servingG;
    if (_perServing) {
      servingG = _num(_servingG);
      if (servingG == null || servingG <= 0 || servingG > FoodLimits.maxGrams) {
        return setState(() => _error = '一份是多少克？填 1–5000');
      }
      factor = 100 / servingG;
    }
    double? scaled(double? v) => v == null ? null : v * factor;
    final per100 = Nutrients(
      kcal: scaled(kcal),
      protein: scaled(_num(_protein)),
      fat: scaled(_num(_fat)),
      carbs: scaled(_num(_carbs)),
    );
    if (per100.kcal! > FoodLimits.maxKcalPer100) {
      return setState(() => _error = '换算后每 100 g 超过 900 kcal，检查一下数字');
    }
    for (final v in [per100.protein, per100.fat, per100.carbs]) {
      if (v != null && v > 100) {
        return setState(() => _error = '营养素比重量还多，检查一下数字');
      }
    }
    setState(() => _saving = true);
    try {
      final food = await const FoodRepository().saveCustom(
        id: e?.id,
        name: name,
        per100: per100,
        servingG: servingG,
        servingName: _perServing ? _servingName.text : null,
      );
      if (mounted) Navigator.pop(context, food);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '保存失败，请重试';
          _saving = false;
        });
      }
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('移除“${e!.name}”？'),
        content: const Text('搜索里不再出现。已经记过的饮食不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await const FoodRepository().archiveCustom(e!.id);
    if (mounted) Navigator.pop(context);
  }

  Widget _field(
    String label,
    TextEditingController c, {
    String? suffix,
    String? hint,
    bool number = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        SizedBox(width: 72, child: Text(label, style: LL.body)),
        Expanded(
          child: TextField(
            controller: c,
            keyboardType: number
                ? const TextInputType.numberWithOptions(decimal: true)
                : TextInputType.text,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              hintText: hint,
              suffixText: suffix,
              isDense: true,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(e == null ? '新建食物' : '修改食物'),
      actions: [
        if (e != null)
          TextButton(
            onPressed: _remove,
            style: TextButton.styleFrom(foregroundColor: LL.danger),
            child: const Text('移除'),
          ),
        const SizedBox(width: 8),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
      children: [
        LLCard(
          child: Column(
            children: [
              _field('名称', _name, hint: '例如 楼下牛肉面', number: false),
              Row(
                children: [
                  const SizedBox(width: 72, child: Text('按', style: LL.body)),
                  Expanded(
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('每 100 g')),
                        ButtonSegment(value: true, label: Text('每份')),
                      ],
                      selected: {_perServing},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) =>
                          setState(() => _perServing = s.first),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_perServing) ...[
                Row(
                  children: [
                    const SizedBox(
                      width: 72,
                      child: Text('一份是', style: LL.body),
                    ),
                    SizedBox(
                      width: 72,
                      child: TextField(
                        controller: _servingName,
                        maxLength: 4,
                        decoration: const InputDecoration(
                          counterText: '',
                          isDense: true,
                          hintText: '碗',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _servingG,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          suffixText: 'g',
                          isDense: true,
                          hintText: '多少克',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(_perServing ? '一份的营养' : '每 100 g 的营养', style: LL.overline),
        const SizedBox(height: 8),
        LLCard(
          child: Column(
            children: [
              _field('热量', _kcal, suffix: 'kcal', hint: '必填'),
              _field('蛋白质', _protein, suffix: 'g', hint: '不知道可以空着'),
              _field('脂肪', _fat, suffix: 'g', hint: '不知道可以空着'),
              _field('碳水', _carbs, suffix: 'g', hint: '不知道可以空着'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _error ?? '包装食品看背面的营养成分表；外卖、自己做的菜可以按一份估个数。空着的项不会被当成 0。',
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: _error == null ? LL.inkSoft : LL.danger,
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('保存'),
        ),
      ],
    ),
  );
}
