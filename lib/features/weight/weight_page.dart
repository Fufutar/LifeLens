import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'weight_repository.dart';

class WeightPage extends StatefulWidget {
  const WeightPage({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<WeightPage> createState() => _WeightPageState();
}

class _WeightPageState extends State<WeightPage> {
  final _repository = const WeightRepository();
  List<WeightRecord> _records = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final records = await _repository.recent();
    if (mounted) {
      setState(() {
        _records = records;
        _loading = false;
      });
    }
  }

  Future<void> _changed() async {
    await _reload();
    widget.onChanged();
  }

  Future<void> _add() async {
    final kilograms = await showLLSheet<double>(
      context,
      builder: (_) => _WeightSheet(
        title: '记录体重',
        initial: _records.isEmpty ? null : _records.first.kilograms,
      ),
    );
    if (kilograms == null) return;
    try {
      final id = await _repository.add(kilograms);
      HapticFeedback.lightImpact();
      await _changed();
      if (mounted) {
        showLLToast(
          context,
          '体重已保存',
          onUndo: () async {
            await _repository.delete(id);
            await _changed();
          },
        );
      }
    } catch (_) {
      if (mounted) showLLToast(context, '保存失败，请重试');
    }
  }

  Future<void> _edit(WeightRecord record) async {
    final kilograms = await showLLSheet<double>(
      context,
      builder: (_) => _WeightSheet(title: '修改体重', initial: record.kilograms),
    );
    if (kilograms == null) return;
    await _repository.update(record.id, kilograms);
    await _changed();
  }

  Future<void> _delete(WeightRecord record) async {
    setState(
      () => _records = _records.where((r) => r.id != record.id).toList(),
    );
    await _repository.delete(record.id);
    await _changed();
    if (!mounted) return;
    showLLToast(
      context,
      '已删除 ${record.label} 千克',
      onUndo: () async {
        await _repository.add(record.kilograms, recordedAt: record.recordedAt);
        await _changed();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final latest = _records.isEmpty ? null : _records.first;
    final previous = _records.length > 1 ? _records[1] : null;
    final changeGrams = latest == null || previous == null
        ? null
        : latest.grams - previous.grams;
    return Scaffold(
      appBar: AppBar(title: const Text('体重')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: LL.brand,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.add_rounded),
        label: const Text('记录体重'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 100),
        children: [
          LLCard(
            color: LL.weightSoft,
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '最近一次',
                  style: TextStyle(color: LL.weight, fontSize: 13),
                ),
                const SizedBox(height: 6),
                latest == null
                    ? const Text('还没有记录', style: LL.title)
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          AnimatedNumber(
                            value: latest.kilograms,
                            format: (v) => v.toStringAsFixed(
                              latest.grams % 100 == 0 ? 1 : 2,
                            ),
                            style: LL.number(40),
                          ),
                          const SizedBox(width: 4),
                          const Text('kg', style: LL.caption),
                        ],
                      ),
                if (changeGrams != null) ...[
                  const SizedBox(height: 10),
                  _ChangePill(grams: changeGrams),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader('历史记录'),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_records.isEmpty)
            const LLCard(
              child: EmptyHint(
                icon: Icons.monitor_weight_outlined,
                text: '记下第一次体重后，这里会显示变化',
                color: LL.weight,
              ),
            )
          else ...[
            LLCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < _records.length; i++)
                    _WeightRow(
                      key: ValueKey(_records[i].id),
                      record: _records[i],
                      previous: i + 1 < _records.length
                          ? _records[i + 1]
                          : null,
                      onTap: () => _edit(_records[i]),
                      onDelete: () => _delete(_records[i]),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('点按修改，向左滑动删除', style: LL.caption),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChangePill extends StatelessWidget {
  const _ChangePill({required this.grams});

  final int grams;

  @override
  Widget build(BuildContext context) {
    final sign = grams > 0
        ? '+'
        : grams < 0
        ? '−'
        : '';
    final icon = grams > 0
        ? Icons.arrow_upward_rounded
        : grams < 0
        ? Icons.arrow_downward_rounded
        : Icons.remove_rounded;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x99FFFFFF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: LL.weight),
          const SizedBox(width: 4),
          Text(
            '较上次 $sign${WeightRepository.formatGrams(grams.abs())} kg',
            style: const TextStyle(
              color: LL.weight,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeightRow extends StatelessWidget {
  const _WeightRow({
    super.key,
    required this.record,
    required this.previous,
    required this.onTap,
    required this.onDelete,
  });

  final WeightRecord record;
  final WeightRecord? previous;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final diff = previous == null ? null : record.grams - previous!.grams;
    final t = record.recordedAt;
    return Dismissible(
      key: ValueKey('weight-${record.id}'),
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
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t.month}/${t.day}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      hhmm(t),
                      style: const TextStyle(fontSize: 11, color: LL.inkFaint),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text('${record.label} kg', style: LL.number(17))),
              if (diff != null && diff != 0)
                Text(
                  '${diff > 0 ? '+' : '−'}${WeightRepository.formatGrams(diff.abs())}',
                  style: TextStyle(
                    fontSize: 12,
                    color: diff > 0 ? LL.move : LL.water,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              IconButton(
                tooltip: '删除体重记录',
                onPressed: onDelete,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: LL.inkFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 体重输入：±0.1 步进按钮 + 直接输入，常见情况只需点几下。
class _WeightSheet extends StatefulWidget {
  const _WeightSheet({required this.title, this.initial});

  final String title;
  final double? initial;

  @override
  State<_WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends State<_WeightSheet> {
  late final _controller = TextEditingController(
    text: widget.initial == null
        ? ''
        : WeightRepository.formatGrams((widget.initial! * 1000).round()),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double? get _value =>
      double.tryParse(_controller.text.trim().replaceAll(',', '.'));

  void _step(double delta) {
    final current = _value ?? widget.initial ?? 60;
    final next = ((current + delta) * 10).round() / 10;
    HapticFeedback.selectionClick();
    setState(() {
      _controller.text = next.toStringAsFixed(1);
      _error = null;
    });
  }

  void _submit() {
    final value = _value;
    if (value == null || !value.isFinite || value < 20 || value > 500) {
      setState(() => _error = '请输入 20–500 千克');
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.title, style: LL.title),
      const SizedBox(height: 16),
      Row(
        children: [
          _StepButton(
            icon: Icons.remove_rounded,
            label: '减 0.1 千克',
            onTap: () => _step(-0.1),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _controller,
              autofocus: widget.initial == null,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              style: LL.number(28),
              decoration: InputDecoration(
                hintText: '0.0',
                suffixText: 'kg',
                errorText: _error,
              ),
            ),
          ),
          const SizedBox(width: 12),
          _StepButton(
            icon: Icons.add_rounded,
            label: '加 0.1 千克',
            onTap: () => _step(0.1),
          ),
        ],
      ),
      const SizedBox(height: 18),
      FilledButton(onPressed: _submit, child: const Text('保存')),
    ],
  );
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: label,
    onPressed: onTap,
    icon: Icon(icon),
    style: IconButton.styleFrom(
      minimumSize: const Size(52, 52),
      backgroundColor: LL.weightSoft,
      foregroundColor: LL.weight,
    ),
  );
}
