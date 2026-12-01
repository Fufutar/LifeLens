import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../weight/weight_repository.dart';
import 'edit_sheets.dart';
import 'goal_repository.dart';
import 'profile_repository.dart';

class GoalsPage extends StatefulWidget {
  const GoalsPage({super.key, required this.onChanged});

  final VoidCallback onChanged;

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
      await _save(
        Goals(
          type: r.value,
          targetWeightG: _goals.targetWeightG,
          waterMl: _goals.waterMl,
        ),
      );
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
        Goals(
          type: _goals.type,
          targetWeightG: r.value == null ? null : (r.value! * 10).round() * 100,
          waterMl: _goals.waterMl,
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
      await _save(
        Goals(
          type: _goals.type,
          targetWeightG: _goals.targetWeightG,
          waterMl: r.value?.toInt(),
        ),
      );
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

  @override
  Widget build(BuildContext context) {
    final g = _goals;
    final hint = _weightHint();
    return Scaffold(
      appBar: AppBar(title: const Text('健康目标')),
      body: _loading
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
              children: [
                SettingGroup(
                  children: [
                    SettingRow(
                      label: '目标',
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
