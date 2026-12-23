import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/assistant/assistant_agent.dart';
import 'package:lifelens/features/assistant/assistant_client.dart';
import 'package:lifelens/features/assistant/assistant_tools.dart';
import 'package:lifelens/features/assistant/context_builder.dart';
import 'package:lifelens/features/assistant/memory_repository.dart';
import 'package:lifelens/features/profile/goal_repository.dart';
import 'package:lifelens/features/profile/profile_repository.dart';

void main() {
  group('formatContextBlock', () {
    test('空档案、空目标和空记忆生成空上下文', () {
      expect(
        AssistantContextBuilder.formatContextBlock(
          profile: Profile.empty,
          goals: Goals.empty,
          memories: const [],
          currentYear: 2026,
        ),
        isEmpty,
      );
    });

    test('整理档案、目标和四类记忆，保留同类记忆并省略空项', () {
      MemoryItem memory(int id, MemoryCategory category, String content) =>
          MemoryItem(
            id: id,
            category: category,
            content: content,
            source: 'chat',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          );

      final block = AssistantContextBuilder.formatContextBlock(
        profile: const Profile(
          sex: Sex.female,
          birthYear: 1996,
          heightMm: 1685,
          activity: ActivityLevel.light,
          dietNote: ' 少盐\n少油 ',
        ),
        goals: const Goals(type: GoalType.lose, targetWeightG: 62500),
        memories: [
          memory(1, MemoryCategory.habit, '每天步行'),
          memory(2, MemoryCategory.preference, '不吃鸡胸肉'),
          memory(3, MemoryCategory.healthNote, '对虾过敏'),
          memory(4, MemoryCategory.goalContext, '准备徒步'),
          memory(5, MemoryCategory.preference, '喜欢豆腐'),
          memory(6, MemoryCategory.habit, '  '),
        ],
        currentYear: 2026,
      );

      expect(block, contains('个人档案：性别：女；年龄约 30 岁；身高 168.5 cm'));
      expect(block, contains('活动水平：轻度；饮食备注：少盐 少油'));
      expect(block, contains('健康目标：方向：减重；目标体重 62.5 kg'));
      expect(block, isNot(contains('每日饮水')));
      expect(block, contains('- 饮食偏好：不吃鸡胸肉；喜欢豆腐'));
      expect(block, contains('- 生活习惯：每天步行\n'));
      expect(block, contains('- 健康备注：对虾过敏'));
      expect(block, contains('- 目标背景：准备徒步'));
    });

    test('系统提示词注入上下文并要求确认长期记忆', () {
      final now = DateTime(2026);
      final prompt = AssistantAgent.buildSystemPrompt(
        now,
        contextBlock: '饮食备注：少盐',
      );
      expect(prompt, contains('饮食备注：少盐'));
      expect(prompt, contains('propose_memory'));
      expect(prompt, contains('临时闲聊'));
      expect(
        AssistantAgent.buildSystemPrompt(now, contextBlock: ' \n '),
        AssistantAgent.buildSystemPrompt(now),
      );
    });
  });

  group('trimHistory', () {
    test('过滤空消息后保留最近有效消息的顺序', () {
      const messages = [
        ChatMessage('user', '较早问题'),
        ChatMessage('assistant', '   '),
        ChatMessage('user', '最近问题'),
        ChatMessage('assistant', '最近回答'),
        ChatMessage('user', '\n'),
      ];
      expect(AssistantContextBuilder.trimHistory(messages, maxMessages: 2), [
        messages[2],
        messages[3],
      ]);
      expect(
        AssistantContextBuilder.trimHistory(messages, maxMessages: 0),
        isEmpty,
      );
      expect(AssistantContextBuilder.trimHistory(messages), [
        messages[0],
        messages[2],
        messages[3],
      ]);
    });

    test('默认保留最近 16 条', () {
      final messages = List.generate(20, (i) => ChatMessage('user', '$i'));
      expect(AssistantContextBuilder.trimHistory(messages), messages.skip(4));
    });
  });

  test('MemoryCategory.fromDb 支持数据库值和中文标签', () {
    for (final category in MemoryCategory.values) {
      expect(MemoryCategory.fromDb(category.dbValue), category);
      expect(MemoryCategory.fromDb(category.label), category);
    }
    expect(MemoryCategory.fromDb('health_note'), MemoryCategory.healthNote);
    expect(MemoryCategory.fromDb('unknown'), isNull);
    expect(MemoryCategory.fromDb(null), isNull);
  });

  test('共 35 个工具，四个长期记忆工具定义包含所需字段', () {
    final definitions = assistantToolDefinitions();
    final functions = {
      for (final definition in definitions)
        (definition['function'] as Map)['name']:
            (definition['function'] as Map)['parameters'] as Map,
    };
    expect(definitions, hasLength(35));
    expect(functions, hasLength(35));
    expect(functions['list_memories']!['required'], isNull);
    expect(functions['propose_memory']!['required'], ['category', 'content']);
    expect(functions['update_memory']!['required'], ['memory_id', 'content']);
    expect(functions['delete_memory']!['required'], ['memory_id']);
    expect(functions['list_memories']!['properties']['category']['enum'], [
      'preference',
      'habit',
      'health_note',
      'goal_context',
    ]);
    expect(functions['update_memory']!['properties'], contains('category'));
    final contentSchema = functions['propose_memory']!['properties']['content'];
    expect(contentSchema['minLength'], 1);
    expect(contentSchema['maxLength'], 120);
  });

  test('查询无需确认，有效记忆提议生成确认文案', () async {
    final list = await buildAction('list_memories', {'category': 'habit'});
    expect(list!.requiresConfirmation, isFalse);
    final proposal = await buildAction('propose_memory', {
      'category': 'preference',
      'content': '  不吃鸡胸肉  ',
    });
    expect(proposal!.requiresConfirmation, isTrue);
    expect(proposal.description, '记住饮食偏好：“不吃鸡胸肉”');

    final boundary = await buildAction('propose_memory', {
      'category': 'habit',
      'content': '🍎' * MemoryLimits.maxContentLength,
    });
    expect(boundary!.requiresConfirmation, isTrue);
  });

  test('无效记忆提议不弹确认，执行返回参数错误', () async {
    final invalid = <Map<String, dynamic>>[
      {'content': '每天步行'},
      {'category': 'unknown', 'content': '每天步行'},
      {'category': 'habit'},
      {'category': 'habit', 'content': ' \n '},
      {'category': 'habit', 'content': 42},
      {
        'category': 'habit',
        'content': '字' * (MemoryLimits.maxContentLength + 1),
      },
    ];
    for (final args in invalid) {
      final action = await buildAction('propose_memory', args);
      expect(action!.requiresConfirmation, isFalse);
      final result = jsonDecode(await executeAction(action)) as Map;
      expect(result['ok'], isFalse);
      expect(result['error'], contains('记忆'));
    }
  });
}
