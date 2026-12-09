import 'assistant_client.dart';
import 'assistant_config.dart';
import 'assistant_tools.dart';

class AgentTurnResult {
  const AgentTurnResult({required this.text});

  final String text;
}

/// 最小 Agent 执行循环。
///
/// 先把模型的结构化工具调用转成本地仓储操作，写入前交给 UI 确认，
/// 再把结果回传给模型，让模型组织成一句自然语言答复。
class AssistantAgent {
  const AssistantAgent();

  static const _systemPrompt =
      '你是 LifeLens 里的健康记录助手。用户会用中文描述想查询或修改的记录。'
      '记录分五类：饮食 food、饮水 water、体重 weight、运动 exercise、睡眠 sleep。'
      '每个模块都有 find_*_record 用来定位已有记录，add_*_record、update_*_record、delete_*_record 用来新增/修改/删除。'
      '饮食新增前先用 search_foods 找 food_id；需要用户自建食物时用 add_custom_food。'
      '运动新增前如果需要自定义运动，先用 add_custom_exercise，再在 add_exercise_record 里带上 custom_id。'
      '睡眠的时间用完整 ISO 时间（跨午夜时 bed_at 在前一天）。'
      '不要凭感觉猜 record_id，先查再改。'
      '所有写入都要等用户确认，确认通过后工具才会真正执行；'
      '工具执行成功前，不要声称“已经修改”或“已经添加”。回答要简短、口语。';

  Future<AgentTurnResult> run({
    required AssistantConfig config,
    required List<ChatMessage> messages,
    required Future<bool> Function(AgentToolAction action) confirm,
    int maxSteps = 6,
  }) async {
    final client = AssistantClient();
    final working = <ChatMessage>[
      const ChatMessage('system', _systemPrompt),
      ...messages,
    ];
    for (var step = 0; step < maxSteps; step++) {
      final reply = await client.completeWithTools(
        config,
        working,
        tools: assistantToolDefinitions(),
      );
      if (reply.toolCalls.isEmpty) {
        final text = reply.content.trim();
        return AgentTurnResult(text: text.isEmpty ? '（没有回复）' : text);
      }
      working.add(reply.toMessage());
      for (final call in reply.toolCalls) {
        final action = await buildAction(call.name, call.arguments);
        final String result;
        if (action == null) {
          result = '没有这个工具：${call.name}';
        } else if (action.requiresConfirmation) {
          final ok = await confirm(action);
          result = ok ? await executeAction(action) : '用户取消了这次操作';
        } else {
          result = await executeAction(action);
        }
        working.add(ChatMessage.tool(call.id, result));
      }
    }
    return const AgentTurnResult(text: '这次处理步骤有点多，请再简洁一点描述');
  }
}
