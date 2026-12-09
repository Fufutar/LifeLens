import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../assistant/assistant_config_store.dart';

/// 查看软件配置文件夹和本地数据库位置。
class DataBackupPage extends StatefulWidget {
  const DataBackupPage({super.key});

  @override
  State<DataBackupPage> createState() => _DataBackupPageState();
}

class _DataBackupPageState extends State<DataBackupPage> {
  final _store = const AssistantConfigStore();

  String? _activeConfigPath;
  String? _databaseDir;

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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('数据与备份')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
      children: [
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
