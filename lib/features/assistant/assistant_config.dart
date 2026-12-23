/// 内置的国产服务商预设。只存地址和推荐模型，能力不在代码里写死。
class AssistantProviderPreset {
  const AssistantProviderPreset({
    required this.id,
    required this.label,
    required this.baseUrl,
    required this.defaultModel,
  });

  final String id;
  final String label;
  final String baseUrl;
  final String defaultModel;
}

const assistantProviders = <AssistantProviderPreset>[
  AssistantProviderPreset(
    id: 'deepseek',
    label: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com',
    defaultModel: 'deepseek-chat',
  ),
  AssistantProviderPreset(
    id: 'kimi',
    label: 'Kimi（月之暗面）',
    baseUrl: 'https://api.moonshot.cn/v1',
    defaultModel: 'moonshot-v1-8k',
  ),
  AssistantProviderPreset(
    id: 'qwen',
    label: '通义千问（阿里云百炼）',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    defaultModel: 'qwen-plus',
  ),
  AssistantProviderPreset(
    id: 'custom',
    label: '自定义（OpenAI 兼容）',
    baseUrl: '',
    defaultModel: '',
  ),
];

AssistantProviderPreset providerById(String id) => assistantProviders.firstWhere(
  (p) => p.id == id,
  orElse: () => assistantProviders.last,
);

/// 当前使用的模型配置。
///
/// 由 AssistantConfigStore 将配置和 API Key 一起保存到配置文件。
class AssistantConfig {
  const AssistantConfig({
    required this.providerId,
    required this.baseUrl,
    required this.modelId,
    this.apiKey = '',
    this.timeoutSeconds = 30,
  });

  final String providerId;
  final String baseUrl;
  final String modelId;
  final String apiKey;
  final int timeoutSeconds;

  static const empty = AssistantConfig(
    providerId: 'custom',
    baseUrl: '',
    modelId: '',
  );

  bool get hasEndpoint => baseUrl.trim().isNotEmpty;
  bool get hasModel => modelId.trim().isNotEmpty;
  bool get hasKey => apiKey.trim().isNotEmpty;
  bool get isReady => hasEndpoint && hasModel && hasKey;

  AssistantConfig copyWith({
    String? providerId,
    String? baseUrl,
    String? modelId,
    String? apiKey,
    int? timeoutSeconds,
  }) => AssistantConfig(
    providerId: providerId ?? this.providerId,
    baseUrl: baseUrl ?? this.baseUrl,
    modelId: modelId ?? this.modelId,
    apiKey: apiKey ?? this.apiKey,
    timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
  );

  /// OpenAI 兼容的对话地址。预设都填到根域名或 /v1 为止，这里统一拼
  /// /chat/completions。
  Uri endpoint() {
    final base = baseUrl.trim();
    if (base.isEmpty) return Uri.parse('');
    final normalized = base.endsWith('/')
        ? base.substring(0, base.length - 1)
        : base;
    return Uri.parse('$normalized/chat/completions');
  }

  /// 配置写入本地 JSON 文件，包含 Key，方便调试时直接查看。
  Map<String, dynamic> toJson() => {
    'providerId': providerId,
    'baseUrl': baseUrl,
    'modelId': modelId,
    'apiKey': apiKey,
    'timeoutSeconds': timeoutSeconds,
  };

  factory AssistantConfig.fromJson(Map<String, dynamic> json) =>
      AssistantConfig(
        providerId: (json['providerId'] as String?) ?? 'custom',
        baseUrl: (json['baseUrl'] as String?) ?? '',
        modelId: (json['modelId'] as String?) ?? '',
        apiKey: (json['apiKey'] as String?) ?? '',
        timeoutSeconds: (json['timeoutSeconds'] as int?) ?? 30,
      );
}
