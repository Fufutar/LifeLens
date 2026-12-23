import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lifelens/features/assistant/assistant_agent.dart';
import 'package:lifelens/features/assistant/assistant_client.dart';
import 'package:lifelens/features/assistant/assistant_config.dart';
import 'package:lifelens/features/assistant/assistant_tools.dart';

AssistantConfig _config({String baseUrl = 'https://example.com/v1'}) =>
    AssistantConfig(
      providerId: 'custom',
      baseUrl: baseUrl,
      modelId: 'demo',
      apiKey: 'sk-test',
    );

void main() {
  test('endpoint joins OpenAI-compatible chat path', () {
    expect(
      _config(baseUrl: 'https://example.com/v1').endpoint().toString(),
      'https://example.com/v1/chat/completions',
    );
    expect(
      _config(baseUrl: 'https://api.deepseek.com/').endpoint().toString(),
      'https://api.deepseek.com/chat/completions',
    );
    expect(
      AssistantConfig.empty.endpoint().toString(),
      '',
    );
  });

  test('config json stores the fields used for file persistence', () {
    final json = _config().toJson();
    expect(json['apiKey'], 'sk-test');
    expect(json['baseUrl'], 'https://example.com/v1');
  });

  test('complete parses assistant content', () async {
    final client = AssistantClient(
      client: MockClient((request) async => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '可以'},
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      )),
    );

    final reply = await client.complete(
      _config(),
      const [ChatMessage('user', '你好')],
    );
    expect(reply, '可以');
  });

  test('complete maps 401 to a friendly api error', () async {
    final client = AssistantClient(
      client: MockClient((request) async => http.Response(
        jsonEncode({
          'error': {'message': 'Incorrect API key provided'},
        }),
        401,
        headers: {'content-type': 'application/json; charset=utf-8'},
      )),
    );

    await expectLater(
      client.complete(
        _config(),
        const [ChatMessage('user', '你好')],
      ),
      throwsA(
        isA<AssistantApiException>()
            .having((e) => e.error, 'error', AssistantApiError.http)
            .having((e) => e.statusCode, 'statusCode', 401)
            .having(
              (e) => e.message,
              'message',
              contains('Incorrect API key provided'),
            ),
      ),
    );
  });

  test('stream yields sse content deltas and stops at done', () async {
    final client = AssistantClient(
      client: MockClient((request) async => http.Response(
        'data: {"choices":[{"delta":{"content":"你好"}}]}\n\n'
        'data: {"choices":[{"delta":{"content":"，世界"}}]}\n\n'
        'data: [DONE]\n\n',
        200,
        headers: {'content-type': 'text/event-stream; charset=utf-8'},
      )),
    );

    final parts = await client
        .stream(_config(), const [ChatMessage('user', '你好')])
        .toList();
    expect(parts.join(), '你好，世界');
  });

  test('extractStreamDelta ignores non-content chunks', () {
    expect(
      extractStreamDelta('{"choices":[{"delta":{"content":"好"}}]}'),
      '好',
    );
    expect(
      extractStreamDelta('{"choices":[{"delta":{"role":"assistant"}}]}'),
      isNull,
    );
    expect(extractStreamDelta('[DONE]'), isNull);
  });

  test('tool message serializes tool_call_id', () {
    final message = const ChatMessage.tool('call_1', 'ok');
    final json = message.toJson();
    expect(json['role'], 'tool');
    expect(json['tool_call_id'], 'call_1');
    expect(json['content'], 'ok');
  });

  test('assistant tools expose the full food toolset', () {
    final names = assistantToolDefinitions()
        .map((d) => (d['function'] as Map<String, dynamic>)['name'])
        .toList();
    expect(names, containsAll([
      'search_foods',
      'find_food_record',
      'add_food_record',
      'update_food_record',
      'delete_food_record',
      'add_custom_food',
    ]));
  });

  test('assistant tools cover water weight exercise and sleep', () {
    final names = assistantToolDefinitions()
        .map((d) => (d['function'] as Map<String, dynamic>)['name'])
        .toList();
    expect(names, containsAll([
      'find_water_record',
      'add_water_record',
      'update_water_record',
      'delete_water_record',
      'find_weight_record',
      'add_weight_record',
      'update_weight_record',
      'delete_weight_record',
      'find_exercise_record',
      'add_exercise_record',
      'update_exercise_record',
      'delete_exercise_record',
      'add_custom_exercise',
      'find_sleep_record',
      'add_sleep_record',
      'update_sleep_record',
      'delete_sleep_record',
    ]));
  });

  test('search food action is read-only', () async {
    final action = await buildAction('search_foods', {'query': '牛奶'});
    expect(action, isNotNull);
    expect(action!.requiresConfirmation, isFalse);
    expect(action.description, contains('牛奶'));
  });

  test('completeWithTools parses tool calls', () async {
    final client = AssistantClient(
      client: MockClient((request) async => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': null,
                'tool_calls': [
                  {
                    'id': 'call_1',
                    'type': 'function',
                    'function': {
                      'name': 'find_food_record',
                      'arguments': '{"query":"牛奶"}',
                    },
                  },
                ],
              },
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      )),
    );

    final reply = await client.completeWithTools(
      _config(),
      const [ChatMessage('user', '刚才的牛奶改成250')],
      tools: assistantToolDefinitions(),
    );
    expect(reply.toolCalls, hasLength(1));
    expect(reply.toolCalls.first.name, 'find_food_record');
    expect(reply.toolCalls.first.arguments['query'], '牛奶');
  });

  test('assistant tools cover stats, goals, profile, and meal templates', () {
    final names = assistantToolDefinitions()
        .map((d) => (d['function'] as Map<String, dynamic>)['name'])
        .toList();
    expect(names, containsAll([
      'list_meal_templates',
      'apply_meal_template',
      'get_daily_summary',
      'get_date_range_stats',
      'get_goal',
      'set_goal',
      'get_profile',
      'update_profile',
    ]));
  });

  test('provider presets use verified default model IDs', () {
    expect(providerById('deepseek').defaultModel, 'deepseek-chat');
    expect(providerById('kimi').defaultModel, 'moonshot-v1-8k');
    expect(providerById('qwen').defaultModel, 'qwen-plus');
  });

  test('system prompt injects current local date, weekday, and time', () {
    final prompt = AssistantAgent.buildSystemPrompt(
      DateTime(2026, 12, 9, 14, 5),
    );
    expect(prompt, contains('2026-12-09'));
    expect(prompt, contains('周三'));
    expect(prompt, contains('14:05'));
  });

  test('agent batches confirmations, preserves tool_call_id order, and reports didMutate', () async {
    var turn = 0;
    List<dynamic>? secondRequestMessages;
    final client = AssistantClient(
      client: MockClient((request) async {
        turn++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (turn == 1) {
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': '',
                    'tool_calls': [
                      {
                        'id': 'call_read',
                        'type': 'function',
                        'function': {
                          'name': 'get_goal',
                          'arguments': '{}',
                        },
                      },
                      {
                        'id': 'call_w1',
                        'type': 'function',
                        'function': {
                          'name': 'add_water_record',
                          'arguments': '{"amount_ml":300}',
                        },
                      },
                      {
                        'id': 'call_w2',
                        'type': 'function',
                        'function': {
                          'name': 'set_goal',
                          'arguments': '{"water_ml":2200}',
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        secondRequestMessages = body['messages'] as List<dynamic>;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '已记下 300ml 饮水，目标未修改。'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    var confirmCalls = 0;
    final statuses = <String>[];
    final agent = AssistantAgent(
      client: client,
      actionBuilder: (name, args) async => switch (name) {
        'get_goal' => AgentToolAction(
            name: name,
            args: args,
            description: '查看健康目标',
          ),
        'add_water_record' => AgentToolAction(
            name: name,
            args: args,
            description: '新增饮水 300ml',
            requiresConfirmation: true,
          ),
        'set_goal' => AgentToolAction(
            name: name,
            args: args,
            description: '更新健康目标：每日饮水 → 2200 ml',
            requiresConfirmation: true,
          ),
        _ => null,
      },
      actionExecutor: (action) async => jsonEncode({'ok': true, 'name': action.name}),
    );

    final result = await agent.run(
      config: _config(),
      messages: const [ChatMessage('user', '喝了300ml水，顺便把饮水目标改2200')],
      confirmBatch: (actions) async {
        confirmCalls++;
        expect(actions.map((a) => a.name).toList(), [
          'add_water_record',
          'set_goal',
        ]);
        // 只勾选第一项，取消第二项
        return [true, false];
      },
      onStatus: statuses.add,
      now: DateTime(2026, 12, 9, 14, 30),
    );

    expect(confirmCalls, 1);
    expect(result.didMutate, isTrue);
    expect(result.executedActions, ['新增饮水 300ml']);
    expect(statuses, isNotEmpty);

    // 验证回填给模型的 tool 消息按原 call_id 顺序排列
    final toolMsgs = secondRequestMessages!
        .whereType<Map<String, dynamic>>()
        .where((m) => m['role'] == 'tool')
        .toList();
    expect(toolMsgs.map((m) => m['tool_call_id']).toList(), [
      'call_read',
      'call_w1',
      'call_w2',
    ]);
    expect(toolMsgs[2]['content'], contains('取消'));
  });
}
