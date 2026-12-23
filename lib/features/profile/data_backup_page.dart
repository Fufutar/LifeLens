import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../assistant/assistant_config_store.dart';
import 'demo_data_seeder.dart';

/// 查看软件配置文件夹和本地数据库位置，支持导入演示体验数据。
class DataBackupPage extends StatefulWidget {
  const DataBackupPage({super.key, this.onDataChanged});

  final VoidCallback? onDataChanged;

  @override
  State<DataBackupPage> createState() => _DataBackupPageState();
}

class _DataBackupPageState extends State<DataBackupPage> {
  final _store = const AssistantConfigStore();

  String? _activeConfigPath;
  String? _databaseDir;
  bool _seeding = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final active = await _store.activeConfigFilePath();
    final dbDir = await _store.databaseDirectory();
    if (!mounted) return;
    setState(() {
      _activeConfigPath = active;
      _databaseDir = dbDir;
    });
  }

  Future<void> _seedDemo() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导入近 21 天演示数据？'),
        content: const Text(
          '将导入一套完整的近 21 天饮食、饮水、运动、睡眠、体重（172 cm / 62.5 kg）、'
          '「两周碳水渐降」方案与立体记忆用于体验长期效果。\n\n'
          '不会清除你的 API Key、Lens 形象或用量账单。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('立即导入'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _seeding = true);
    try {
      await DemoDataSeeder.seedRealisticHistory(clearExistingRecords: true);
      widget.onDataChanged?.call();
      if (mounted) showLLToast(context, '已导入近 21 天体验数据与分层记忆');
    } catch (_) {
      if (mounted) showLLToast(context, '导入失败，请重试');
    } finally {
      if (mounted) setState(() => _seeding = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('数据与备份')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
      children: [
        const SectionHeader('演示数据'),
        LLCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '一键填充近 21 天真实感生活记录',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: LL.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '包含 172 cm / 62.5 kg 档案、碳水渐降方案、近 21 天三餐/饮水/运动/睡眠走势与长期/情景记忆，方便查看长期趋势与 Lens 记忆表现。',
                style: LL.caption,
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _seeding ? null : _seedDemo,
                icon: _seeding
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_graph_rounded, size: 18),
                label: Text(_seeding ? '正在导入…' : '重新导入 21 天演示数据'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeader('存储位置'),
        LLCard(
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(LL.rLg),
            child: Column(
              children: [
                _PathRow(
                  label: '配置文件夹',
                  value: AssistantConfigStore.publicDirPath,
                ),
                const Divider(height: 1, color: LL.line, indent: 16),
                _PathRow(
                  label: '当前生效的配置文件',
                  value: _activeConfigPath ?? '读取中…',
                ),
                const Divider(height: 1, color: LL.line, indent: 16),
                _PathRow(
                  label: '本地数据库目录',
                  value: _databaseDir ?? '读取中…',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeader('说明'),
        const LLCard(
          child: Text(
            '记录保存在本地数据库中。使用助手时，对话及相关工具查询结果会发送给你配置的模型服务。'
            '模型配置文件包含 API Key，可在“助手”页修改。',
            style: LL.caption,
          ),
        ),
      ],
    ),
  );
}

class _PathRow extends StatelessWidget {
  const _PathRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: LL.overline),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(fontSize: 13, color: LL.inkSoft),
        ),
      ],
    ),
  );
}
