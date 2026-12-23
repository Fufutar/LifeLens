import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'assistant_config.dart';

enum AssistantApiError { noConfig, network, http, empty, parse }

class AssistantApiException implements Exception {
  const AssistantApiException(this.error, this.message, {this.statusCode});

  final AssistantApiError error;
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ChatMessage {
  const ChatMessage(
    this.role,
    this.content, {
    this.toolCallId,
    this.toolCalls,
  });

  const ChatMessage.tool(this.toolCallId, this.content)
    : role = 'tool',
      toolCalls = null;

  final String role;
  final String content;
  final String? toolCallId;
  final List<AssistantToolCall>? toolCalls;

  Map<String, dynamic> toJson() => {
    'role': role,
    'content': content,
    if (toolCallId != null) 'tool_call_id': toolCallId,
    if (toolCalls != null && toolCalls!.isNotEmpty)
      'tool_calls': toolCalls!.map((t) => t.toJson()).toList(),
  };
}

/// 模型返回的一次工具调用。
class AssistantToolCall {
  const AssistantToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;
  final Map<String, dynamic> arguments;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': 'function',
    'function': {'name': name, 'arguments': jsonEncode(arguments)},
  };
}

class TokenUsage {
  const TokenUsage({
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
  });

  final int promptTokens, completionTokens, totalTokens;

  bool get hasData =>
      totalTokens > 0 || promptTokens > 0 || completionTokens > 0;

  TokenUsage operator +(TokenUsage other) => TokenUsage(
    promptTokens: promptTokens + other.promptTokens,
    completionTokens: completionTokens + other.completionTokens,
    totalTokens: totalTokens + other.totalTokens,
  );
}

/// 一次非流式补全的结果：可能只有文字，也可能带工具调用。
class AssistantReply {
  const AssistantReply({
    required this.content,
    required this.toolCalls,
    this.usage,
  });

  final String content;
  final List<AssistantToolCall> toolCalls;
  final TokenUsage? usage;

  ChatMessage toMessage() => ChatMessage(
    'assistant',
    content,
    toolCalls: toolCalls,
  );
}

/// OpenAI 兼容的 Chat Completions 客户端。
///
/// 只负责请求和解析，不碰数据库和业务工具。工具层以后再接到这里。
class AssistantClient {
  AssistantClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _requestTimeout = Duration(seconds: 60);

  Future<String> complete(
    AssistantConfig config,
    List<ChatMessage> messages,
  ) async {
    _ensureReady(config);
    final request = http.Request('POST', config.endpoint())
      ..headers.addAll(_headers(config))
      ..body = jsonEncode(_body(config, messages));
    final response = await _send(request);
    return _parseComplete(response);
  }

  /// 带工具定义的非流式补全，供 Agent 循环使用。
  Future<AssistantReply> completeWithTools(
    AssistantConfig config,
    List<ChatMessage> messages, {
    required List<Map<String, dynamic>> tools,
  }) async {
    _ensureReady(config);
    final request = http.Request('POST', config.endpoint())
      ..headers.addAll(_headers(config))
      ..body = jsonEncode({
        'model': config.modelId.trim(),
        'messages': messages.map((m) => m.toJson()).toList(),
        'tools': tools,
        'tool_choice': 'auto',
        'temperature': 0.2,
      });
    final response = await _send(request);
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const AssistantApiException(
        AssistantApiError.parse,
        '返回内容看不懂，换一个模型试试',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const AssistantApiException(
        AssistantApiError.parse,
        '返回内容看不懂，换一个模型试试',
      );
    }
    final message = decoded['choices']?[0]?['message'];
    final content = message is Map<String, dynamic> ? message['content'] : null;
    final toolCalls = <AssistantToolCall>[];
    if (message is Map<String, dynamic> && message['tool_calls'] is List) {
      for (final raw in message['tool_calls'] as List) {
        if (raw is! Map<String, dynamic>) continue;
        final function = raw['function'];
        if (function is! Map<String, dynamic>) continue;
        final name = function['name'];
        final rawArgs = function['arguments'];
        Map<String, dynamic> arguments = const {};
        if (rawArgs is String) {
          try {
            final parsed = jsonDecode(rawArgs);
            if (parsed is Map<String, dynamic>) arguments = parsed;
          } catch (_) {
            arguments = const {};
          }
        } else if (rawArgs is Map<String, dynamic>) {
          arguments = rawArgs;
        }
        toolCalls.add(
          AssistantToolCall(
            id: raw['id'] as String? ?? '',
            name: name is String ? name : '',
            arguments: arguments,
          ),
        );
      }
    }
    return AssistantReply(
      content: content is String ? content : '',
      toolCalls: toolCalls,
      usage: _parseUsage(decoded['usage']),
    );
  }

  TokenUsage? _parseUsage(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final prompt = (raw['prompt_tokens'] as num?)?.toInt() ?? 0;
    final completion = (raw['completion_tokens'] as num?)?.toInt() ?? 0;
    return TokenUsage(
      promptTokens: prompt,
      completionTokens: completion,
      totalTokens: (raw['total_tokens'] as num?)?.toInt() ?? prompt + completion,
    );
  }

  Future<double> fetchDeepSeekBalance(AssistantConfig config) async {
    if (config.apiKey.trim().isEmpty) {
      throw const AssistantApiException(
        AssistantApiError.noConfig,
        '请先填写 DeepSeek API Key',
      );
    }
    final request = http.Request(
      'GET',
      Uri.parse('https://api.deepseek.com/user/balance'),
    )..headers.addAll(_headers(config));
    final response = await _send(request);
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final infos = decoded is Map<String, dynamic>
          ? decoded['balance_infos']
          : null;
      if (infos is List && infos.isNotEmpty) {
        final entry = infos.firstWhere(
          (info) => info is Map && info['currency'] == 'CNY',
          orElse: () => infos.first,
        );
        final raw = entry is Map ? entry['total_balance'] : null;
        final balance = raw is String ? double.tryParse(raw) : null;
        if (balance != null && balance.isFinite) return balance;
      }
    } on FormatException {
      // Use the same user-facing message for malformed JSON and invalid data.
    }
    throw const AssistantApiException(
      AssistantApiError.parse,
      '无法读取 DeepSeek 余额，请稍后重试',
    );
  }

  /// 流式返回模型输出的增量文本。
  Stream<String> stream(
    AssistantConfig config,
    List<ChatMessage> messages,
  ) async* {
    _ensureReady(config);
    final request = http.Request('POST', config.endpoint())
      ..headers.addAll(_headers(config))
      ..body = jsonEncode(_body(config, messages, stream: true));

    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(_requestTimeout);
    } on TimeoutException {
      throw const AssistantApiException(
        AssistantApiError.network,
        '请求超时，检查网络后重试',
      );
    } catch (_) {
      throw const AssistantApiException(
        AssistantApiError.network,
        '网络连不上，检查地址或网络后再试',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = await response.stream.bytesToString();
      throw _httpError(response.statusCode, body);
    }

    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty) continue;
      if (payload == '[DONE]') return;
      final delta = extractStreamDelta(payload);
      if (delta != null && delta.isNotEmpty) yield delta;
    }
  }

  Map<String, String> _headers(AssistantConfig config) => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${config.apiKey.trim()}',
  };

  Map<String, dynamic> _body(
    AssistantConfig config,
    List<ChatMessage> messages, {
    bool stream = false,
  }) => {
    'model': config.modelId.trim(),
    'messages': messages.map((m) => m.toJson()).toList(),
    'stream': stream,
    'temperature': 0.7,
  };

  Future<http.Response> _send(http.Request request) async {
    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(_requestTimeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const AssistantApiException(
        AssistantApiError.network,
        '请求超时，检查网络后重试',
      );
    } catch (_) {
      throw const AssistantApiException(
        AssistantApiError.network,
        '网络连不上，检查地址或网络后再试',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _httpError(response.statusCode, response.body);
    }
    return response;
  }

  String _parseComplete(http.Response response) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const AssistantApiException(
        AssistantApiError.parse,
        '返回内容看不懂，换一个模型试试',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const AssistantApiException(
        AssistantApiError.parse,
        '返回内容看不懂，换一个模型试试',
      );
    }
    final content = decoded['choices']?[0]?['message']?['content'];
    if (content is String && content.trim().isNotEmpty) {
      return content.trim();
    }
    throw const AssistantApiException(
      AssistantApiError.empty,
      '模型没有返回内容，换一个模型试试',
    );
  }

  AssistantApiException _httpError(int statusCode, String body) {
    final detail = _errorDetail(body);
    final suffix = detail == null ? '' : '：$detail';
    final String message;
    if (statusCode == 401 || statusCode == 403) {
      message = 'Key 无效或没有权限（$statusCode）$suffix。'
          '请确认 Key 复制完整、没有多余空格，并且和所选服务商对应';
    } else if (statusCode == 404) {
      message = '地址或模型名不对（$statusCode）$suffix';
    } else if (statusCode == 429) {
      message = '请求太频繁或余额不足（$statusCode）$suffix';
    } else if (statusCode >= 500) {
      message = '服务端暂时不可用（$statusCode）$suffix';
    } else {
      message = '请求失败（$statusCode）$suffix';
    }
    return AssistantApiException(
      AssistantApiError.http,
      message,
      statusCode: statusCode,
    );
  }

  /// 从服务商返回体里取 `error.message`，把官方原因直接展示给用户。
  String? _errorDetail(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message'];
          if (message is String && message.trim().isNotEmpty) {
            return message.trim();
          }
          final code = error['code'];
          if (code is String && code.trim().isNotEmpty) return code.trim();
        }
        final message = decoded['message'];
        if (message is String && message.trim().isNotEmpty) {
          return message.trim();
        }
      }
      return null;
    } catch (_) {
      final short = trimmed.length > 160 ? '${trimmed.substring(0, 160)}…' : trimmed;
      return short;
    }
  }

  void _ensureReady(AssistantConfig config) {
    if (!config.isReady) {
      throw const AssistantApiException(
        AssistantApiError.noConfig,
        '还没配置模型，先填 Key、地址和模型名',
      );
    }
  }
}

/// 从一行 SSE `data:` 负载里取内容增量。不是数据块时返回 null。
String? extractStreamDelta(String payload) {
  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic>) return null;
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return null;
    final first = choices.first;
    if (first is! Map<String, dynamic>) return null;
    final delta = first['delta'];
    if (delta is! Map<String, dynamic>) return null;
    final content = delta['content'];
    return content is String ? content : null;
  } catch (_) {
    return null;
  }
}
