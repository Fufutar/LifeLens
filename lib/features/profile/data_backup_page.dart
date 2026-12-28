import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../assistant/assistant_config_store.dart';

/// 面向普通用户的本地数据与隐私边界说明页。
class DataBackupPage extends StatefulWidget {
  const DataBackupPage({super.key});

  @override
  State<DataBackupPage> createState() => _DataBackupPageState();
}

class _DataBackupPageState extends State<DataBackupPage> {
  final _store = const AssistantConfigStore();

  bool _hasConfig = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cfg = await _store.load();
    if (!mounted) return;
    setState(() {
      _hasConfig = cfg?.isReady ?? false;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('数据与隐私')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
      children: [
        const SectionHeader('本地优先'),
        const LLCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InfoPoint(
                icon: Icons.smartphone_rounded,
                color: LL.brand,
                background: LL.brandSoft,
                title: '健康账本全部留在你的手机里',
                body: '饮食、饮水、体重、运动、睡眠、饮食计划、聊天记录与个人记忆均保存在应用私有本地数据库中，无需注册账号，断网也能完整使用。',
              ),
              Divider(height: 24, color: LL.line),
              _InfoPoint(
                icon: Icons.vpn_key_outlined,
                color: LL.water,
                background: LL.waterSoft,
                title: 'API Key 仅存应用私有空间',
                body: '模型密钥不会写入手机公共存储目录，也不经过任何第三方中转服务器；你可以在「设置 → AI 模型」里随时更换或清空。',
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeader('联网使用 AI 助手时'),
        const LLCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InfoPoint(
                icon: Icons.visibility_outlined,
                color: LL.food,
                background: LL.foodSoft,
                title: '只按需发送最小必要上下文',
                body: '仅在你主动发问时直连你自配的模型服务，发送当轮输入、近期滑窗对话、精选相关记忆与近 7 天行为节奏摘要，原始流水不会全量上传。',
              ),
              Divider(height: 24, color: LL.line),
              _InfoPoint(
                icon: Icons.verified_user_outlined,
                color: LL.brand,
                background: LL.brandSoft,
                title: '写操作先确认、回复可追溯',
                body: 'AI 修改或记录任何数据前都会弹出可勾选确认卡；每条回复下方均支持展开查看「本轮提供给助手」的记忆与统计依据。',
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeader('当前状态'),
        LLCard(
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(LL.rLg),
            child: Column(
              children: [
                const _StatusRow(
                  label: '本地数据存储',
                  value: '应用私有目录（SQLite 本地账本）',
                ),
                const Divider(height: 1, color: LL.line, indent: 16),
                _StatusRow(
                  label: 'AI 模型配置',
                  value: !_loaded
                      ? '检查中…'
                      : (_hasConfig
                            ? '已配置（私有目录独立保存）'
                            : '未配置（可在「设置 → AI 模型」中填写）'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _InfoPoint extends StatelessWidget {
  const _InfoPoint({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      IconBadge(icon: icon, color: color, background: background, size: 36),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: LL.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(body, style: LL.caption),
          ],
        ),
      ),
    ],
  );
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.value});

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
        Text(value, style: const TextStyle(fontSize: 13, color: LL.inkSoft)),
      ],
    ),
  );
}
