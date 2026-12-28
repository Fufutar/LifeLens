import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'assistant_agent.dart';
import 'assistant_client.dart';
import 'assistant_config.dart';
import 'assistant_config_store.dart';
import 'assistant_tools.dart';
import 'chat_repository.dart';
import 'context_builder.dart';
import 'fast_path.dart';
import 'lens_persona.dart';
import 'memory_page.dart';
import 'memory_repository.dart';
import 'persona_page.dart';
import 'usage_page.dart';
import 'usage_repository.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({
    super.key,
    required this.onSettings,
    this.onDataChanged,
    this.configVersion = 0,
  });

  final VoidCallback onSettings;
  final VoidCallback? onDataChanged;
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
  final _chatRepo = const ChatRepository();
  final _contextBuilder = const AssistantContextBuilder();
  final _personaStore = const LensPersonaStore();
  final _usageRepo = const UsageRepository();
  final _input = TextEditingController();
  final _scroll = ScrollController();

  AssistantConfig _config = AssistantConfig.empty;
  LensPersona _persona = LensPersona.defaults;
  BalanceStatus? _balanceStatus;
  String? _proactiveGreeting;
  ChatSession? _activeSession;
  final List<_ChatEntry> _entries = [];
  List<String> _recentToolNames = const [];
  bool _loading = true;
  bool _sending = false;

  @override
  void didUpdateWidget(covariant AssistantPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.configVersion != widget.configVersion) {
      _loadConfig();
      _loadPersonaAndBalance();
      _loadProactiveGreeting();
    }
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await Future.wait([
      _loadConfig(),
      _loadPersonaAndBalance(),
      _loadProactiveGreeting(),
      _restoreLatestSession(),
    ]);
  }

  Future<void> _loadProactiveGreeting() async {
    try {
      final bundle = await _contextBuilder.buildBundle();
      if (!mounted) return;
      setState(() => _proactiveGreeting = bundle.greetingLine);
    } catch (_) {}
  }

  Future<void> _loadPersonaAndBalance() async {
    try {
      final persona = await _personaStore.load();
      final budget = await _usageRepo.loadBudget();
      final summary = await _usageRepo.summary();
      final status = UsageRepository.evaluateBalance(
        budget: budget,
        totalCostCny: summary.totalCostCny,
      );
      if (!mounted) return;
      setState(() {
        _persona = persona;
        _balanceStatus = status;
      });
    } catch (_) {}
  }

  Future<void> _openPersonaPage() async {
    final updated = await Navigator.of(context).push<LensPersona>(
      MaterialPageRoute<LensPersona>(
        builder: (_) => PersonaPage(initial: _persona),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _persona = updated);
    }
  }

  Future<void> _openUsagePage() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => UsagePage(onChanged: _loadPersonaAndBalance),
      ),
    );
    await _loadPersonaAndBalance();
  }

  Future<void> _restoreLatestSession() async {
    try {
      final sessions = await _chatRepo.listSessions(limit: 1);
      if (sessions.isEmpty || !mounted) return;
      await _openSession(sessions.first);
    } catch (_) {
      // 读取历史失败时保持空白新对话，不阻塞页面
    }
  }

  Future<void> _openSession(ChatSession session) async {
    final stored = await _chatRepo.messagesForSession(session.id);
    if (!mounted) return;
    setState(() {
      _activeSession = session;
      _recentToolNames = const [];
      _entries
        ..clear()
        ..addAll(
          stored.map(
            (m) => m.role == 'user'
                ? _ChatEntry.user(m.content)
                : _ChatEntry.assistant(
                    m.content,
                    actions: m.actions,
                    evidence: m.evidence,
                  ),
          ),
        );
    });
    _scrollToBottom();
  }

  void _startNewSession() {
    if (_sending) return;
    setState(() {
      _activeSession = null;
      _recentToolNames = const [];
      _entries.clear();
    });
    _loadProactiveGreeting();
  }

  Future<void> _openHistorySheet() async {
    if (_sending) return;
    final picked = await showLLSheet<_HistorySheetAction>(
      context,
      builder: (_) => _SessionHistorySheet(
        repo: _chatRepo,
        activeSessionId: _activeSession?.id,
      ),
    );
    if (!mounted || picked == null) return;
    if (picked.createNew) {
      _startNewSession();
      return;
    }
    if (picked.session != null) {
      await _openSession(picked.session!);
      return;
    }
    if (picked.deletedActive) {
      _startNewSession();
    } else if (_activeSession != null) {
      // 刷新可能被重命名的当前会话标题
      final list = await _chatRepo.listSessions(limit: 50);
      final updated = list.where((s) => s.id == _activeSession!.id).firstOrNull;
      if (mounted && updated != null) {
        setState(() => _activeSession = updated);
      }
    }
  }

  void _openMemoryPage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const MemoryPage()),
    );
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

  void _send() {
    if (_sending) return;
    final text = _input.text.trim();
    if (text.isEmpty) return;
    final isEmptySession = _entries.isEmpty;
    final isFastPath =
        LocalFastPath.matchIntent(text, isEmptySession: isEmptySession) != null;
    if (!isFastPath && !_config.isReady) {
      showLLToast(context, '请先在设置 → AI 模型里填入 API Key');
      widget.onSettings();
      return;
    }
    _input.clear();
    setState(() {
      _entries.add(_ChatEntry.user(text));
      _entries.add(
        _ChatEntry.assistant(
          '',
          status: isFastPath ? '正在本地查询…' : '正在思考…',
        ),
      );
      _sending = true;
    });
    _scrollToBottom();
    _run(text, isEmptySession: isEmptySession);
  }

  Future<void> _run(String text, {required bool isEmptySession}) async {
    int? sessionId = _activeSession?.id;
    try {
      if (sessionId == null) {
        final created = await _chatRepo.createSession();
        sessionId = created.id;
        if (mounted) setState(() => _activeSession = created);
      }
      await _chatRepo.addMessage(
        sessionId: sessionId,
        role: 'user',
        content: text,
      );
      // 刷新首条消息自动生成的标题
      final sessions = await _chatRepo.listSessions(limit: 20);
      final refreshed = sessions.where((s) => s.id == sessionId).firstOrNull;
      if (mounted && refreshed != null) {
        setState(() => _activeSession = refreshed);
      }
    } catch (_) {
      // 持久化失败不阻断本次对话
    }

    // 1) 明确查账短句优先走本地 0 Token 快查（不限空会话，无需 API Key / 断网可用）
    try {
      final fast = await LocalFastPath.tryHandle(
        text,
        isEmptySession: isEmptySession,
      );
      if (fast != null) {
        final evidence = MessageEvidence(stats: fast.evidenceTags);
        if (mounted) {
          setState(() {
            _entries.last.text = fast.reply;
            _entries.last.status = null;
            _entries.last.evidence = evidence;
          });
        }
        if (sessionId != null) {
          try {
            await _chatRepo.addMessage(
              sessionId: sessionId,
              role: 'assistant',
              content: fast.reply,
              evidence: evidence,
            );
          } catch (_) {}
        }
        if (mounted) {
          setState(() => _sending = false);
          _scrollToBottom();
        }
        return;
      }
    } catch (_) {}

    final rawMessages = <ChatMessage>[
      for (final entry in _entries)
        if (entry.text.isNotEmpty)
          ChatMessage(entry.isUser ? 'user' : 'assistant', entry.text),
    ];
    final windowed = AssistantContextBuilder.trimHistory(rawMessages);

    ContextBundle bundle = const ContextBundle();
    try {
      bundle = await _contextBuilder.buildBundle(userQuery: text);
    } catch (_) {
      bundle = const ContextBundle();
    }
    final evidence = bundle.toEvidence();

    String replyText;
    List<String> executedActions = const [];
    try {
      final result = await const AssistantAgent().run(
        config: _config,
        messages: windowed,
        contextBlock: bundle.promptBlock,
        assistantName: _persona.displayName,
        recentToolNames: _recentToolNames,
        confirmBatch: _confirmBatch,
        onStatus: (status) {
          if (!mounted || _entries.isEmpty) return;
          setState(() => _entries.last.status = status);
        },
      );
      replyText = result.text;
      executedActions = result.executedActions;
      if (result.calledToolNames.isNotEmpty) {
        _recentToolNames = result.calledToolNames;
      }
      if (result.usage.hasData) {
        try {
          await _usageRepo.record(
            providerId: _config.providerId,
            modelId: _config.modelId,
            usage: result.usage,
          );
          await _loadPersonaAndBalance();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _entries.last.text = replyText;
        _entries.last.status = null;
        _entries.last.actions = executedActions;
        _entries.last.evidence = evidence;
      });
      if (result.didMutate) {
        widget.onDataChanged?.call();
        _loadProactiveGreeting();
      }
    } on AssistantApiException catch (error) {
      replyText = error.message;
      if (!mounted) return;
      setState(() {
        _entries.last.text = replyText;
        _entries.last.status = null;
      });
    } catch (_) {
      replyText = '出错了，再试一次';
      if (!mounted) return;
      setState(() {
        _entries.last.text = replyText;
        _entries.last.status = null;
      });
    } finally {
      if (sessionId != null && _entries.isNotEmpty && _entries.last.text.isNotEmpty) {
        try {
          await _chatRepo.addMessage(
            sessionId: sessionId,
            role: 'assistant',
            content: _entries.last.text,
            actions: _entries.last.actions,
            evidence: _entries.last.evidence,
          );
        } catch (_) {}
      }
      if (mounted) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  Future<List<bool>> _confirmBatch(List<AgentToolAction> actions) async {
    final result = await showLLSheet<List<bool>>(
      context,
      builder: (_) => _BatchActionConfirmSheet(actions: actions),
    );
    return result ?? List<bool>.filled(actions.length, false);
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
        eyebrow: '你的健康助手',
        title: _persona.displayName,
        onSettings: widget.onSettings,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 0, LL.gutter, 8),
        child: _SessionToolbar(
          title: _activeSession?.title ?? '新对话',
          onHistory: _openHistorySheet,
          onMemory: _openMemoryPage,
          onNewChat: _startNewSession,
        ),
      ),
      if (!_loading && !_config.isReady)
        Padding(
          padding: const EdgeInsets.fromLTRB(LL.gutter, 0, LL.gutter, 8),
          child: _SetupPromptCard(onTap: widget.onSettings),
        ),
      if (_balanceStatus != null && _balanceStatus!.isLow)
        Padding(
          padding: const EdgeInsets.fromLTRB(LL.gutter, 0, LL.gutter, 8),
          child: _LowBalanceBanner(
            status: _balanceStatus!,
            onTap: _openUsagePage,
          ),
        ),
      Expanded(
        child: _entries.isEmpty
            ? _EmptyChat(
                persona: _persona,
                proactiveGreeting: _proactiveGreeting,
                examples: _examples,
                onTapAvatar: _openPersonaPage,
                onExample: (text) => setState(() => _input.text = text),
              )
            : ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(LL.gutter, 8, LL.gutter, 16),
                itemCount: _entries.length,
                itemBuilder: (context, index) => _Bubble(
                  entry: _entries[index],
                  persona: _persona,
                ),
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
  _ChatEntry.assistant(
    this.text, {
    this.status,
    this.actions = const [],
    this.evidence,
  }) : isUser = false;

  String text;
  String? status;
  List<String> actions = const [];
  MessageEvidence? evidence;
  final bool isUser;
}

class _SessionToolbar extends StatelessWidget {
  const _SessionToolbar({
    required this.title,
    required this.onHistory,
    required this.onMemory,
    required this.onNewChat,
  });

  final String title;
  final VoidCallback onHistory;
  final VoidCallback onMemory;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Pressable(
          onTap: onHistory,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: LL.surface,
              borderRadius: BorderRadius.circular(12),
              boxShadow: LL.shadow,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.history_rounded,
                  size: 17,
                  color: LL.inkSoft,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: LL.ink,
                    ),
                  ),
                ),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: LL.inkFaint,
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      _ToolbarIconButton(
        icon: Icons.bookmark_outline_rounded,
        tooltip: '长期记忆',
        onTap: onMemory,
      ),
      const SizedBox(width: 8),
      _ToolbarIconButton(
        icon: Icons.add_comment_outlined,
        tooltip: '新对话',
        onTap: onNewChat,
      ),
    ],
  );
}

class _ToolbarIconButton extends StatelessWidget {
  const _ToolbarIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Pressable(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: LL.surface,
          borderRadius: BorderRadius.circular(12),
          boxShadow: LL.shadow,
        ),
        child: Icon(icon, size: 18, color: LL.inkSoft),
      ),
    ),
  );
}

class _HistorySheetAction {
  const _HistorySheetAction({
    this.session,
    this.createNew = false,
    this.deletedActive = false,
  });

  final ChatSession? session;
  final bool createNew;
  final bool deletedActive;
}

class _SessionHistorySheet extends StatefulWidget {
  const _SessionHistorySheet({
    required this.repo,
    this.activeSessionId,
  });

  final ChatRepository repo;
  final int? activeSessionId;

  @override
  State<_SessionHistorySheet> createState() => _SessionHistorySheetState();
}

class _SessionHistorySheetState extends State<_SessionHistorySheet> {
  final _search = TextEditingController();
  List<ChatSession> _sessions = const [];
  bool _loading = true;
  bool _deletedActive = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load([String? query]) async {
    final list = await widget.repo.listSessions(query: query);
    if (!mounted) return;
    setState(() {
      _sessions = list;
      _loading = false;
    });
  }

  Future<void> _rename(ChatSession session) async {
    final nextTitle = await showDialog<String>(
      context: context,
      builder: (_) => _RenameSessionDialog(initial: session.title),
    );
    if (nextTitle == null || nextTitle.trim().isEmpty) return;
    await widget.repo.renameSession(session.id, nextTitle.trim());
    await _load(_search.text);
  }

  Future<void> _delete(ChatSession session) async {
    await widget.repo.deleteSession(session.id);
    if (session.id == widget.activeSessionId) _deletedActive = true;
    await _load(_search.text);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      Navigator.pop(
        context,
        _HistorySheetAction(deletedActive: _deletedActive),
      );
    },
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('历史对话', style: LL.title)),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.pop(
                  context,
                  const _HistorySheetAction(createNew: true),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: LL.brandSoft,
                  foregroundColor: LL.brand,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('新对话', style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            onChanged: _load,
            style: LL.body,
            decoration: const InputDecoration(
              hintText: '搜索过往聊天标题或内容',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: _loading
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: LL.brand,
                      ),
                    ),
                  )
                : _sessions.isEmpty
                ? const EmptyHint(
                    icon: Icons.chat_bubble_outline_rounded,
                    text: '还没有匹配的历史对话',
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: _sessions.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: LL.line),
                    itemBuilder: (_, i) {
                      final s = _sessions[i];
                      final isCurrent = s.id == widget.activeSessionId;
                      return InkWell(
                        onTap: () => Navigator.pop(
                          context,
                          _HistorySheetAction(session: s),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (isCurrent)
                                          Container(
                                            width: 6,
                                            height: 6,
                                            margin: const EdgeInsets.only(right: 6),
                                            decoration: const BoxDecoration(
                                              color: LL.brand,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        Expanded(
                                          child: Text(
                                            s.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: isCurrent
                                                  ? FontWeight.w700
                                                  : FontWeight.w600,
                                              color: isCurrent
                                                  ? LL.brand
                                                  : LL.ink,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          relativeDay(s.updatedAt),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: LL.inkFaint,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (s.lastMessagePreview != null &&
                                        s.lastMessagePreview!.trim().isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        s.lastMessagePreview!
                                            .replaceAll(RegExp(r'\s+'), ' ')
                                            .trim(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: LL.caption,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                icon: const Icon(
                                  Icons.more_horiz_rounded,
                                  size: 18,
                                  color: LL.inkFaint,
                                ),
                                onSelected: (action) {
                                  if (action == 'rename') _rename(s);
                                  if (action == 'delete') _delete(s);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'rename',
                                    child: Text('重命名'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      '删除',
                                      style: TextStyle(color: LL.danger),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}

class _RenameSessionDialog extends StatefulWidget {
  const _RenameSessionDialog({required this.initial});

  final String initial;

  @override
  State<_RenameSessionDialog> createState() => _RenameSessionDialogState();
}

class _RenameSessionDialogState extends State<_RenameSessionDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('重命名对话'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 40,
      decoration: const InputDecoration(hintText: '输入新标题'),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('保存'),
      ),
    ],
  );
}

class _SetupPromptCard extends StatelessWidget {
  const _SetupPromptCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LLCard(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: const Row(
      children: [
        IconBadge(
          icon: Icons.tune_rounded,
          color: LL.brand,
          background: LL.brandSoft,
          size: 36,
        ),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '先去设置里配置模型',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: LL.ink,
                ),
              ),
              SizedBox(height: 2),
              Text('填入服务商与 API Key 即可开始对话', style: LL.caption),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: LL.inkFaint, size: 20),
      ],
    ),
  );
}

class _LowBalanceBanner extends StatelessWidget {
  const _LowBalanceBanner({required this.status, required this.onTap});

  final BalanceStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: LL.foodSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: LL.food,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${status.isFromRemote ? '账户余额' : '预估剩余额度'} ¥${status.remainingCny.toStringAsFixed(2)}'
              '（低于预警线 ¥${status.warnBelowCny.toStringAsFixed(2)}）',
              style: const TextStyle(
                fontSize: 12,
                color: LL.food,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Text(
            '查看用量',
            style: TextStyle(
              fontSize: 12,
              color: LL.food,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 2),
          const Icon(Icons.chevron_right_rounded, size: 16, color: LL.food),
        ],
      ),
    ),
  );
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({
    required this.persona,
    this.proactiveGreeting,
    required this.examples,
    required this.onTapAvatar,
    required this.onExample,
  });

  final LensPersona persona;
  final String? proactiveGreeting;
  final List<String> examples;
  final VoidCallback onTapAvatar;
  final ValueChanged<String> onExample;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(LL.gutter, 20, LL.gutter, 16),
    children: [
      Center(
        child: Pressable(
          onTap: onTapAvatar,
          child: LensAvatar(persona: persona, size: 76, showRing: true),
        ),
      ),
      const SizedBox(height: 14),
      Text(
        persona.displayName,
        textAlign: TextAlign.center,
        style: LL.title.copyWith(fontSize: 20),
      ),
      const SizedBox(height: 6),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          proactiveGreeting ?? persona.displayTagline,
          textAlign: TextAlign.center,
          style: proactiveGreeting != null
              ? LL.body.copyWith(fontSize: 13.5, color: LL.inkSoft)
              : LL.caption,
        ),
      ),
      const SizedBox(height: 6),
      Center(
        child: TextButton(
          onPressed: onTapAvatar,
          style: TextButton.styleFrom(
            foregroundColor: LL.brand,
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('自定义形象与名字', style: TextStyle(fontSize: 12)),
        ),
      ),
      const SizedBox(height: 20),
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

/// 同轮工具写入的合并确认卡：单项简洁展示，多项支持逐条勾选后一次确认。
class _BatchActionConfirmSheet extends StatefulWidget {
  const _BatchActionConfirmSheet({required this.actions});

  final List<AgentToolAction> actions;

  @override
  State<_BatchActionConfirmSheet> createState() =>
      _BatchActionConfirmSheetState();
}

class _BatchActionConfirmSheetState extends State<_BatchActionConfirmSheet> {
  late final List<bool> _checked = List<bool>.filled(
    widget.actions.length,
    true,
  );

  int get _selectedCount => _checked.where((v) => v).length;

  @override
  Widget build(BuildContext context) {
    final multiple = widget.actions.length > 1;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.65,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            multiple ? '确认这 ${widget.actions.length} 项记录' : '确认修改',
            style: LL.title,
          ),
          const SizedBox(height: 5),
          Text(
            multiple ? '勾选需要写入的项目，点一次即可全部执行' : '确认后才会真正写入记录',
            style: LL.caption,
          ),
          const SizedBox(height: 14),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: widget.actions.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final action = widget.actions[i];
                final selected = _checked[i];
                if (!multiple) {
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: LL.surfaceMuted,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      action.description,
                      style: const TextStyle(fontSize: 14, color: LL.ink),
                    ),
                  );
                }
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _checked[i] = !_checked[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? LL.brandSoft : LL.surfaceMuted,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? LL.brand.withValues(alpha: 0.35)
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 20,
                          color: selected ? LL.brand : LL.inkFaint,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            action.description,
                            style: TextStyle(
                              fontSize: 14,
                              color: selected ? LL.ink : LL.inkFaint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(
                    context,
                    List<bool>.filled(widget.actions.length, false),
                  ),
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
                  onPressed: _selectedCount == 0
                      ? null
                      : () => Navigator.pop(context, List<bool>.from(_checked)),
                  child: Text(
                    multiple ? '确认执行 $_selectedCount 项' : '确认修改',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.entry, required this.persona});

  final _ChatEntry entry;
  final LensPersona persona;

  MarkdownStyleSheet _markdownStyle(BuildContext context) =>
      MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        p: LL.body,
        h1: LL.title.copyWith(fontSize: 18),
        h2: LL.title.copyWith(fontSize: 16),
        h3: LL.title.copyWith(fontSize: 15),
        strong: LL.body.copyWith(fontWeight: FontWeight.w700),
        listBullet: LL.body.copyWith(color: LL.brand),
        blockquote: LL.body.copyWith(color: LL.inkSoft),
        blockquoteDecoration: BoxDecoration(
          color: LL.surfaceMuted,
          borderRadius: BorderRadius.circular(10),
          border: const Border(left: BorderSide(color: LL.brand, width: 3)),
        ),
        code: const TextStyle(
          fontSize: 13,
          color: LL.ink,
          backgroundColor: LL.surfaceMuted,
        ),
        codeblockDecoration: BoxDecoration(
          color: LL.surfaceMuted,
          borderRadius: BorderRadius.circular(10),
        ),
        horizontalRuleDecoration: const BoxDecoration(
          border: Border(top: BorderSide(color: LL.line, width: 1)),
        ),
        tableHead: LL.caption.copyWith(
          color: LL.ink,
          fontWeight: FontWeight.w700,
        ),
        tableBody: LL.caption.copyWith(color: LL.inkSoft),
        tableBorder: TableBorder.all(color: LL.line, width: 0.8),
      );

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
      child: Column(
        crossAxisAlignment: entry.isUser
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!entry.isUser) ...[
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LensAvatar(persona: persona, size: 22),
                  const SizedBox(width: 6),
                  Text(
                    persona.displayName,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: LL.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
          ],
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * (entry.isUser ? 0.78 : 0.88),
            ),
            decoration: BoxDecoration(
              color: entry.isUser ? LL.brandSoft : LL.surface,
              borderRadius: radius,
              boxShadow: entry.isUser ? null : LL.shadow,
            ),
            child: entry.text.isEmpty
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: LL.brand,
                        ),
                      ),
                      if (entry.status != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            entry.status!,
                            style: LL.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  )
                : entry.isUser
                ? SelectableText(entry.text, style: LL.body)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (entry.actions.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final act in entry.actions)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: LL.brandSoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 13,
                                      color: LL.brand,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        act,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: LL.brand,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      MarkdownBody(
                        data: entry.text,
                        selectable: true,
                        shrinkWrap: true,
                        styleSheet: _markdownStyle(context),
                      ),
                      if (entry.evidence != null && !entry.evidence!.isEmpty) ...[
                        const SizedBox(height: 8),
                        _EvidenceStrip(
                          evidence: entry.evidence!,
                          assistantName: persona.displayName,
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// 可折叠的「本轮提供给 Lens」证据条：把分层记忆与近 7 天统计变成肉眼可见的依据。
class _EvidenceStrip extends StatefulWidget {
  const _EvidenceStrip({
    required this.evidence,
    required this.assistantName,
  });

  final MessageEvidence evidence;
  final String assistantName;

  @override
  State<_EvidenceStrip> createState() => _EvidenceStripState();
}

class _EvidenceStripState extends State<_EvidenceStrip> {
  bool _expanded = false;
  Map<int, MemoryItem>? _resolvedMemories;

  Future<void> _toggle() async {
    final next = !_expanded;
    setState(() => _expanded = next);
    if (next &&
        _resolvedMemories == null &&
        widget.evidence.memoryIds.isNotEmpty) {
      try {
        final found = await const MemoryRepository().byIds(
          widget.evidence.memoryIds,
        );
        if (mounted) setState(() => _resolvedMemories = found);
      } catch (_) {}
    }
  }

  String get _summaryLabel {
    final parts = <String>[];
    if (widget.evidence.memoryIds.isNotEmpty) {
      parts.add('${widget.evidence.memoryIds.length} 条记忆');
    }
    if (widget.evidence.stats.isNotEmpty) {
      parts.addAll(widget.evidence.stats.take(2));
      if (widget.evidence.stats.length > 2) {
        parts.add('等 ${widget.evidence.stats.length} 项统计');
      }
    }
    return '本轮提供给 ${widget.assistantName} · ${parts.join(' · ')}';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Divider(height: 1, color: LL.line),
      const SizedBox(height: 6),
      GestureDetector(
        onTap: _toggle,
        behavior: HitTestBehavior.opaque,
        child: Row(
          children: [
            const Icon(
              Icons.layers_outlined,
              size: 13,
              color: LL.inkFaint,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                _summaryLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: LL.inkFaint),
              ),
            ),
            Icon(
              _expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 15,
              color: LL.inkFaint,
            ),
          ],
        ),
      ),
      if (_expanded) ...[
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: LL.surfaceMuted,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.evidence.memoryIds.isNotEmpty) ...[
                const Text(
                  '记忆参考',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: LL.inkSoft,
                  ),
                ),
                const SizedBox(height: 4),
                for (var i = 0; i < widget.evidence.memoryIds.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      _memoryLine(i),
                      style: const TextStyle(fontSize: 11.5, color: LL.inkSoft),
                    ),
                  ),
              ],
              if (widget.evidence.stats.isNotEmpty) ...[
                if (widget.evidence.memoryIds.isNotEmpty)
                  const SizedBox(height: 4),
                const Text(
                  '本地统计依据',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: LL.inkSoft,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final s in widget.evidence.stats)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: LL.surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          s,
                          style: const TextStyle(
                            fontSize: 11,
                            color: LL.inkSoft,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    ],
  );

  String _memoryLine(int index) {
    final id = widget.evidence.memoryIds[index];
    final resolved = _resolvedMemories;
    if (resolved != null) {
      final item = resolved[id];
      if (item == null) return '• 已删除（#$id）';
      final tag = item.tier == MemoryTier.episodic
          ? '${item.category.label}·近期'
          : item.category.label;
      return '• [$tag] ${item.content}';
    }
    if (index < widget.evidence.memoryLabels.length) {
      return '• ${widget.evidence.memoryLabels[index]}';
    }
    return '• 记忆 #$id';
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
  String? _message;

  @override
  void dispose() {
    _base.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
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
          'API Key 仅保存在本机应用私有目录，直接请求你所选服务商，不经过项目服务器。',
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
        const SizedBox(height: 8),
        const Text(
          '说明：旧版若在公共目录存过配置，首次读取时会自动迁移到应用私有目录。',
          style: TextStyle(fontSize: 12, color: LL.inkFaint),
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
