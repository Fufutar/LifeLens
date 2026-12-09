import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'assistant_agent.dart';
import 'assistant_client.dart';
import 'assistant_config.dart';
import 'assistant_config_store.dart';
import 'assistant_tools.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({
    super.key,
    required this.onSettings,
    this.configVersion = 0,
  });

  final VoidCallback onSettings;
  final int configVersion;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  static const _examples = [
    '早餐两个鸡蛋、一杯牛奶，下午跑了半小时',
    '刚才的牛奶改成 250 毫升',
    '最近七天蛋白质够吗',
  ];

  final _store = const AssistantConfigStore();
  final _input = TextEditingController();
  final _scroll = ScrollController();

  AssistantConfig _config = AssistantConfig.empty;
  final List<_ChatEntry> _entries = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void didUpdateWidget(covariant AssistantPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.configVersion != widget.configVersion) _loadConfig();
  }

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    AssistantConfig? config;
    try {
      config = await _store.load();
    } catch (_) {
      config = null;
    }
    if (!mounted) return;
    setState(() {
      _config = config ?? AssistantConfig.empty;
      _loading = false;
    });
  }

  Future<void> _saveConfig(AssistantConfig config) async {
    final path = await _store.save(config);
    if (!mounted) return;
    setState(() => _config = config);
    showLLToast(context, '模型配置已保存：$path');
  }

  Future<void> _openConfig() async {
    final saved = await openAssistantConfigSheet(context, initial: _config);
    if (saved == null) return;
    await _saveConfig(saved);
  }

  void _send() {
    if (_sending) return;
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (!_config.isReady) {
      _openConfig();
      return;
    }
    _input.clear();
    setState(() {
      _entries.add(_ChatEntry.user(text));
      _entries.add(_ChatEntry.assistant(''));
      _sending = true;
    });
    _scrollToBottom();
    _run(text);
  }

  Future<void> _run(String text) async {
    final messages = <ChatMessage>[
      for (final entry in _entries)
        if (entry.text.isNotEmpty)
          ChatMessage(entry.isUser ? 'user' : 'assistant', entry.text),
    ];
    try {
      final result = await const AssistantAgent().run(
        config: _config,
        messages: messages,
        confirm: _confirmAction,
      );
      if (!mounted) return;
      setState(() => _entries.last.text = result.text);
    } on AssistantApiException catch (error) {
      if (!mounted) return;
      setState(() => _entries.last.text = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _entries.last.text = '出错了，再试一次');
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  Future<bool> _confirmAction(AgentToolAction action) async {
    final confirmed = await showLLSheet<bool>(
      context,
      builder: (_) => _ActionConfirmSheet(action: action),
    );
    return confirmed ?? false;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageHeader(
        eyebrow: '用说话的方式记录',
        title: '助手',
        onSettings: widget.onSettings,
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: LL.gutter),
        child: _ConfigBanner(
          config: _config,
          loading: _loading,
          onTap: _openConfig,
        ),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: _entries.isEmpty
            ? _EmptyChat(
                examples: _examples,
                onExample: (text) => setState(() => _input.text = text),
              )
            : ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(LL.gutter, 8, LL.gutter, 16),
                itemCount: _entries.length,
                itemBuilder: (context, index) =>
                    _Bubble(entry: _entries[index]),
              ),
      ),
      _Composer(
        controller: _input,
        sending: _sending,
        onSend: _send,
      ),
    ],
  );
}

class _ChatEntry {
  _ChatEntry.user(this.text) : isUser = true;
  _ChatEntry.assistant(this.text) : isUser = false;

  String text;
  final bool isUser;
}

class _ConfigBanner extends StatelessWidget {
  const _ConfigBanner({
    required this.config,
    required this.loading,
    required this.onTap,
  });

  final AssistantConfig config;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const LLCard(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          children: [
            Text('正在读取模型配置…', style: LL.caption),
          ],
        ),
      );
    }

    if (!config.isReady) {
      return LLCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('先接入模型', style: LL.title),
            const SizedBox(height: 5),
            const Text(
              '填入你的模型地址和 API Key，就能在这里聊天。',
              style: LL.caption,
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onTap,
                child: const Text('配置模型'),
              ),
            ),
          ],
        ),
      );
    }

    final preset = providerById(config.providerId);
    final label = config.providerId == 'custom'
        ? '自定义模型'
        : preset.label;
    return LLCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          const IconBadge(
            icon: Icons.smart_toy_outlined,
            color: LL.brand,
            background: LL.brandSoft,
            size: 38,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$label · ${config.modelId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: LL.ink,
                  ),
                ),
                const SizedBox(height: 2),
                const Text('已配置，可以开始问', style: LL.caption),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: LL.inkFaint, size: 20),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.examples, required this.onExample});

  final List<String> examples;
  final ValueChanged<String> onExample;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(LL.gutter, 8, LL.gutter, 16),
    children: [
      const EmptyHint(
        icon: Icons.chat_bubble_outline_rounded,
        text: '直接打字，一句话说清想记什么、查什么',
      ),
      const SizedBox(height: 4),
      for (final example in examples)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _ExampleChip(
            text: example,
            onTap: () => onExample(example),
          ),
        ),
    ],
  );
}

class _ExampleChip extends StatelessWidget {
  const _ExampleChip({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: LL.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(text, style: const TextStyle(fontSize: 13, color: LL.inkSoft)),
    ),
  );
}

/// 从任意页面打开模型配置弹层，保存后返回新的配置。
Future<AssistantConfig?> openAssistantConfigSheet(
  BuildContext context, {
  required AssistantConfig initial,
  AssistantConfigStore store = const AssistantConfigStore(),
}) => showLLSheet<AssistantConfig>(
  context,
  builder: (_) => AssistantConfigSheet(initial: initial, store: store),
);

/// 工具写入前的确认卡。
class _ActionConfirmSheet extends StatelessWidget {
  const _ActionConfirmSheet({required this.action});

  final AgentToolAction action;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('确认修改', style: LL.title),
      const SizedBox(height: 5),
      const Text('确认后才会真正写入记录', style: LL.caption),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: LL.surfaceMuted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          action.description,
          style: const TextStyle(fontSize: 14, color: LL.ink),
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(64, 52),
                foregroundColor: LL.inkSoft,
                side: const BorderSide(color: LL.line),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text('取消'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认修改'),
            ),
          ),
        ],
      ),
    ],
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.entry});

  final _ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(entry.isUser ? 18 : 6),
      bottomRight: Radius.circular(entry.isUser ? 6 : 18),
    );
    return Align(
      alignment: entry.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        decoration: BoxDecoration(
          color: entry.isUser ? LL.brandSoft : LL.surface,
          borderRadius: radius,
          boxShadow: entry.isUser ? null : LL.shadow,
        ),
        child: entry.text.isEmpty
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: LL.brand,
                ),
              )
            : Text(entry.text, style: LL.body),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(LL.gutter, 8, LL.gutter, 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSend(),
            style: LL.body,
            decoration: const InputDecoration(
              hintText: '例如：今天早餐两个鸡蛋一杯牛奶',
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: sending ? null : onSend,
          tooltip: '发送',
          icon: sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: LL.surface,
                  ),
                )
              : const Icon(Icons.arrow_upward_rounded),
          style: IconButton.styleFrom(
            backgroundColor: LL.brand,
            foregroundColor: LL.surface,
            disabledBackgroundColor: LL.inkFaint,
            disabledForegroundColor: LL.surface,
            minimumSize: const Size(48, 48),
          ),
        ),
      ],
    ),
  );
}

class AssistantConfigSheet extends StatefulWidget {
  const AssistantConfigSheet({
    super.key,
    required this.initial,
    required this.store,
  });

  final AssistantConfig initial;
  final AssistantConfigStore store;

  @override
  State<AssistantConfigSheet> createState() => _AssistantConfigSheetState();
}

class _AssistantConfigSheetState extends State<AssistantConfigSheet> {
  late String _providerId = widget.initial.providerId;
  late final _base = TextEditingController(text: widget.initial.baseUrl);
  late final _model = TextEditingController(text: widget.initial.modelId);
  late final _key = TextEditingController(text: widget.initial.apiKey);

  bool _obscure = true;
  bool _testing = false;
  bool _canWritePublic = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadStorageState();
  }

  @override
  void dispose() {
    _base.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _loadStorageState() async {
    final ok = await widget.store.isExternalStorageManager();
    if (!mounted) return;
    setState(() => _canWritePublic = ok);
  }

  Future<void> _grantExternalStorage() async {
    await widget.store.openAllFilesAccessSettings();
    final ok = await widget.store.isExternalStorageManager();
    if (!mounted) return;
    setState(() {
      _canWritePublic = ok;
      _message = ok
          ? '已授权，保存时会写到 /storage/emulated/0/LifeLens/config.json'
          : '还没授权，保存时先存到应用私有目录';
    });
  }

  AssistantConfig get _current => AssistantConfig(
    providerId: _providerId,
    baseUrl: _base.text.trim(),
    modelId: _model.text.trim(),
    apiKey: _key.text.trim(),
  );

  void _selectProvider(String id) {
    final preset = providerById(id);
    setState(() {
      _providerId = id;
      _message = null;
      if (preset.baseUrl.isNotEmpty) _base.text = preset.baseUrl;
      if (preset.defaultModel.isNotEmpty) _model.text = preset.defaultModel;
    });
  }

  Future<void> _test() async {
    final config = _current;
    if (!config.isReady) {
      setState(() => _message = '先填 Key、地址和模型名');
      return;
    }
    setState(() {
      _testing = true;
      _message = null;
    });
    try {
      final reply = await AssistantClient().complete(
        config,
        const [ChatMessage('user', '你好，请只回复“可以”两个字')],
      );
      if (!mounted) return;
      setState(() => _message = '连接成功：$reply');
    } on AssistantApiException catch (error) {
      if (!mounted) return;
      setState(() => _message = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = '连接失败，再试一次');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _save() {
    final config = _current;
    if (config.baseUrl.isEmpty || config.modelId.isEmpty) {
      setState(() => _message = '地址和模型名不能为空');
      return;
    }
    Navigator.pop(context, config);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('模型配置', style: LL.title),
        const SizedBox(height: 4),
        const Text(
          '保存后，API Key 会写入本机配置文件。若已授权所有文件访问，配置可能保存到公共目录。',
          style: LL.caption,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in assistantProviders)
              ChoiceChip(
                label: Text(preset.label),
                selected: _providerId == preset.id,
                onSelected: (_) => _selectProvider(preset.id),
                selectedColor: LL.brandSoft,
                backgroundColor: LL.surfaceMuted,
                labelStyle: TextStyle(
                  fontSize: 13,
                  color: _providerId == preset.id ? LL.brand : LL.inkSoft,
                  fontWeight: _providerId == preset.id
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
                side: BorderSide(
                  color: _providerId == preset.id
                      ? LL.brand
                      : Colors.transparent,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _base,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: '接口地址（填到 /v1 为止）'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _model,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: '模型 ID'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _key,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: 'API Key',
            suffixIcon: IconButton(
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: LL.inkFaint,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                _canWritePublic
                    ? '配置保存到 /storage/emulated/0/LifeLens/config.json'
                    : '配置会保存到应用私有目录；要放到 /storage/emulated/0/LifeLens 就点右边授权',
                style: const TextStyle(fontSize: 12, color: LL.inkFaint),
              ),
            ),
            if (!_canWritePublic)
              TextButton(
                onPressed: _grantExternalStorage,
                style: TextButton.styleFrom(
                  foregroundColor: LL.brand,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  '授权外部存储',
                  style: TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        if (_message != null) ...[
          const SizedBox(height: 10),
          Text(_message!, style: const TextStyle(fontSize: 12, color: LL.inkSoft)),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _testing ? null : _test,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(64, 52),
                  foregroundColor: LL.brand,
                  side: const BorderSide(color: LL.brandSoft),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _testing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: LL.brand,
                        ),
                      )
                    : const Text('连接测试'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(onPressed: _save, child: const Text('保存')),
            ),
          ],
        ),
      ],
    ),
  );
}
