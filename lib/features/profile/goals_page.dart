import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../food/food_widgets.dart';
import '../weight/weight_repository.dart';
import 'edit_sheets.dart';
import 'goal_repository.dart';
import 'profile_repository.dart';

class GoalsPage extends StatefulWidget {
  const GoalsPage({
    super.key,
    required this.onChanged,
    this.onAskAssistant,
  });

  final VoidCallback onChanged;
  final VoidCallback? onAskAssistant;

  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  final _repository = const GoalRepository();
  Goals _goals = Goals.empty;
  Profile _profile = Profile.empty;
  WeightRecord? _latestWeight;
  List<GoalChange> _history = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final goals = await _repository.load();
    final profile = await const ProfileRepository().load();
    final weights = await const WeightRepository().recent(limit: 1);
    final history = await _repository.history();
    if (mounted) {
      setState(() {
        _goals = goals;
        _profile = profile;
        _latestWeight = weights.firstOrNull;
        _history = history;
        _loading = false;
      });
    }
  }

  Future<void> _save(Goals next) async {
    try {
      await _repository.save(next);
      await _load();
      widget.onChanged();
    } catch (_) {
      if (mounted) showLLToast(context, '保存失败，请重试');
    }
  }

  Future<void> _editType() async {
    final r = await pickChoice<GoalType>(
      context,
      title: '你现在的目标',
      current: _goals.type,
      clearLabel: '暂不设置',
      choices: [for (final t in GoalType.values) Choice(t, t.label, t.detail)],
    );
    if (r != null) {
      await _save(_goals.copyWith(type: r.value));
    }
  }

  Future<void> _editWeight() async {
    final latest = _latestWeight;
    final r = await pickNumber(
      context,
      title: '目标体重',
      unit: 'kg',
      decimal: true,
      hint: latest == null ? '例如 65' : latest.label,
      note: latest == null ? null : '最近一次记录 ${latest.label} kg',
      current: _goals.targetWeightG == null
          ? null
          : _goals.targetWeightG! / 1000,
      validate: (v) => v < 20 || v > 500 ? '请输入 20–500 千克' : null,
    );
    if (r != null) {
      await _save(
        _goals.copyWith(
          targetWeightG:
              r.value == null ? null : (r.value! * 10).round() * 100,
        ),
      );
    }
  }

  Future<void> _editWater() async {
    final r = await pickNumber(
      context,
      title: '每天饮水目标',
      unit: 'ml',
      hint: '$fallbackWaterGoalMl',
      note: '不确定的话，大多数成年人 1500–2500 ml 比较常见。',
      presets: const [1500, 2000, 2500, 3000],
      current: _goals.waterMl,
      validate: (v) => v < GoalLimits.minWaterMl || v > GoalLimits.maxWaterMl
          ? '请输入 500–5000 毫升'
          : null,
    );
    if (r != null) {
      await _save(_goals.copyWith(waterMl: r.value?.toInt()));
    }
  }

  Future<void> _editKcal() async {
    final derived = _goals.macroDerivedKcal;
    final r = await pickNumber(
      context,
      title: '每日热量目标',
      unit: 'kcal',
      hint: derived != null ? '$derived' : '1800',
      note: derived != null
          ? '按当前碳蛋脂换算约为 $derived kcal（碳水×4 + 蛋白×4 + 脂肪×9）。'
          : '可自定义每日大卡目标，也可填好碳蛋脂后自动换算。',
      presets: const [1500, 1800, 2000, 2200],
      current: _goals.kcal,
      validate: (v) => v < GoalLimits.minKcal || v > GoalLimits.maxKcal
          ? '请输入 ${GoalLimits.minKcal}–${GoalLimits.maxKcal} kcal'
          : null,
    );
    if (r != null) {
      await _save(_goals.copyWith(kcal: r.value?.toInt()));
    }
  }

  Future<void> _editCarbs() async {
    final r = await pickNumber(
      context,
      title: '每日碳水目标',
      unit: 'g',
      hint: '180',
      note: '每克碳水约提供 4 kcal 热量。',
      presets: const [100, 150, 200, 250],
      current: _goals.carbsG,
      validate: (v) => v < GoalLimits.minCarbsG || v > GoalLimits.maxCarbsG
          ? '请输入 ${GoalLimits.minCarbsG}–${GoalLimits.maxCarbsG} g'
          : null,
    );
    if (r != null) {
      await _save(_goals.copyWith(carbsG: r.value?.toInt()));
    }
  }

  Future<void> _editProtein() async {
    final r = await pickNumber(
      context,
      title: '每日蛋白质目标',
      unit: 'g',
      hint: '120',
      note: '每克蛋白质约提供 4 kcal 热量。',
      presets: const [80, 100, 120, 150],
      current: _goals.proteinG,
      validate: (v) => v < GoalLimits.minProteinG || v > GoalLimits.maxProteinG
          ? '请输入 ${GoalLimits.minProteinG}–${GoalLimits.maxProteinG} g'
          : null,
    );
    if (r != null) {
      await _save(_goals.copyWith(proteinG: r.value?.toInt()));
    }
  }

  Future<void> _editFat() async {
    final r = await pickNumber(
      context,
      title: '每日脂肪目标',
      unit: 'g',
      hint: '55',
      note: '每克脂肪约提供 9 kcal 热量。',
      presets: const [40, 50, 60, 70],
      current: _goals.fatG,
      validate: (v) => v < GoalLimits.minFatG || v > GoalLimits.maxFatG
          ? '请输入 ${GoalLimits.minFatG}–${GoalLimits.maxFatG} g'
          : null,
    );
    if (r != null) {
      await _save(_goals.copyWith(fatG: r.value?.toInt()));
    }
  }

  Future<void> _syncKcalFromMacros() async {
    final derived = _goals.macroDerivedKcal;
    if (derived == null) return;
    if (derived < GoalLimits.minKcal || derived > GoalLimits.maxKcal) {
      showLLToast(context, '换算结果 $derived kcal 超出常规范围（800–6000）');
      return;
    }
    await _save(_goals.copyWith(kcal: derived));
    if (mounted) showLLToast(context, '已同步热量目标为 $derived kcal');
  }

  Future<void> _openPlanEditor() async {
    final edited = await Navigator.of(context).push<DietPlan>(
      MaterialPageRoute<DietPlan>(
        builder: (_) => _DietPlanEditorPage(
          initialPlan: _goals.dietPlan,
          baseGoals: _goals,
        ),
      ),
    );
    if (edited != null) {
      await _save(_goals.copyWith(dietPlan: edited));
      if (mounted) showLLToast(context, '已保存计划「${edited.name}」');
    }
  }

  Future<void> _clearPlan() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('停用当前饮食计划？'),
        content: const Text('停用后将回到上方的每日基础热量与碳蛋脂目标，不会删除历史饮食记录。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('停用'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _save(_goals.copyWith(dietPlan: null));
      if (mounted) showLLToast(context, '已停用阶段计划');
    }
  }

  /// 目标和数据对不上时给一句提醒。只提醒，不阻止保存。
  String? _weightHint() {
    final target = _goals.targetWeightG;
    final latest = _latestWeight;
    if (target == null) return null;
    final targetBmi = bmi(target, _profile.heightMm);
    if (targetBmi != null && targetBmi < 18.5) {
      return '按你的身高，这个体重偏低。可以考虑把目标定得保守一点。';
    }
    if (latest == null) return '还没有体重记录，记一次后能看到离目标还有多远。';
    final diff = latest.grams - target;
    if (_goals.type == GoalType.lose && diff <= 0) {
      return '目标体重不低于现在的体重，和“减重”不太一致。';
    }
    if (_goals.type == GoalType.gain && diff > 0) {
      return '目标体重低于现在的体重，和“增肌”不太一致。';
    }
    if (diff == 0) return '已经在目标体重上。';
    final kg = WeightRepository.formatGrams(diff.abs());
    return diff > 0 ? '离目标还差 $kg kg。' : '比目标轻 $kg kg。';
  }

  String _macroShare(int? grams, int kcalPerG) {
    final total = _goals.macroDerivedKcal;
    if (grams == null || total == null || total <= 0) return '';
    final pct = (grams * kcalPerG / total * 100).round();
    return '（占 $pct%）';
  }

  @override
  Widget build(BuildContext context) {
    final g = _goals;
    final hint = _weightHint();
    final derived = g.macroDerivedKcal;
    final plan = g.dietPlan;
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('健康目标与方案')),
      body: _loading
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 32),
              children: [
                const SectionHeader('每日营养目标'),
                if (g.carbsG != null || g.proteinG != null || g.fatG != null) ...[
                  _MacroTargetBanner(goals: g),
                  const SizedBox(height: 12),
                ],
                SettingGroup(
                  children: [
                    SettingRow(
                      label: '每日热量',
                      value: g.kcal != null
                          ? '${g.kcal} kcal'
                          : (derived != null ? '按碳蛋脂约 $derived kcal' : '未设置'),
                      placeholder: g.kcal == null,
                      onTap: _editKcal,
                    ),
                    SettingRow(
                      label: '碳水化合物',
                      value: g.carbsG == null
                          ? '未设置'
                          : '${g.carbsG} g${_macroShare(g.carbsG, 4)}',
                      placeholder: g.carbsG == null,
                      onTap: _editCarbs,
                    ),
                    SettingRow(
                      label: '蛋白质',
                      value: g.proteinG == null
                          ? '未设置'
                          : '${g.proteinG} g${_macroShare(g.proteinG, 4)}',
                      placeholder: g.proteinG == null,
                      onTap: _editProtein,
                    ),
                    SettingRow(
                      label: '脂肪',
                      value: g.fatG == null
                          ? '未设置'
                          : '${g.fatG} g${_macroShare(g.fatG, 9)}',
                      placeholder: g.fatG == null,
                      onTap: _editFat,
                    ),
                  ],
                ),
                if (derived != null && derived != g.kcal) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _syncKcalFromMacros,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: Text('按当前碳蛋脂同步热量为 $derived kcal'),
                      style: TextButton.styleFrom(
                        foregroundColor: LL.brand,
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                SectionHeader(
                  '阶段饮食计划',
                  action: plan == null ? '设置计划' : '编辑计划',
                  onAction: _openPlanEditor,
                ),
                if (plan == null)
                  _EmptyPlanCard(
                    onCreate: _openPlanEditor,
                    onAskAi: widget.onAskAssistant == null
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            widget.onAskAssistant!();
                          },
                  )
                else
                  _ActivePlanCard(
                    plan: plan,
                    now: now,
                    onEdit: _openPlanEditor,
                    onClear: _clearPlan,
                  ),
                const SizedBox(height: 24),
                const SectionHeader('基础目标'),
                SettingGroup(
                  children: [
                    SettingRow(
                      label: '方向',
                      value: g.type?.label ?? '未设置',
                      placeholder: g.type == null,
                      onTap: _editType,
                    ),
                    SettingRow(
                      label: '目标体重',
                      value: g.targetWeightG == null
                          ? '未设置'
                          : '${WeightRepository.formatGrams(g.targetWeightG!)} kg',
                      placeholder: g.targetWeightG == null,
                      onTap: _editWeight,
                    ),
                    SettingRow(
                      label: '每天饮水',
                      value: g.waterIsDefault
                          ? '默认 $fallbackWaterGoalMl ml'
                          : '${g.waterMl} ml',
                      placeholder: g.waterIsDefault,
                      onTap: _editWater,
                    ),
                  ],
                ),
                if (hint != null) ...[
                  const SizedBox(height: 10),
                  Text(hint, style: LL.caption),
                ],
                const SizedBox(height: 26),
                const SectionHeader('修改历史'),
                if (_history.isEmpty)
                  const Text('还没有改过目标。', style: LL.caption)
                else
                  LLCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < _history.length; i++) ...[
                          if (i > 0) const Divider(height: 1, color: LL.line),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    GoalRepository.describe(_history[i]),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: LL.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${relativeDay(_history[i].at)} ${hhmm(_history[i].at)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: LL.inkFaint,
                                  ),
                                ),
                              ],
                            ),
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

class _MacroTargetBanner extends StatelessWidget {
  const _MacroTargetBanner({required this.goals});

  final Goals goals;

  @override
  Widget build(BuildContext context) {
    final c = (goals.carbsG ?? 0).toDouble();
    final p = (goals.proteinG ?? 0).toDouble();
    final f = (goals.fatG ?? 0).toDouble();
    final totalKcal = c * 4 + p * 4 + f * 9;
    final kcalDisplay = goals.kcal ?? (totalKcal > 0 ? totalKcal.round() : null);

    return LLCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                kcalDisplay == null ? '碳蛋脂配比预览' : '$kcalDisplay kcal / 天',
                style: LL.number(20),
              ),
              const Spacer(),
              const Text('4 · 4 · 9 kcal/g', style: LL.caption),
            ],
          ),
          const SizedBox(height: 10),
          if (totalKcal > 0)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Row(
                  children: [
                    if (c > 0)
                      Expanded(
                        flex: (c * 4 / totalKcal * 1000).round().clamp(1, 1000),
                        child: const ColoredBox(color: MacroBar.carbsColor),
                      ),
                    if (p > 0)
                      Expanded(
                        flex: (p * 4 / totalKcal * 1000).round().clamp(1, 1000),
                        child: const ColoredBox(color: MacroBar.proteinColor),
                      ),
                    if (f > 0)
                      Expanded(
                        flex: (f * 9 / totalKcal * 1000).round().clamp(1, 1000),
                        child: const ColoredBox(color: MacroBar.fatColor),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _LegendDot(
                color: MacroBar.carbsColor,
                label: '碳水 ${goals.carbsG ?? '—'} g',
              ),
              _LegendDot(
                color: MacroBar.proteinColor,
                label: '蛋白 ${goals.proteinG ?? '—'} g',
              ),
              _LegendDot(
                color: MacroBar.fatColor,
                label: '脂肪 ${goals.fatG ?? '—'} g',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 12, color: LL.inkSoft)),
    ],
  );
}

class _EmptyPlanCard extends StatelessWidget {
  const _EmptyPlanCard({required this.onCreate, this.onAskAi});

  final VoidCallback onCreate;
  final VoidCallback? onAskAi;

  @override
  Widget build(BuildContext context) => LLCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '暂未启用阶段计划',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: LL.ink,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '可自定义多阶段热量与碳蛋脂变化（例如碳水渐降、减脂分期），开启后首页会自动按今天所处阶段展示目标；也可以直接在助手页让 Lens 帮你制定。',
          style: LL.caption,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                label: const Text('设置计划'),
              ),
            ),
            if (onAskAi != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onAskAi,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: const Text('让 Lens 制定'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: LL.brand,
                    side: const BorderSide(color: LL.brand),
                    minimumSize: const Size(64, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

class _ActivePlanCard extends StatelessWidget {
  const _ActivePlanCard({
    required this.plan,
    required this.now,
    required this.onEdit,
    required this.onClear,
  });

  final DietPlan plan;
  final DateTime now;
  final VoidCallback onEdit;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final active = plan.phaseFor(now);
    final upcoming = plan.isUpcomingOn(now);
    final completed = plan.isCompletedOn(now);

    final statusText = active != null
        ? '进行中 · 第 ${active.dayInPlan}/${active.totalDays} 天'
        : upcoming
        ? '将于 ${plan.startDate} 开始'
        : completed
        ? '已完成（${plan.totalDays} 天）'
        : '共 ${plan.totalDays} 天';

    final statusBg = active != null ? LL.brandSoft : LL.surfaceMuted;
    final statusFg = active != null ? LL.brand : LL.inkSoft;

    var cursor = 1;
    return LLCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: LL.ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: statusFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '起始日期 ${plan.startDate}${plan.note == null ? '' : ' · ${plan.note}'}',
            style: LL.caption,
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < plan.phases.length; i++) ...[
            Builder(
              builder: (_) {
                final p = plan.phases[i];
                final startDay = cursor;
                final endDay = cursor + p.days - 1;
                cursor = endDay + 1;
                final isCurrent = active?.phaseIndex == i;
                final dayRange = startDay == endDay
                    ? '第 $startDay 天'
                    : '第 $startDay–$endDay 天';
                final k = p.resolvedKcal;
                return Container(
                  margin: EdgeInsets.only(
                    bottom: i == plan.phases.length - 1 ? 0 : 8,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isCurrent ? LL.brandSoft : LL.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: isCurrent
                        ? Border.all(color: LL.brand, width: 1.2)
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            p.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: isCurrent ? LL.brand : LL.ink,
                            ),
                          ),
                          if (isCurrent) ...[
                            const SizedBox(width: 6),
                            const Text(
                              '当前阶段',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: LL.brand,
                              ),
                            ),
                          ],
                          const Spacer(),
                          Text(
                            '$dayRange（${p.days}天）',
                            style: const TextStyle(
                              fontSize: 12,
                              color: LL.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (k != null) '$k kcal',
                          if (p.carbsG != null) '碳水 ${p.carbsG}g',
                          if (p.proteinG != null) '蛋白 ${p.proteinG}g',
                          if (p.fatG != null) '脂肪 ${p.fatG}g',
                        ].join(' · '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: LL.inkSoft,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('调整阶段'),
                style: TextButton.styleFrom(foregroundColor: LL.brand),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.stop_circle_outlined, size: 17),
                label: const Text('停用计划'),
                style: TextButton.styleFrom(foregroundColor: LL.inkSoft),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PhaseDraft {
  _PhaseDraft({
    String title = '',
    String days = '3',
    String kcal = '',
    String carbs = '',
    String protein = '',
    String fat = '',
  }) : titleCtrl = TextEditingController(text: title),
       daysCtrl = TextEditingController(text: days),
       kcalCtrl = TextEditingController(text: kcal),
       carbsCtrl = TextEditingController(text: carbs),
       proteinCtrl = TextEditingController(text: protein),
       fatCtrl = TextEditingController(text: fat);

  final TextEditingController titleCtrl;
  final TextEditingController daysCtrl;
  final TextEditingController kcalCtrl;
  final TextEditingController carbsCtrl;
  final TextEditingController proteinCtrl;
  final TextEditingController fatCtrl;

  void dispose() {
    titleCtrl.dispose();
    daysCtrl.dispose();
    kcalCtrl.dispose();
    carbsCtrl.dispose();
    proteinCtrl.dispose();
    fatCtrl.dispose();
  }
}

class _DietPlanEditorPage extends StatefulWidget {
  const _DietPlanEditorPage({
    this.initialPlan,
    required this.baseGoals,
  });

  final DietPlan? initialPlan;
  final Goals baseGoals;

  @override
  State<_DietPlanEditorPage> createState() => _DietPlanEditorPageState();
}

class _DietPlanEditorPageState extends State<_DietPlanEditorPage> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _noteCtrl;
  late DateTime _startDate;
  late final List<_PhaseDraft> _phases;

  @override
  void initState() {
    super.initState();
    final init = widget.initialPlan;
    _nameCtrl = TextEditingController(text: init?.name ?? '');
    _noteCtrl = TextEditingController(text: init?.note ?? '');
    _startDate = init?.parsedStartDate ?? DateTime.now();
    if (init != null && init.phases.isNotEmpty) {
      _phases = [
        for (final p in init.phases)
          _PhaseDraft(
            title: p.title,
            days: '${p.days}',
            kcal: p.kcal == null ? '' : '${p.kcal}',
            carbs: p.carbsG == null ? '' : '${p.carbsG}',
            protein: p.proteinG == null ? '' : '${p.proteinG}',
            fat: p.fatG == null ? '' : '${p.fatG}',
          ),
      ];
    } else {
      final g = widget.baseGoals;
      _phases = [
        _PhaseDraft(
          title: '第 1 阶段',
          days: '3',
          kcal: g.kcal == null ? '' : '${g.kcal}',
          carbs: g.carbsG == null ? '' : '${g.carbsG}',
          protein: g.proteinG == null ? '' : '${g.proteinG}',
          fat: g.fatG == null ? '' : '${g.fatG}',
        ),
      ];
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _noteCtrl.dispose();
    for (final p in _phases) {
      p.dispose();
    }
    super.dispose();
  }

  void _addPhase() {
    if (_phases.length >= GoalLimits.maxPlanPhases) {
      showLLToast(context, '最多支持 ${GoalLimits.maxPlanPhases} 个阶段');
      return;
    }
    final prev = _phases.isNotEmpty ? _phases.last : null;
    setState(() {
      _phases.add(
        _PhaseDraft(
          title: '第 ${_phases.length + 1} 阶段',
          days: prev?.daysCtrl.text.trim().isNotEmpty == true
              ? prev!.daysCtrl.text.trim()
              : '4',
          kcal: prev?.kcalCtrl.text.trim() ?? '',
          carbs: prev?.carbsCtrl.text.trim() ?? '',
          protein: prev?.proteinCtrl.text.trim() ?? '',
          fat: prev?.fatCtrl.text.trim() ?? '',
        ),
      );
    });
  }

  void _removePhase(int index) {
    if (_phases.length <= 1) {
      showLLToast(context, '至少保留 1 个阶段');
      return;
    }
    setState(() {
      final removed = _phases.removeAt(index);
      removed.dispose();
    });
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      locale: const Locale('zh', 'CN'),
    );
    if (picked != null) {
      setState(() => _startDate = picked);
    }
  }

  int? _parseOptInt(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    return int.tryParse(t);
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      showLLToast(context, '请填写计划名称（例如“碳水渐降计划”）');
      return;
    }
    final built = <DietPlanPhase>[];
    for (var i = 0; i < _phases.length; i++) {
      final d = _phases[i];
      final title = d.titleCtrl.text.trim();
      final days = int.tryParse(d.daysCtrl.text.trim());
      if (title.isEmpty) {
        showLLToast(context, '第 ${i + 1} 个阶段缺少名称');
        return;
      }
      if (days == null ||
          days < GoalLimits.minPhaseDays ||
          days > GoalLimits.maxPhaseDays) {
        showLLToast(context, '「$title」的天数应在 1–90 天');
        return;
      }
      final kcal = _parseOptInt(d.kcalCtrl.text);
      final carbs = _parseOptInt(d.carbsCtrl.text);
      final protein = _parseOptInt(d.proteinCtrl.text);
      final fat = _parseOptInt(d.fatCtrl.text);
      if (kcal == null && carbs == null && protein == null && fat == null) {
        showLLToast(context, '「$title」请至少填写热量或一项碳蛋脂目标');
        return;
      }
      built.add(
        DietPlanPhase(
          title: title,
          days: days,
          kcal: kcal,
          carbsG: carbs,
          proteinG: protein,
          fatG: fat,
        ),
      );
    }

    final plan = DietPlan(
      name: name,
      startDate: DietPlan.formatDay(_startDate),
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      phases: built,
    );
    try {
      GoalRepository.validateDietPlan(plan);
    } on ArgumentError catch (e) {
      showLLToast(context, e.message?.toString() ?? '参数超出范围');
      return;
    }
    Navigator.of(context).pop(plan);
  }

  @override
  Widget build(BuildContext context) {
    final totalDays = _phases.fold<int>(
      0,
      (s, p) => s + (int.tryParse(p.daysCtrl.text.trim()) ?? 0),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置饮食计划'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _submit,
              child: const Text(
                '保存',
                style: TextStyle(
                  color: LL.brand,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 8, LL.gutter, 40),
        children: [
          LLCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('计划名称', style: LL.caption),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    hintText: '例如：两周碳水渐降、减脂高蛋白期',
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text('开始日期', style: LL.caption),
                    const Spacer(),
                    InkWell(
                      onTap: _pickStartDate,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: LL.surfaceMuted,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 14,
                              color: LL.brand,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              DietPlan.formatDay(_startDate),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: LL.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('备注说明（选填）', style: LL.caption),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(
                    hintText: '例如：训练日碳水略高，晚饭主食减半',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          SectionHeader(
            '阶段安排（共 ${_phases.length} 阶段 · $totalDays 天）',
            action: '+ 添加阶段',
            onAction: _addPhase,
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              '热量留空时将自动按碳水×4 + 蛋白×4 + 脂肪×9 换算展示。',
              style: LL.caption,
            ),
          ),
          for (var i = 0; i < _phases.length; i++) ...[
            _PhaseCardEditor(
              index: i,
              draft: _phases[i],
              canDelete: _phases.length > 1,
              onDelete: () => _removePhase(i),
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _submit,
            child: const Text('保存并启用计划'),
          ),
        ],
      ),
    );
  }
}

class _PhaseCardEditor extends StatelessWidget {
  const _PhaseCardEditor({
    required this.index,
    required this.draft,
    required this.canDelete,
    required this.onDelete,
    required this.onChanged,
  });

  final int index;
  final _PhaseDraft draft;
  final bool canDelete;
  final VoidCallback onDelete;
  final VoidCallback onChanged;

  Widget _numField(
    String label,
    String unit,
    TextEditingController ctrl, {
    String? hint,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12, color: LL.inkSoft)),
      const SizedBox(height: 4),
      TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => onChanged(),
        decoration: InputDecoration(
          hintText: hint,
          suffixText: unit,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final c = int.tryParse(draft.carbsCtrl.text.trim()) ?? 0;
    final p = int.tryParse(draft.proteinCtrl.text.trim()) ?? 0;
    final f = int.tryParse(draft.fatCtrl.text.trim()) ?? 0;
    final autoKcal = c * 4 + p * 4 + f * 9;

    return LLCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: LL.brandSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '阶段 ${index + 1}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: LL.brand,
                  ),
                ),
              ),
              const Spacer(),
              if (canDelete)
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  color: LL.inkFaint,
                  visualDensity: VisualDensity.compact,
                  tooltip: '删除阶段',
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '阶段名',
                      style: TextStyle(fontSize: 12, color: LL.inkSoft),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: draft.titleCtrl,
                      decoration: const InputDecoration(
                        hintText: '例如：适应期',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: _numField('持续天数', '天', draft.daysCtrl, hint: '3'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _numField('碳水', 'g', draft.carbsCtrl, hint: '150'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _numField('蛋白', 'g', draft.proteinCtrl, hint: '120'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _numField('脂肪', 'g', draft.fatCtrl, hint: '55'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _numField(
            '每日热量（留空自动换算）',
            'kcal',
            draft.kcalCtrl,
            hint: autoKcal > 0 ? '自动约 $autoKcal' : '例如 1800',
          ),
        ],
      ),
    );
  }
}
