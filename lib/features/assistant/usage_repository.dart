import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../data/app_database.dart';
import 'assistant_client.dart';

class UsageBudget {
  const UsageBudget({
    this.budgetCny,
    this.warnBelowCny = 5.0,
    this.inputPricePerMillion,
    this.outputPricePerMillion,
    this.remoteBalanceCny,
    this.remoteBalanceAt,
  });

  final double? budgetCny;
  final double warnBelowCny;
  final double? inputPricePerMillion;
  final double? outputPricePerMillion;
  final double? remoteBalanceCny;
  final DateTime? remoteBalanceAt;

  static const _unchanged = Object();

  factory UsageBudget.fromJson(Map<String, dynamic> json) => UsageBudget(
    budgetCny: (json['budgetCny'] as num?)?.toDouble(),
    warnBelowCny: (json['warnBelowCny'] as num?)?.toDouble() ?? 5.0,
    inputPricePerMillion: (json['inputPricePerMillion'] as num?)?.toDouble(),
    outputPricePerMillion: (json['outputPricePerMillion'] as num?)?.toDouble(),
    remoteBalanceCny: (json['remoteBalanceCny'] as num?)?.toDouble(),
    remoteBalanceAt: DateTime.tryParse(json['remoteBalanceAt'] as String? ?? ''),
  );

  Map<String, dynamic> toJson() => {
    'budgetCny': budgetCny,
    'warnBelowCny': warnBelowCny,
    'inputPricePerMillion': inputPricePerMillion,
    'outputPricePerMillion': outputPricePerMillion,
    'remoteBalanceCny': remoteBalanceCny,
    'remoteBalanceAt': remoteBalanceAt?.toIso8601String(),
  };

  UsageBudget copyWith({
    Object? budgetCny = _unchanged,
    double? warnBelowCny,
    Object? inputPricePerMillion = _unchanged,
    Object? outputPricePerMillion = _unchanged,
    Object? remoteBalanceCny = _unchanged,
    Object? remoteBalanceAt = _unchanged,
  }) => UsageBudget(
    budgetCny: identical(budgetCny, _unchanged)
        ? this.budgetCny
        : (budgetCny as num?)?.toDouble(),
    warnBelowCny: warnBelowCny ?? this.warnBelowCny,
    inputPricePerMillion: identical(inputPricePerMillion, _unchanged)
        ? this.inputPricePerMillion
        : (inputPricePerMillion as num?)?.toDouble(),
    outputPricePerMillion: identical(outputPricePerMillion, _unchanged)
        ? this.outputPricePerMillion
        : (outputPricePerMillion as num?)?.toDouble(),
    remoteBalanceCny: identical(remoteBalanceCny, _unchanged)
        ? this.remoteBalanceCny
        : (remoteBalanceCny as num?)?.toDouble(),
    remoteBalanceAt: identical(remoteBalanceAt, _unchanged)
        ? this.remoteBalanceAt
        : remoteBalanceAt as DateTime?,
  );
}

class UsageSummary {
  const UsageSummary({
    required this.todayTokens,
    required this.todayCostCny,
    required this.weekTokens,
    required this.weekCostCny,
    required this.totalTokens,
    required this.totalCostCny,
    required this.requestCount,
  });

  final int todayTokens;
  final double todayCostCny;
  final int weekTokens;
  final double weekCostCny;
  final int totalTokens;
  final double totalCostCny;
  final int requestCount;
}

class UsageLogEntry {
  const UsageLogEntry({
    required this.id,
    required this.providerId,
    required this.modelId,
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    required this.estimatedCostCny,
    required this.createdAt,
  });

  final int id;
  final String providerId;
  final String modelId;
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final double estimatedCostCny;
  final DateTime createdAt;
}

class BalanceStatus {
  const BalanceStatus({
    required this.remainingCny,
    required this.warnBelowCny,
    required this.isLow,
    required this.isFromRemote,
    this.remoteAt,
  });

  final double remainingCny;
  final double warnBelowCny;
  final bool isLow;
  final bool isFromRemote;
  final DateTime? remoteAt;
}

class UsageRepository {
  const UsageRepository();

  static const _budgetKey = 'ai_usage_budget_v1';
  static const _logsTable = 'ai_usage_logs';

  static ({double input, double output}) defaultPricesPerMillion(
    String providerId,
  ) => switch (providerId) {
    'deepseek' => (input: 2.0, output: 3.0),
    'kimi' => (input: 2.0, output: 10.0),
    'qwen' => (input: 0.8, output: 2.0),
    _ => (input: 2.0, output: 6.0),
  };

  static double estimateCostCny({
    required String providerId,
    required TokenUsage usage,
    UsageBudget? budget,
  }) {
    final defaults = defaultPricesPerMillion(providerId);
    final input = budget?.inputPricePerMillion ?? defaults.input;
    final output = budget?.outputPricePerMillion ?? defaults.output;
    return (usage.promptTokens * input + usage.completionTokens * output) /
        1000000;
  }

  static BalanceStatus? evaluateBalance({
    required UsageBudget budget,
    required double totalCostCny,
  }) {
    final remote = budget.remoteBalanceCny;
    final localBudget = budget.budgetCny;
    final remaining =
        remote ?? (localBudget == null ? null : localBudget - totalCostCny);
    if (remaining == null) return null;
    return BalanceStatus(
      remainingCny: remaining,
      warnBelowCny: budget.warnBelowCny,
      isLow: remaining <= budget.warnBelowCny,
      isFromRemote: remote != null,
      remoteAt: remote == null ? null : budget.remoteBalanceAt,
    );
  }

  Future<UsageBudget> loadBudget() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'kv',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [_budgetKey],
      limit: 1,
    );
    if (rows.isEmpty) return const UsageBudget();
    try {
      final decoded = jsonDecode(rows.single['value'] as String);
      if (decoded is Map<String, dynamic>) return UsageBudget.fromJson(decoded);
    } on FormatException {
      return const UsageBudget();
    } on TypeError {
      return const UsageBudget();
    }
    return const UsageBudget();
  }

  Future<void> saveBudget(UsageBudget budget) async {
    final db = await AppDatabase.instance.database;
    await db.insert('kv', {
      'key': _budgetKey,
      'value': jsonEncode(budget.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> record({
    required String providerId,
    required String modelId,
    required TokenUsage usage,
  }) async {
    if (!usage.hasData) return;
    final db = await AppDatabase.instance.database;
    final budget = await loadBudget();
    await db.insert(_logsTable, {
      'provider_id': providerId,
      'model_id': modelId,
      'prompt_tokens': usage.promptTokens,
      'completion_tokens': usage.completionTokens,
      'total_tokens': usage.totalTokens,
      'estimated_cost_cny': estimateCostCny(
        providerId: providerId,
        usage: usage,
        budget: budget,
      ),
      'created_at_ms': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<UsageSummary> summary({DateTime? now}) async {
    final day = (now ?? DateTime.now()).toLocal();
    final todayStart = DateTime(day.year, day.month, day.day);
    final weekStart = DateTime(day.year, day.month, day.day - 6);
    final tomorrowStart = DateTime(day.year, day.month, day.day + 1);
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN created_at_ms >= ?1 AND created_at_ms < ?3
          THEN total_tokens END), 0) AS today_tokens,
        COALESCE(SUM(CASE WHEN created_at_ms >= ?1 AND created_at_ms < ?3
          THEN estimated_cost_cny END), 0) AS today_cost,
        COALESCE(SUM(CASE WHEN created_at_ms >= ?2 AND created_at_ms < ?3
          THEN total_tokens END), 0) AS week_tokens,
        COALESCE(SUM(CASE WHEN created_at_ms >= ?2 AND created_at_ms < ?3
          THEN estimated_cost_cny END), 0) AS week_cost,
        COALESCE(SUM(total_tokens), 0) AS total_tokens,
        COALESCE(SUM(estimated_cost_cny), 0) AS total_cost,
        COUNT(*) AS request_count
      FROM $_logsTable
    ''', [
      todayStart.millisecondsSinceEpoch,
      weekStart.millisecondsSinceEpoch,
      tomorrowStart.millisecondsSinceEpoch,
    ]);
    final row = rows.single;
    return UsageSummary(
      todayTokens: row['today_tokens'] as int,
      todayCostCny: (row['today_cost'] as num).toDouble(),
      weekTokens: row['week_tokens'] as int,
      weekCostCny: (row['week_cost'] as num).toDouble(),
      totalTokens: row['total_tokens'] as int,
      totalCostCny: (row['total_cost'] as num).toDouble(),
      requestCount: row['request_count'] as int,
    );
  }

  Future<List<UsageLogEntry>> recentLogs({int limit = 30}) async {
    if (limit <= 0) return const [];
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      _logsTable,
      orderBy: 'created_at_ms DESC, id DESC',
      limit: limit,
    );
    return [
      for (final row in rows)
        UsageLogEntry(
          id: row['id'] as int,
          providerId: row['provider_id'] as String,
          modelId: row['model_id'] as String,
          promptTokens: row['prompt_tokens'] as int,
          completionTokens: row['completion_tokens'] as int,
          totalTokens: row['total_tokens'] as int,
          estimatedCostCny: (row['estimated_cost_cny'] as num).toDouble(),
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            row['created_at_ms'] as int,
          ),
        ),
    ];
  }

  Future<void> clearLogs() async {
    final db = await AppDatabase.instance.database;
    await db.delete(_logsTable);
  }
}
