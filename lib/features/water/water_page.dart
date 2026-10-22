import 'package:flutter/material.dart';

import '../today/today_page.dart';
import 'water_repository.dart';

class WaterPage extends StatefulWidget {
  const WaterPage({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<WaterPage> createState() => _WaterPageState();
}

class _WaterPageState extends State<WaterPage> {
  final _repository = const WaterRepository();
  final _amountController = TextEditingController();
  List<WaterRecord> _records = const [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final records = await _repository.forDay(DateTime.now());
    if (mounted) {
      setState(() {
        _records = records;
        _loading = false;
      });
    }
  }

  Future<void> _add(int amount) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _repository.add(amount);
      _amountController.clear();
      await _reload();
      widget.onChanged();
      if (mounted) {
        FocusScope.of(context).unfocus();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已记录 $amount 毫升')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _addCustom() {
    final amount = int.tryParse(_amountController.text.trim());
    if (amount == null || amount < 1 || amount > 5000) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请输入 1–5000 毫升')));
      return;
    }
    _add(amount);
  }

  Future<void> _delete(WaterRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这条饮水记录？'),
        content: Text('${record.amountMl} 毫升将从今日累计中移除。'),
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
    if (confirmed != true) return;
    await _repository.delete(record.id);
    await _reload();
    widget.onChanged();
  }

  Future<void> _edit(WaterRecord record) async {
    final amount = await showDialog<int>(
      context: context,
      builder: (context) => _EditAmountDialog(initialAmount: record.amountMl),
    );
    if (amount == null) return;
    await _repository.updateAmount(record.id, amount);
    await _reload();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final total = _records.fold<int>(0, (sum, record) => sum + record.amountMl);
    return Scaffold(
      backgroundColor: homePaper,
      appBar: AppBar(title: const Text('饮水记录'), backgroundColor: homePaper),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFFDEECEA),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '今天已喝',
                  style: TextStyle(color: Color(0xFF50736E), fontSize: 14),
                ),
                const SizedBox(height: 8),
                Text(
                  '$total 毫升',
                  style: const TextStyle(
                    color: Color(0xFF1E5753),
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          const Text(
            '快速添加',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [200, 300, 500]
                .map(
                  (amount) => ActionChip(
                    label: Text('$amount 毫升'),
                    onPressed: _saving ? null : () => _add(amount),
                    backgroundColor: Colors.white,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addCustom(),
                  decoration: const InputDecoration(
                    labelText: '自定义毫升数',
                    border: OutlineInputBorder(),
                    suffixText: 'ml',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _saving ? null : _addCustom,
                child: const Text('保存'),
              ),
            ],
          ),
          const SizedBox(height: 32),
          const Text(
            '今日记录',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_records.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                '还没有饮水记录，添加第一杯吧。',
                style: TextStyle(color: Color(0xFF738079)),
              ),
            )
          else
            ..._records.map(
              (record) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDEECEA),
                  child: Icon(
                    Icons.water_drop_outlined,
                    color: Color(0xFF1E5753),
                  ),
                ),
                onTap: () => _edit(record),
                title: Text('${record.amountMl} 毫升'),
                subtitle: Text(
                  '${record.recordedAt.hour.toString().padLeft(2, '0')}:${record.recordedAt.minute.toString().padLeft(2, '0')} · 点击修改',
                ),
                trailing: IconButton(
                  tooltip: '删除饮水记录',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(record),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EditAmountDialog extends StatefulWidget {
  const _EditAmountDialog({required this.initialAmount});

  final int initialAmount;

  @override
  State<_EditAmountDialog> createState() => _EditAmountDialogState();
}

class _EditAmountDialogState extends State<_EditAmountDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.initialAmount}',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('修改饮水量'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: '毫升数', suffixText: 'ml'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(
        onPressed: () {
          final value = int.tryParse(_controller.text.trim());
          if (value != null && value >= 1 && value <= 5000) {
            Navigator.pop(context, value);
          } else {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('请输入 1–5000 毫升')));
          }
        },
        child: const Text('保存'),
      ),
    ],
  );
}
