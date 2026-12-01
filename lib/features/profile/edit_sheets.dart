import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';

/// 设置类页面的一行：左边名称，右边当前值，点开编辑。
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.placeholder = false,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  /// 值是“未填写”之类的占位时用浅色
  final bool placeholder;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 15, color: LL.ink)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                color: placeholder ? LL.inkFaint : LL.inkSoft,
              ),
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: LL.inkFaint, size: 20),
        ],
      ),
    ),
  );
}

/// 一组设置行，放在同一张卡片里，中间用细线分隔。
class SettingGroup extends StatelessWidget {
  const SettingGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (title != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(title!, style: LL.overline),
        ),
      LLCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LL.rLg),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: LL.line, indent: 16),
                children[i],
              ],
            ],
          ),
        ),
      ),
    ],
  );
}

class Choice<T> {
  const Choice(this.value, this.label, [this.detail]);
  final T value;
  final String label;
  final String? detail;
}

/// 单选弹层。选中即返回，不需要再点保存。
/// 返回值包一层，用来区分“选了不填写”(value 为 null) 和“直接关掉”(整体为 null)。
Future<({T? value})?> pickChoice<T>(
  BuildContext context, {
  required String title,
  required List<Choice<T>> choices,
  required T? current,
  String? clearLabel = '不填写',
}) => showLLSheet<({T? value})>(
  context,
  builder: (context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: LL.title),
      const SizedBox(height: 14),
      for (final c in choices)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _ChoiceTile(
            label: c.label,
            detail: c.detail,
            selected: c.value == current,
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.pop(context, (value: c.value));
            },
          ),
        ),
      if (clearLabel != null && current != null)
        TextButton(
          onPressed: () => Navigator.pop(context, (value: null)),
          style: TextButton.styleFrom(foregroundColor: LL.inkSoft),
          child: Text(clearLabel),
        ),
    ],
  ),
);

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.label,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    scale: 0.98,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: selected ? LL.brandSoft : LL.surfaceMuted,
        borderRadius: BorderRadius.circular(LL.rMd),
        border: Border.all(
          color: selected ? LL.brand : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: LL.ink,
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(detail!, style: LL.caption),
                ],
              ],
            ),
          ),
          if (selected)
            const Icon(Icons.check_rounded, color: LL.brand, size: 20),
        ],
      ),
    ),
  );
}

/// 数字输入弹层。validate 返回错误文字或 null。
/// 返回 (value: null) 表示用户点了“清除”。
Future<({num? value})?> pickNumber(
  BuildContext context, {
  required String title,
  required String unit,
  required num? current,
  required String? Function(num value) validate,
  bool decimal = false,
  String? hint,
  String? note,
  List<num> presets = const [],
  bool allowClear = true,
}) => showLLSheet<({num? value})>(
  context,
  builder: (_) => _NumberSheet(
    title: title,
    unit: unit,
    current: current,
    validate: validate,
    decimal: decimal,
    hint: hint,
    note: note,
    presets: presets,
    allowClear: allowClear,
  ),
);

class _NumberSheet extends StatefulWidget {
  const _NumberSheet({
    required this.title,
    required this.unit,
    required this.current,
    required this.validate,
    required this.decimal,
    required this.hint,
    required this.note,
    required this.presets,
    required this.allowClear,
  });

  final String title;
  final String unit;
  final num? current;
  final String? Function(num value) validate;
  final bool decimal;
  final String? hint;
  final String? note;
  final List<num> presets;
  final bool allowClear;

  @override
  State<_NumberSheet> createState() => _NumberSheetState();
}

class _NumberSheetState extends State<_NumberSheet> {
  late final _controller = TextEditingController(
    text: widget.current == null ? '' : _fmt(widget.current!),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _fmt(num v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  void _submit() {
    final raw = _controller.text.trim().replaceAll(',', '.');
    final v = widget.decimal ? double.tryParse(raw) : int.tryParse(raw);
    if (v == null || !v.isFinite) {
      setState(() => _error = '请输入数字');
      return;
    }
    final err = widget.validate(v);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context, (value: v));
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.title, style: LL.title),
      if (widget.note != null) ...[
        const SizedBox(height: 4),
        Text(widget.note!, style: LL.caption),
      ],
      const SizedBox(height: 16),
      if (widget.presets.isNotEmpty) ...[
        Row(
          children: [
            for (var i = 0; i < widget.presets.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Pressable(
                  onTap: () => setState(() {
                    _controller.text = _fmt(widget.presets[i]);
                    _error = null;
                  }),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: LL.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _fmt(widget.presets[i]),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: LL.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        controller: _controller,
        autofocus: widget.presets.isEmpty,
        keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        style: LL.number(24),
        decoration: InputDecoration(
          hintText: widget.hint,
          suffixText: widget.unit,
          errorText: _error,
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          if (widget.allowClear && widget.current != null) ...[
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, (value: null)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(64, 52),
                  foregroundColor: LL.inkSoft,
                  side: const BorderSide(color: LL.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text('清除'),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: 2,
            child: FilledButton(onPressed: _submit, child: const Text('保存')),
          ),
        ],
      ),
    ],
  );
}

/// 多行文字输入弹层（饮食偏好等）。
Future<String?> pickText(
  BuildContext context, {
  required String title,
  required String? current,
  String? hint,
  String? note,
}) => showLLSheet<String>(
  context,
  builder: (_) =>
      _TextSheet(title: title, current: current, hint: hint, note: note),
);

class _TextSheet extends StatefulWidget {
  const _TextSheet({
    required this.title,
    required this.current,
    required this.hint,
    required this.note,
  });

  final String title;
  final String? current;
  final String? hint;
  final String? note;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  late final _controller = TextEditingController(text: widget.current ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.title, style: LL.title),
      if (widget.note != null) ...[
        const SizedBox(height: 4),
        Text(widget.note!, style: LL.caption),
      ],
      const SizedBox(height: 16),
      TextField(
        controller: _controller,
        autofocus: true,
        minLines: 3,
        maxLines: 5,
        maxLength: 200,
        style: LL.body,
        decoration: InputDecoration(hintText: widget.hint),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('保存'),
      ),
    ],
  );
}
