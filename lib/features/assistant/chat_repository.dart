import 'dart:convert';

import '../../data/app_database.dart';

class ChatSession {
  const ChatSession({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.lastMessagePreview,
  });

  final int id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? lastMessagePreview;
}

/// 持久化在 `actions_json` 数组里的本轮参考证据（向下兼容旧版纯字符串数组）。
class MessageEvidence {
  const MessageEvidence({
    this.memoryIds = const [],
    this.memoryLabels = const [],
    this.stats = const [],
  });

  final List<int> memoryIds;
  final List<String> memoryLabels;
  final List<String> stats;

  bool get isEmpty =>
      memoryIds.isEmpty && memoryLabels.isEmpty && stats.isEmpty;

  Map<String, dynamic> toJson() => {
    'type': 'evidence',
    'v': 1,
    'memoryIds': memoryIds,
    'memoryLabels': memoryLabels,
    'stats': stats,
  };

  static MessageEvidence? tryParse(Object? raw) {
    if (raw is! Map<String, dynamic> || raw['type'] != 'evidence') return null;
    final ids = (raw['memoryIds'] as List?)
            ?.whereType<num>()
            .map((n) => n.toInt())
            .toList() ??
        const <int>[];
    final labels = (raw['memoryLabels'] as List?)
            ?.whereType<String>()
            .toList() ??
        const <String>[];
    final stats =
        (raw['stats'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final ev = MessageEvidence(
      memoryIds: List.unmodifiable(ids),
      memoryLabels: List.unmodifiable(labels),
      stats: List.unmodifiable(stats),
    );
    return ev.isEmpty ? null : ev;
  }
}

class StoredChatMessage {
  const StoredChatMessage({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    required this.actions,
    this.evidence,
    required this.createdAt,
  });

  final int id;
  final int sessionId;
  final String role;
  final String content;
  final List<String> actions;
  final MessageEvidence? evidence;
  final DateTime createdAt;
}

class ChatRepository {
  const ChatRepository();

  static const _defaultTitle = '新对话';

  Future<List<ChatSession>> listSessions({
    String? query,
    int limit = 50,
  }) async {
    final db = await AppDatabase.instance.database;
    final search = query?.trim() ?? '';
    final pattern = search
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final rows = await db.rawQuery(
      r'''
      SELECT s.id, s.title, s.created_at_ms, s.updated_at_ms, (
        SELECT substr(m.content, 1, 40) FROM chat_messages m
        WHERE m.session_id = s.id
        ORDER BY m.created_at_ms DESC, m.id DESC
        LIMIT 1
      ) AS last_message_preview
      FROM chat_sessions s
      WHERE ? = '' OR s.title LIKE ? ESCAPE '\' OR EXISTS (
        SELECT 1 FROM chat_messages m
        WHERE m.session_id = s.id AND m.content LIKE ? ESCAPE '\'
      )
      ORDER BY s.updated_at_ms DESC, s.id DESC
      LIMIT ?
    ''',
      [search, '%$pattern%', '%$pattern%', limit],
    );

    return [
      for (final row in rows)
        ChatSession(
          id: row['id'] as int,
          title: row['title'] as String,
          createdAt: _date(row['created_at_ms']),
          updatedAt: _date(row['updated_at_ms']),
          lastMessagePreview: row['last_message_preview'] as String?,
        ),
    ];
  }

  Future<ChatSession> createSession({String title = _defaultTitle}) async {
    final cleanTitle = _validateTitle(title);
    final db = await AppDatabase.instance.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = await db.insert('chat_sessions', {
      'title': cleanTitle,
      'created_at_ms': now,
      'updated_at_ms': now,
    });
    return ChatSession(
      id: id,
      title: cleanTitle,
      createdAt: _date(now),
      updatedAt: _date(now),
    );
  }

  Future<void> renameSession(int id, String title) async {
    final cleanTitle = _validateTitle(title);
    final db = await AppDatabase.instance.database;
    await db.update(
      'chat_sessions',
      {
        'title': cleanTitle,
        'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteSession(int id) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      await txn.delete(
        'chat_messages',
        where: 'session_id = ?',
        whereArgs: [id],
      );
      await txn.delete('chat_sessions', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<StoredChatMessage>> messagesForSession(int sessionId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'chat_messages',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'created_at_ms ASC, id ASC',
    );
    return [
      for (final row in rows) _parseMessage(row),
    ];
  }

  Future<StoredChatMessage> addMessage({
    required int sessionId,
    required String role,
    required String content,
    List<String> actions = const [],
    MessageEvidence? evidence,
  }) async {
    final savedActions = List<String>.unmodifiable(actions);
    final savedEvidence =
        evidence == null || evidence.isEmpty ? null : evidence;
    final db = await AppDatabase.instance.database;
    return db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final title = role == 'user'
          ? String.fromCharCodes(
              content
                  .replaceAll(RegExp(r'\s+'), ' ')
                  .trim()
                  .runes
                  .take(18),
            )
          : '';
      final updated = await txn.rawUpdate(
        '''
        UPDATE chat_sessions
        SET updated_at_ms = ?,
            title = CASE WHEN title = ? AND ? <> '' THEN ? ELSE title END
        WHERE id = ?
        ''',
        [now, _defaultTitle, title, title, sessionId],
      );
      if (updated == 0) {
        throw ArgumentError.value(sessionId, 'sessionId', '会话不存在');
      }
      final encoded = encodeActionsAndEvidence(savedActions, savedEvidence);
      final id = await txn.insert('chat_messages', {
        'session_id': sessionId,
        'role': role,
        'content': content,
        'actions_json': encoded,
        'created_at_ms': now,
      });
      return StoredChatMessage(
        id: id,
        sessionId: sessionId,
        role: role,
        content: content,
        actions: savedActions,
        evidence: savedEvidence,
        createdAt: _date(now),
      );
    });
  }

  /// 向下兼容的编码：`actions_json` 仍是数组，字符串为动作，追加 `evidence` 对象。
  static String encodeActionsAndEvidence(
    List<String> actions,
    MessageEvidence? evidence,
  ) => jsonEncode([
    ...actions,
    if (evidence != null && !evidence.isEmpty) evidence.toJson(),
  ]);

  static ({List<String> actions, MessageEvidence? evidence})
      decodeActionsAndEvidence(String? raw) {
    if (raw == null || raw.isEmpty) {
      return (actions: const [], evidence: null);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return (actions: const [], evidence: null);
      final actions = <String>[];
      MessageEvidence? evidence;
      for (final item in decoded) {
        if (item is String) {
          actions.add(item);
        } else {
          evidence ??= MessageEvidence.tryParse(item);
        }
      }
      return (actions: List.unmodifiable(actions), evidence: evidence);
    } on FormatException {
      return (actions: const [], evidence: null);
    }
  }

  static StoredChatMessage _parseMessage(Map<String, Object?> row) {
    final parsed = decodeActionsAndEvidence(row['actions_json'] as String?);
    return StoredChatMessage(
      id: row['id'] as int,
      sessionId: row['session_id'] as int,
      role: row['role'] as String,
      content: row['content'] as String,
      actions: parsed.actions,
      evidence: parsed.evidence,
      createdAt: _date(row['created_at_ms']),
    );
  }

  static String _validateTitle(String title) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.runes.length > 40) {
      throw ArgumentError.value(title, 'title', '会话标题应为 1–40 字');
    }
    return cleanTitle;
  }

  static DateTime _date(Object? value) =>
      DateTime.fromMillisecondsSinceEpoch(value as int);
}
