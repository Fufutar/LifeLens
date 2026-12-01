import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../profile/goal_repository.dart';
import 'water_repository.dart';

class WaterPage extends StatefulWidget {
  const WaterPage({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<WaterPage> createState() => _WaterPageState();
}

class _WaterPageState extends State<WaterPage> {
  final _repository = const WaterRepository();
  List<WaterRecord> _records = const [];
  Goals _goals = Goals.empty;
  bool _loading = true;
  bool _saving = false;

  static const _presets = [
    (150, '小杯', Icons.coffee_outlined),
    (250, '一杯', Icons.local_drink_outlined),
    (500, '一瓶', Icons.water_drop_outlined),
  ];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final records = await _repository.forDay(DateTime.now());
    final goals = await const GoalRepository().load();
    if (mounted) {
      setState(() {
        _records = records;
        _goals = goals;
        _loading = false;
      });
    }
  }

  Future<void> _changed() async {
    await _reload();
    widget.onChanged();
  }

  Future<void> _add(int amount) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final id = await _repository.add(amount);
      HapticFeedback.lightImpact();
      await _changed();
      if (mounted) {
        showLLToast(
          context,
          '已记录 $amount 毫升',
          onUndo: () async {
            await _repository.delete(id);
            await _changed();
          },
        );
      }
    } catch (_) {
      if (mounted) showLLToast(context, '保存失败，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addCustom() async {
    final amount = await showLLSheet<int>(
      context,
      builder: (_) => const _AmountSheet(title: '自定义饮水量'),
    );
    if (amount != null) await _add(amount);
  }

  Future<void> _edit(WaterRecord record) async {
    final amount = await showLLSheet<int>(
      context,
      builder: (_) => _AmountSheet(title: '修改饮水量', initial: record.amountMl),
    );
    if (amount == null || amount == record.amountMl) return;
    await _repository.updateAmount(record.id, amount);
    await _changed();
    if (mounted) showLLToast(context, '已改为 $amount 毫升');
  }

  /// 滑动删除后立刻提供撤销，比先弹确认框更顺手。撤销时按原时间重新写入。
  Future<void> _delete(WaterRecord record) async {
    setState(
      () => _records = _records.where((r) => r.id != record.id).toList(),
    );
    await _repository.delete(record.id);
    await _changed();
    if (!mounted) return;
    showLLToast(
      context,
      '已删除 ${record.amountMl} 毫升',
      onUndo: () async {
        await _repository.add(record.amountMl, recordedAt: record.recordedAt);
        await _changed();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _records.fold<int>(0, (sum, record) => sum + record.amountMl);
    final goal = _goals.waterOrDefault;
    final goalName = _goals.waterIsDefault ? '默认目标' : '目标';
    final left = goal - total;
    return Scaffold(
      appBar: AppBar(title: const Text('饮水')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 32),
        children: [
          LLCard(
            padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
            child: Column(
              children: [
                ProgressRing(
                  value: total / goal,
                  color: LL.water,
                  track: LL.waterSoft,
                  size: 176,
                  stroke: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('今天已喝', style: LL.caption),
                      const SizedBox(height: 2),
                      AnimatedNumber(
                        value: total,
                        style: LL.number(36, color: LL.water),
                      ),
                      const Text('毫升', style: LL.caption),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  left > 0
                      ? '距离$goalName $goal ml 还差 $left ml'
                      : '已达到$goalName $goal ml',
                  style: LL.caption,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader('快速添加'),
          Row(
            children: [
              for (final (amount, label, icon) in _presets) ...[
                Expanded(
                  child: _PresetButton(
                    amount: amount,
                    label: label,
                    icon: icon,
                    enabled: !_saving,
                    onTap: () => _add(amount),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: _PresetButton(
                  label: '自定义',
                  icon: Icons.edit_outlined,
                  enabled: !_saving,
                  onTap: _addCustom,
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          SectionHeader(
            _records.isEmpty ? '今日记录' : '今日记录 · ${_records.length} 次',
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_records.isEmpty)
            const LLCard(
              child: EmptyHint(
                icon: Icons.water_drop_outlined,
                text: '还没有饮水记录\n点上面的按钮记下第一杯',
                color: LL.water,
              ),
            )
          else
            LLCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (final record in _records)
                    _WaterRow(
                      key: ValueKey(record.id),
                      record: record,
                      onTap: () => _edit(record),
                      onDelete: () => _delete(record),
                    ),
                ],
              ),
            ),
          if (_records.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('点按修改，向左滑动删除', style: LL.caption),
            ),
        ],
      ),
    );
  }
}

class _PresetButton extends StatelessWidget {
  const _PresetButton({
    this.amount,
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final int? amount;
  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: enabled ? onTap : null,
    semanticLabel: amount == null ? label : '添加 $amount 毫升',
    child: AnimatedOpacity(
      opacity: enabled ? 1 : 0.5,
      duration: const Duration(milliseconds: 150),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: amount == null ? LL.surface : LL.waterSoft,
          borderRadius: BorderRadius.circular(LL.rMd),
          boxShadow: amount == null ? LL.shadow : null,
        ),
        child: Column(
          children: [
            Icon(icon, color: LL.water, size: 22),
            const SizedBox(height: 6),
            Text(
              amount == null ? label : '$amount',
              style: const TextStyle(
                color: LL.ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              amount == null ? '输入毫升' : label,
              style: const TextStyle(color: LL.inkSoft, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );
}

class _WaterRow extends StatelessWidget {
  const _WaterRow({
    super.key,
    required this.record,
    required this.onTap,
    required this.onDelete,
  });

  final WaterRecord record;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Dismissible(
    key: ValueKey('water-${record.id}'),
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const IconBadge(
              icon: Icons.water_drop_rounded,
              color: LL.water,
              background: LL.waterSoft,
              size: 38,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                '${record.amountMl} 毫升',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(hhmm(record.recordedAt), style: LL.caption),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '删除饮水记录',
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

/// 数字输入弹层，饮水和体重共用同一套交互。
class _AmountSheet extends StatefulWidget {
  const _AmountSheet({required this.title, this.initial});

  final String title;
  final int? initial;

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  late final _controller = TextEditingController(
    text: widget.initial?.toString() ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null || value < 1 || value > 5000) {
      setState(() => _error = '请输入 1–5000 毫升');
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
      TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        style: LL.number(24),
        decoration: InputDecoration(
          hintText: '例如 300',
          suffixText: 'ml',
          errorText: _error,
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _submit, child: const Text('保存')),
    ],
  );
}
