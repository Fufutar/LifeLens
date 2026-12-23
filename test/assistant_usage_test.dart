import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lifelens/features/assistant/assistant_client.dart';
import 'package:lifelens/features/assistant/assistant_config.dart';
import 'package:lifelens/features/assistant/lens_persona.dart';
import 'package:lifelens/features/assistant/usage_repository.dart';

void main() {
  test('completeWithTools parses usage tokens and accumulates', () async {
    final client = AssistantClient(
      client: MockClient((request) async => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '好的'},
            },
          ],
          'usage': {
            'prompt_tokens': 120,
            'completion_tokens': 45,
            'total_tokens': 165,
          },
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      )),
    );

    final reply = await client.completeWithTools(
      const AssistantConfig(
        providerId: 'deepseek',
        baseUrl: 'https://api.deepseek.com',
        modelId: 'deepseek-chat',
        apiKey: 'sk-test',
      ),
      const [ChatMessage('user', '你好')],
      tools: const [],
    );

    expect(reply.usage, isNotNull);
    expect(reply.usage!.promptTokens, 120);
    expect(reply.usage!.completionTokens, 45);
    expect(reply.usage!.totalTokens, 165);

    final sum = reply.usage! + const TokenUsage(promptTokens: 30, completionTokens: 20, totalTokens: 50);
    expect(sum.totalTokens, 215);
  });

  test('fetchDeepSeekBalance parses CNY total balance', () async {
    final client = AssistantClient(
      client: MockClient((request) async {
        expect(request.url.toString(), 'https://api.deepseek.com/user/balance');
        return http.Response(
          jsonEncode({
            'is_available': true,
            'balance_infos': [
              {'currency': 'USD', 'total_balance': '1.50'},
              {'currency': 'CNY', 'total_balance': '12.34'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final cny = await client.fetchDeepSeekBalance(
      const AssistantConfig(
        providerId: 'deepseek',
        baseUrl: 'https://api.deepseek.com',
        modelId: 'deepseek-chat',
        apiKey: 'sk-test',
      ),
    );
    expect(cny, closeTo(12.34, 0.0001));
  });

  test('estimateCostCny and evaluateBalance trigger warning below threshold', () {
    final cost = UsageRepository.estimateCostCny(
      providerId: 'deepseek',
      usage: const TokenUsage(
        promptTokens: 500000,
        completionTokens: 1000000,
        totalTokens: 1500000,
      ),
    );
    // 0.5M * 2 + 1M * 3 = 4.0 CNY
    expect(cost, closeTo(4.0, 0.0001));

    const budget = UsageBudget(budgetCny: 10.0, warnBelowCny: 5.0);
    final okStatus = UsageRepository.evaluateBalance(
      budget: budget,
      totalCostCny: 4.0,
    );
    expect(okStatus, isNotNull);
    expect(okStatus!.remainingCny, closeTo(6.0, 0.0001));
    expect(okStatus.isLow, isFalse);

    final lowStatus = UsageRepository.evaluateBalance(
      budget: budget,
      totalCostCny: 5.5,
    );
    expect(lowStatus!.remainingCny, closeTo(4.5, 0.0001));
    expect(lowStatus.isLow, isTrue);

    final remoteLow = UsageRepository.evaluateBalance(
      budget: budget.copyWith(remoteBalanceCny: 3.2),
      totalCostCny: 0,
    );
    expect(remoteLow!.isFromRemote, isTrue);
    expect(remoteLow.remainingCny, closeTo(3.2, 0.0001));
    expect(remoteLow.isLow, isTrue);
  });

  test('LensPersona defaults to Lens and round-trips json', () {
    expect(LensPersona.defaults.displayName, 'Lens');
    const custom = LensPersona(
      name: '小镜',
      tagline: '一起好好吃饭',
      presetId: 'apricot',
    );
    final restored = LensPersona.fromJson(custom.toJson());
    expect(restored.displayName, '小镜');
    expect(restored.displayTagline, '一起好好吃饭');
    expect(restored.presetId, 'apricot');
  });
}
