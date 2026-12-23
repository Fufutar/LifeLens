import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'memory_repository.dart';

/// 分层长期记忆与近期情景管理页：查看、手动添加、编辑、左滑删除（3 秒可撤销）。
class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key});

  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  final _repo = const MemoryRepository();
  List<MemoryItem> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _repo.listActive(limit: 100);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        showLLToast(context, '读取记忆失败');
      }
    }
  }

  Future<void> _openEditor([MemoryItem? existing]) async {
    final saved = await showLLSheet<
      ({
        MemoryCategory category,
        MemoryTier tier,
        int importance,
        int? ttlDays,
        String content,
      })
    >(
      context,
      builder: (_) => _MemoryEditSheet(existing: existing),
    );
    if (saved == null) return;
    try {
      if (existing == null) {
        await _repo.add(
          category: saved.category,
          content: saved.content,
          source: 'manual',
          tier: saved.tier,
          importance: saved.importance,
          ttlDays: saved.ttlDays,
        );
      } else {
        await _repo.update(
          existing.id,
          category: saved.category,
          content: saved.content,
          tier: saved.tier,
          importance: saved.importance,
          ttlDays: saved.ttlDays,
        );
      }
      await _load();
      if (mounted) {
        showLLToast(context, existing == null ? '已记住' : '已更新');
      }
    } catch (_) {
      if (mounted) showLLToast(context, '保存失败，请重试');
    }
  }

  Future<void> _delete(MemoryItem item) async {
    await _repo.delete(item.id);
    await _load();
    if (!mounted) return;
    showLLToast(
      context,
      '已删除这条记忆',
      onUndo: () async {
        await _repo.restore(item.id);
        await _load();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final episodic = _items
        .where((i) => i.tier == MemoryTier.episodic)
        .toList();
    final longTerm = _items
        .where((i) => i.tier == MemoryTier.longTerm)
        .toList();
    final grouped = <MemoryCategory, List<MemoryItem>>{};
    for (final item in longTerm) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('分层记忆'),
        actions: [
          IconButton(
            onPressed: () => _openEditor(),
            tooltip: '添加记忆',
            icon: const Icon(Icons.add_rounded),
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
              padding: const EdgeInsets.fromLTRB(LL.gutter, 8, LL.gutter, 28),
              children: [
                const LLCard(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    '这里分两层保存你确认过的记忆：「长期特质」持久生效，「近期情景」随时间自然衰减。每次对话按相关性与预算择优带给助手，聊天记录本身不会全量上传。',
                    style: LL.caption,
                  ),
                ),
                const SizedBox(height: 18),
                if (_items.isEmpty)
                  const EmptyHint(
                    icon: Icons.bookmark_border_rounded,
                    text: '还没有记忆。在对话里说“我不喜欢鸡胸肉”或“这周备考熬夜”，也可以点右上角手动添加',
                  )
                else ...[
                  if (episodic.isNotEmpty) ...[
                    const SectionHeader('近期情景（自动衰减）'),
                    LLCard(
                      padding: EdgeInsets.zero,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(LL.rLg),
                        child: Column(
                          children: [
                            for (var i = 0; i < episodic.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  color: LL.line,
                                  indent: 16,
                                ),
                              _MemoryRow(
                                item: episodic[i],
                                onTap: () => _openEditor(episodic[i]),
                                onDelete: () => _delete(episodic[i]),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                  for (final category in MemoryCategory.values)
                    if (grouped[category] != null &&
                        grouped[category]!.isNotEmpty) ...[
                      SectionHeader(category.label),
                      LLCard(
                        padding: EdgeInsets.zero,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(LL.rLg),
                          child: Column(
                            children: [
                              for (var i = 0; i < grouped[category]!.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    color: LL.line,
                                    indent: 16,
                                  ),
                                _MemoryRow(
                                  item: grouped[category]![i],
                                  onTap: () => _openEditor(grouped[category]![i]),
                                  onDelete: () => _delete(grouped[category]![i]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                ],
              ],
            ),
    );
  }
}

class _MemoryRow extends StatelessWidget {
  const _MemoryRow({
    required this.item,
    required this.onTap,
    required this.onDelete,
  });

  final MemoryItem item;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final remDays = item.remainingDays(now);
    final metaParts = <String>[
      item.source == 'chat' ? '来自对话' : '手动添加',
      relativeDay(item.updatedAt),
      if (item.tier == MemoryTier.episodic && remDays != null)
        '${item.category.label} · 还剩 $remDays 天',
      if (item.importance >= 3) '高重要度',
    ];

    return Dismissible(
      key: ValueKey('mem_${item.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        color: LL.danger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline_rounded, color: LL.surface),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.content, style: LL.body),
                    const SizedBox(height: 4),
                    Text(
                      metaParts.join(' · '),
                      style: TextStyle(
                        fontSize: 12,
                        color: item.importance >= 3 ? LL.brand : LL.inkFaint,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: LL.inkFaint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemoryEditSheet extends StatefulWidget {
  const _MemoryEditSheet({this.existing});

  final MemoryItem? existing;

  @override
  State<_MemoryEditSheet> createState() => _MemoryEditSheetState();
}

class _MemoryEditSheetState extends State<_MemoryEditSheet> {
  late MemoryCategory _category =
      widget.existing?.category ?? MemoryCategory.preference;
  late MemoryTier _tier = widget.existing?.tier ?? MemoryTier.longTerm;
  late int _importance = widget.existing?.importance ?? 2;
  int _ttlDays = MemoryLimits.defaultEpisodicTtlDays;
  late final _controller = TextEditingController(
    text: widget.existing?.content ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty || text.runes.length > MemoryLimits.maxContentLength) {
      setState(() => _error = '内容需要 1–${MemoryLimits.maxContentLength} 字');
      return;
    }
    Navigator.pop(context, (
      category: _category,
      tier: _tier,
      importance: _importance,
      ttlDays: _tier == MemoryTier.episodic ? _ttlDays : null,
      content: text,
    ));
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.existing == null ? '添加记忆' : '编辑记忆', style: LL.title),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in MemoryTier.values)
              ChoiceChip(
                label: Text(t.label),
                selected: _tier == t,
                onSelected: (_) => setState(() => _tier = t),
                selectedColor: LL.brandSoft,
                backgroundColor: LL.surfaceMuted,
                labelStyle: TextStyle(
                  fontSize: 13,
                  color: _tier == t ? LL.brand : LL.inkSoft,
                  fontWeight: _tier == t ? FontWeight.w600 : FontWeight.w500,
                ),
                side: BorderSide(
                  color: _tier == t ? LL.brand : Colors.transparent,
                ),
              ),
            if (_tier == MemoryTier.episodic) ...[
              for (final days in const [7, 14])
                ChoiceChip(
                  label: Text('$days 天'),
                  selected: _ttlDays == days,
                  onSelected: (_) => setState(() => _ttlDays = days),
                  selectedColor: LL.foodSoft,
                  backgroundColor: LL.surfaceMuted,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    color: _ttlDays == days ? LL.food : LL.inkSoft,
                  ),
                  side: BorderSide(
                    color: _ttlDays == days ? LL.food : Colors.transparent,
                  ),
                ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final cat in MemoryCategory.values)
              ChoiceChip(
                label: Text(cat.label),
                selected: _category == cat,
                onSelected: (_) => setState(() => _category = cat),
                selectedColor: LL.brandSoft,
                backgroundColor: LL.surfaceMuted,
                labelStyle: TextStyle(
                  fontSize: 13,
                  color: _category == cat ? LL.brand : LL.inkSoft,
                  fontWeight: _category == cat
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
                side: BorderSide(
                  color: _category == cat ? LL.brand : Colors.transparent,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Text('重要度：', style: LL.caption),
            for (final level in const [(1, '普通'), (2, '常用'), (3, '核心')]) ...[
              const SizedBox(width: 6),
              ChoiceChip(
                label: Text(level.$2),
                selected: _importance == level.$1,
                onSelected: (_) => setState(() => _importance = level.$1),
                selectedColor: LL.brandSoft,
                backgroundColor: LL.surfaceMuted,
                labelStyle: TextStyle(
                  fontSize: 12,
                  color: _importance == level.$1 ? LL.brand : LL.inkSoft,
                ),
                side: BorderSide(
                  color: _importance == level.$1 ? LL.brand : Colors.transparent,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          maxLines: 3,
          minLines: 2,
          autofocus: true,
          style: LL.body,
          decoration: InputDecoration(
            hintText: _tier == MemoryTier.episodic
                ? '例如：这周准备期末考试，晚上睡得偏晚'
                : '例如：不喜欢鸡胸肉，对虾过敏',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(fontSize: 12, color: LL.danger)),
        ],
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.existing == null ? '保存记忆' : '保存修改'),
        ),
      ],
    ),
  );
}
