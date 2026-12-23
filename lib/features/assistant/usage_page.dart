import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'assistant_client.dart';
import 'assistant_config.dart';
import 'assistant_config_store.dart';
import 'usage_repository.dart';

/// Token 用量查询与余额/预算预警页。
class UsagePage extends StatefulWidget {
  const UsagePage({super.key, this.onChanged});

  final VoidCallback? onChanged;

  @override
  State<UsagePage> createState() => _UsagePageState();
}

class _UsagePageState extends State<UsagePage> {
  final _repo = const UsageRepository();
  final _configStore = const AssistantConfigStore();

  AssistantConfig _config = AssistantConfig.empty;
  UsageBudget _budget = const UsageBudget();
  UsageSummary _summary = const UsageSummary(
    todayTokens: 0,
    todayCostCny: 0,
    weekTokens: 0,
    weekCostCny: 0,
    totalTokens: 0,
    totalCostCny: 0,
    requestCount: 0,
  );
  List<UsageLogEntry> _logs = const [];
  bool _loading = true;
  bool _fetchingBalance = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final config = await _configStore.load() ?? AssistantConfig.empty;
      final budget = await _repo.loadBudget();
      final summary = await _repo.summary();
      final logs = await _repo.recentLogs(limit: 30);
      if (!mounted) return;
      setState(() {
        _config = config;
        _budget = budget;
        _summary = summary;
        _logs = logs;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        showLLToast(context, '读取用量失败');
      }
    }
  }

  Future<void> _refreshDeepSeekBalance() async {
    if (_fetchingBalance) return;
    if (!_config.isReady) {
      showLLToast(context, '请先在设置里配置模型和 API Key');
      return;
    }
    setState(() => _fetchingBalance = true);
    try {
      final balance = await AssistantClient().fetchDeepSeekBalance(_config);
      final updated = _budget.copyWith(
        remoteBalanceCny: balance,
        remoteBalanceAt: DateTime.now(),
      );
      await _repo.saveBudget(updated);
      widget.onChanged?.call();
      await _load();
      if (mounted) {
        showLLToast(context, '已刷新余额：¥${balance.toStringAsFixed(2)}');
      }
    } on AssistantApiException catch (e) {
      if (mounted) showLLToast(context, e.message);
    } catch (_) {
      if (mounted) showLLToast(context, '查询余额失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _fetchingBalance = false);
    }
  }

  Future<void> _editBudget() async {
    final defaults = UsageRepository.defaultPricesPerMillion(
      _config.providerId,
    );
    final next = await showLLSheet<UsageBudget>(
      context,
      builder: (_) => _BudgetEditSheet(
        initial: _budget,
        defaultInputPrice: defaults.input,
        defaultOutputPrice: defaults.output,
      ),
    );
    if (next == null) return;
    await _repo.saveBudget(next);
    widget.onChanged?.call();
    await _load();
    if (mounted) showLLToast(context, '预算与预警设置已保存');
  }

  Future<void> _clearLogs() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空用量记录？'),
        content: const Text('只清空本地 Token 统计流水，不会影响你的健康记录和聊天历史。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _repo.clearLogs();
    widget.onChanged?.call();
    await _load();
    if (mounted) showLLToast(context, '已清空用量记录');
  }

  String _fmtTokens(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(2)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }

  String _fmtCny(double v) {
    if (v.abs() > 0 && v.abs() < 0.01) return '¥${v.toStringAsFixed(4)}';
    return '¥${v.toStringAsFixed(2)}';
  }

  String _fmtTime(DateTime t) {
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final balance = UsageRepository.evaluateBalance(
      budget: _budget,
      totalCostCny: _summary.totalCostCny,
    );
    final isDeepSeek = _config.providerId == 'deepseek';

    return Scaffold(
      appBar: AppBar(
        title: const Text('用量与预警'),
        actions: [
          if (_logs.isNotEmpty)
            TextButton(
              onPressed: _clearLogs,
              style: TextButton.styleFrom(foregroundColor: LL.inkSoft),
              child: const Text('清空'),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: LL.brand,
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(LL.gutter, 10, LL.gutter, 28),
              children: [
                _BalanceCard(
                  balance: balance,
                  budget: _budget,
                  isDeepSeek: isDeepSeek,
                  fetching: _fetchingBalance,
                  onEditBudget: _editBudget,
                  onRefreshRemote: _refreshDeepSeekBalance,
                ),
                const SizedBox(height: 18),
                const SectionHeader('Token 消耗统计'),
                Row(
                  children: [
                    Expanded(
                      child: _StatBox(
                        label: '今日',
                        tokens: _fmtTokens(_summary.todayTokens),
                        cost: _fmtCny(_summary.todayCostCny),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatBox(
                        label: '近 7 天',
                        tokens: _fmtTokens(_summary.weekTokens),
                        cost: _fmtCny(_summary.weekCostCny),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatBox(
                        label: '累计',
                        tokens: _fmtTokens(_summary.totalTokens),
                        cost: _fmtCny(_summary.totalCostCny),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '共记录 ${_summary.requestCount} 次对话请求；费用按本地单价估算，以服务商实际账单为准。',
                  style: const TextStyle(fontSize: 12, color: LL.inkFaint),
                ),
                const SizedBox(height: 22),
                const SectionHeader('最近消耗明细'),
                if (_logs.isEmpty)
                  const EmptyHint(
                    icon: Icons.bar_chart_rounded,
                    text: '还没有调用记录，和助手聊一次后会自动统计 Token 用量',
                  )
                else
                  LLCard(
                    padding: EdgeInsets.zero,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(LL.rLg),
                      child: Column(
                        children: [
                          for (var i = 0; i < _logs.length; i++) ...[
                            if (i > 0)
                              const Divider(
                                height: 1,
                                color: LL.line,
                                indent: 16,
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _logs[i].modelId,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: LL.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${relativeDay(_logs[i].createdAt)} ${_fmtTime(_logs[i].createdAt)} · '
                                          '入 ${_fmtTokens(_logs[i].promptTokens)} / 出 ${_fmtTokens(_logs[i].completionTokens)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: LL.inkFaint,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${_fmtTokens(_logs[i].totalTokens)} tok',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: LL.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '约 ${_fmtCny(_logs[i].estimatedCostCny)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: LL.inkSoft,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.budget,
    required this.isDeepSeek,
    required this.fetching,
    required this.onEditBudget,
    required this.onRefreshRemote,
  });

  final BalanceStatus? balance;
  final UsageBudget budget;
  final bool isDeepSeek;
  final bool fetching;
  final VoidCallback onEditBudget;
  final VoidCallback onRefreshRemote;

  @override
  Widget build(BuildContext context) {
    final isLow = balance?.isLow ?? false;
    final badgeColor = isLow ? LL.food : LL.brand;
    final badgeSoft = isLow ? LL.foodSoft : LL.brandSoft;

    return LLCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                icon: isLow
                    ? Icons.warning_amber_rounded
                    : Icons.account_balance_wallet_outlined,
                color: badgeColor,
                background: badgeSoft,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      balance == null
                          ? '尚未设置额度预算'
                          : balance!.isFromRemote
                          ? '账户剩余余额（官方查询）'
                          : '预估剩余额度',
                      style: LL.caption,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      balance == null
                          ? '未设置'
                          : '¥${balance!.remainingCny.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: isLow ? LL.food : LL.ink,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isLow)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: LL.foodSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '剩余额度已低于预警线 ¥${balance!.warnBelowCny.toStringAsFixed(2)}，请注意及时充值。',
                style: const TextStyle(
                  fontSize: 12,
                  color: LL.food,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            Text(
              '当前预警线：低于 ¥${budget.warnBelowCny.toStringAsFixed(2)} 时在助手页顶部提醒。',
              style: LL.caption,
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: onEditBudget,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('设置预算与预警'),
                ),
              ),
              if (isDeepSeek) ...[
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: fetching ? null : onRefreshRemote,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    foregroundColor: LL.brand,
                    side: const BorderSide(color: LL.brandSoft),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: fetching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: LL.brand,
                          ),
                        )
                      : const Text('查官方余额'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.label,
    required this.tokens,
    required this.cost,
  });

  final String label;
  final String tokens;
  final String cost;

  @override
  Widget build(BuildContext context) => LLCard(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: LL.caption),
        const SizedBox(height: 6),
        Text(
          tokens,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: LL.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '约 $cost',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: LL.inkFaint),
        ),
      ],
    ),
  );
}

class _BudgetEditSheet extends StatefulWidget {
  const _BudgetEditSheet({
    required this.initial,
    required this.defaultInputPrice,
    required this.defaultOutputPrice,
  });

  final UsageBudget initial;
  final double defaultInputPrice;
  final double defaultOutputPrice;

  @override
  State<_BudgetEditSheet> createState() => _BudgetEditSheetState();
}

class _BudgetEditSheetState extends State<_BudgetEditSheet> {
  late final _budget = TextEditingController(
    text: widget.initial.budgetCny?.toString() ?? '',
  );
  late final _warn = TextEditingController(
    text: widget.initial.warnBelowCny.toString(),
  );
  late final _inPrice = TextEditingController(
    text: widget.initial.inputPricePerMillion?.toString() ?? '',
  );
  late final _outPrice = TextEditingController(
    text: widget.initial.outputPricePerMillion?.toString() ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _budget.dispose();
    _warn.dispose();
    _inPrice.dispose();
    _outPrice.dispose();
    super.dispose();
  }

  double? _parseOpt(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  void _save() {
    final bText = _budget.text.trim();
    final budgetVal = _parseOpt(bText);
    if (bText.isNotEmpty && (budgetVal == null || budgetVal < 0)) {
      setState(() => _error = '总预算/额度需为非负数字');
      return;
    }
    final warnVal = double.tryParse(_warn.text.trim());
    if (warnVal == null || warnVal < 0) {
      setState(() => _error = '预警阈值需为非负数字');
      return;
    }
    final inVal = _parseOpt(_inPrice.text);
    final outVal = _parseOpt(_outPrice.text);
    if ((_inPrice.text.trim().isNotEmpty && (inVal == null || inVal < 0)) ||
        (_outPrice.text.trim().isNotEmpty && (outVal == null || outVal < 0))) {
      setState(() => _error = '单价需为非负数字');
      return;
    }
    Navigator.pop(
      context,
      widget.initial.copyWith(
        budgetCny: budgetVal,
        warnBelowCny: warnVal,
        inputPricePerMillion: inVal,
        outputPricePerMillion: outVal,
        // 若用户手动重设本地预算且未刷新远程余额，保持原远程余额可独立清空
        remoteBalanceCny: budgetVal != widget.initial.budgetCny
            ? null
            : widget.initial.remoteBalanceCny,
        remoteBalanceAt: budgetVal != widget.initial.budgetCny
            ? null
            : widget.initial.remoteBalanceAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('预算与预警设置', style: LL.title),
        const SizedBox(height: 4),
        const Text(
          '填一次你的充值额度或预算，剩余金额低于预警线时会在助手页提醒。',
          style: LL.caption,
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _budget,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: '总预算 / 充值额度（元，留空表示不设）',
            hintText: '例如：20',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _warn,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: '余额低于多少元时预警',
            hintText: '默认 5',
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _inPrice,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: '输入单价（元/M）',
                  hintText: '默认 ${widget.defaultInputPrice}',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _outPrice,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: '输出单价（元/M）',
                  hintText: '默认 ${widget.defaultOutputPrice}',
                ),
              ),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(fontSize: 12, color: LL.danger)),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    ),
  );
}
