import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../exercise/exercise_repository.dart';
import '../food/food_repository.dart';
import '../food/food_widgets.dart';
import '../profile/goal_repository.dart';
import '../sleep/sleep_repository.dart';
import '../water/water_repository.dart';
import '../weight/weight_repository.dart';

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.onSettings,
    required this.onAssistant,
    required this.onGoals,
    required this.onWaterRecord,
    required this.onWeightRecord,
    required this.onSleepRecord,
    required this.onExerciseRecord,
    required this.onFoodRecord,
    required this.onDataChanged,
    required this.waterTotalMl,
    this.goals = Goals.empty,
    this.latestWeight,
    this.lastSleep,
    this.todayExercise = const [],
    this.todayMeals = const [],
  });

  final VoidCallback onSettings;
  final VoidCallback onAssistant;
  final VoidCallback onGoals;
  final VoidCallback onWaterRecord;
  final VoidCallback onWeightRecord;
  final VoidCallback onSleepRecord;
  final VoidCallback onExerciseRecord;
  final void Function([Meal? meal]) onFoodRecord;
  final Future<void> Function() onDataChanged;
  final int waterTotalMl;
  final Goals goals;
  final WeightRecord? latestWeight;
  final SleepRecord? lastSleep;
  final List<ExerciseRecord> todayExercise;
  final List<MealItem> todayMeals;

  Future<void> _quickWater(BuildContext context, int amount) async {
    try {
      await const WaterRepository().add(amount);
      await onDataChanged();
      if (!context.mounted) return;
      showLLToast(context, '已记录 $amount 毫升');
    } catch (_) {
      if (context.mounted) showLLToast(context, '保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final nutrition = goals.nutritionFor(now);
    return ListView(
      padding: const EdgeInsets.only(bottom: 28),
      children: [
        PageHeader(
          eyebrow:
              '${now.month}月${now.day}日 · ${weekdayNames[now.weekday - 1]}',
          title: greetingFor(now),
          onSettings: onSettings,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LL.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 顶部核心卡片：今日营养方案 + 热量与碳蛋脂实时进度
              _NutritionPlanCard(
                meals: todayMeals,
                target: nutrition,
                onOpenFood: () => onFoodRecord(),
                onAddFood: () => onFoodRecord(Meal.guess(now)),
                onOpenGoals: onGoals,
              ),
              const SizedBox(height: 24),
              const SectionHeader('今日体征'),
              _WaterCard(
                totalMl: waterTotalMl,
                goalMl: goals.waterOrDefault,
                isDefault: goals.waterIsDefault,
                onOpen: onWaterRecord,
                onQuickAdd: (amount) => _quickWater(context, amount),
              ),
              const SizedBox(height: 12),
              // 体重和睡眠都是看一眼的信息，并排放比各占一行更省地方
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _WeightCard(
                        latest: latestWeight,
                        targetG: goals.targetWeightG,
                        onTap: onWeightRecord,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SleepCard(last: lastSleep, onTap: onSleepRecord),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _ExerciseCard(records: todayExercise, onTap: onExerciseRecord),
              const SizedBox(height: 24),
              // 底部直达 Lens AI 助手入口（替代冗余的手动记录宫格）
              _AskCard(onTap: onAssistant),
            ],
          ),
        ),
      ],
    );
  }
}

/// 首页顶部：今日营养方案 + 热量进度环 + 碳水/蛋白/脂肪进度条。
class _NutritionPlanCard extends StatelessWidget {
  const _NutritionPlanCard({
    required this.meals,
    required this.target,
    required this.onOpenFood,
    required this.onAddFood,
    required this.onOpenGoals,
  });

  final List<MealItem> meals;
  final EffectiveNutritionTarget target;
  final VoidCallback onOpenFood;
  final VoidCallback onAddFood;
  final VoidCallback onOpenGoals;

  @override
  Widget build(BuildContext context) {
    final sum = NutrientSum();
    final byMeal = <Meal, double>{};
    for (final i in meals) {
      sum.add(i.nutrients);
      byMeal[i.meal] = (byMeal[i.meal] ?? 0) + (i.nutrients.kcal ?? 0);
    }

    final nextMeal = Meal.guess(DateTime.now());
    final active = target.activePhase;
    final goalKcal = target.displayKcal;
    final eatenKcal = sum.kcal;
    final kcalProgress = goalKcal != null && goalKcal > 0
        ? (eatenKcal / goalKcal).clamp(0.0, 1.5)
        : 0.0;
    final remainKcal = goalKcal == null ? null : (goalKcal - eatenKcal).round();

    return LLCard(
      onTap: onOpenFood,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶栏：方案状态徽标 + 设置方案 + 记餐入口
          Row(
            children: [
              Expanded(
                child: Pressable(
                  onTap: onOpenGoals,
                  semanticLabel: '编辑营养方案',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: active != null
                                ? LL.brandSoft
                                : LL.surfaceMuted,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                active != null
                                    ? Icons.event_note_rounded
                                    : Icons.tune_rounded,
                                size: 14,
                                color: active != null ? LL.brand : LL.inkSoft,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  active != null
                                      ? '${active.plan.name} · ${active.phase.title}'
                                      : (target.hasAnyTarget
                                            ? '今日营养方案'
                                            : '设置营养方案'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: active != null
                                        ? LL.brand
                                        : LL.inkSoft,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: onAddFood,
                semanticLabel: '记${nextMeal.label}',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: LL.foodSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add_rounded, size: 15, color: LL.food),
                      const SizedBox(width: 2),
                      Text(
                        '记${nextMeal.label}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: LL.food,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (active != null) ...[
            const SizedBox(height: 6),
            Text(
              '第 ${active.dayInPlan}/${active.totalDays} 天 · 本阶段第 ${active.dayInPhase}/${active.phase.days} 天',
              style: const TextStyle(fontSize: 11, color: LL.inkFaint),
            ),
          ],
          const SizedBox(height: 14),
          // 中部：热量总览 + 进度环
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        AnimatedNumber(value: eatenKcal, style: LL.number(30)),
                        const SizedBox(width: 4),
                        Text(
                          goalKcal != null
                              ? '/ $goalKcal kcal'
                              : (sum.kcalPartial ? 'kcal 以上' : 'kcal'),
                          style: const TextStyle(
                            fontSize: 13,
                            color: LL.inkFaint,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      goalKcal == null
                          ? (meals.isEmpty
                                ? '点击左上角自定义热量与碳蛋脂，或让 Lens 制定计划'
                                : '已记 ${meals.length} 项饮食 · 点击左上角可设目标')
                          : remainKcal! >= 0
                          ? (sum.kcalPartial
                                ? '预计还可摄入 ≤ $remainKcal kcal'
                                : '还可摄入 $remainKcal kcal')
                          : '已超出目标 ${remainKcal.abs()} kcal',
                      style: TextStyle(
                        fontSize: 12,
                        color: remainKcal != null && remainKcal < 0
                            ? LL.danger
                            : LL.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              ProgressRing(
                value: goalKcal == null ? 0 : kcalProgress.clamp(0.0, 1.0),
                color: remainKcal != null && remainKcal < 0
                    ? LL.danger
                    : LL.food,
                track: LL.foodSoft,
                size: 68,
                stroke: 7,
                child: goalKcal == null
                    ? const Icon(
                        Icons.restaurant_rounded,
                        color: LL.food,
                        size: 22,
                      )
                    : Text(
                        '${(kcalProgress * 100).round()}%',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: remainKcal != null && remainKcal < 0
                              ? LL.danger
                              : LL.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 底部：碳水 / 蛋白质 / 脂肪三列进度条
          Row(
            children: [
              Expanded(
                child: _MacroProgressTile(
                  label: '碳水',
                  eatenG: sum.carbs,
                  partial: sum.carbsPartial,
                  goalG: target.carbsG,
                  color: MacroBar.carbsColor,
                  track: LL.moveSoft,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MacroProgressTile(
                  label: '蛋白',
                  eatenG: sum.protein,
                  partial: sum.proteinPartial,
                  goalG: target.proteinG,
                  color: MacroBar.proteinColor,
                  track: LL.waterSoft,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MacroProgressTile(
                  label: '脂肪',
                  eatenG: sum.fat,
                  partial: sum.fatPartial,
                  goalG: target.fatG,
                  color: MacroBar.fatColor,
                  track: LL.foodSoft,
                ),
              ),
            ],
          ),
          if (meals.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: LL.line),
            const SizedBox(height: 10),
            Text(
              [
                for (final m in Meal.values)
                  if (byMeal.containsKey(m)) '${m.label} ${byMeal[m]!.round()}',
              ].join(' · '),
              style: const TextStyle(fontSize: 12, color: LL.inkSoft),
            ),
          ],
        ],
      ),
    );
  }
}

class _MacroProgressTile extends StatelessWidget {
  const _MacroProgressTile({
    required this.label,
    required this.eatenG,
    required this.partial,
    required this.goalG,
    required this.color,
    required this.track,
  });

  final String label;
  final double eatenG;
  final bool partial;
  final int? goalG;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    final over = goalG != null && goalG! > 0 && eatenG > goalG!;
    final ratio = goalG != null && goalG! > 0
        ? (eatenG / goalG!).clamp(0.0, 1.0)
        : (eatenG > 0 ? 0.35 : 0.0);
    final eatenText = '${partial ? '≥' : ''}${gText(eatenG)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: LL.paper,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: LL.inkSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: track,
              valueColor: AlwaysStoppedAnimation<Color>(
                over ? LL.danger : color,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            goalG != null ? '$eatenText / ${goalG}g' : '${eatenText}g',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: over ? LL.danger : LL.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// 底部直达 Lens AI 助手卡片。
class _AskCard extends StatelessWidget {
  const _AskCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LLCard(
    padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pressable(
          key: const Key('assistant-entry'),
          onTap: onTap,
          scale: 0.99,
          semanticLabel: '直达 Lens 助手',
          child: Container(
            height: 50,
            padding: const EdgeInsets.only(left: 14, right: 8),
            decoration: BoxDecoration(
              color: LL.surfaceMuted,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '告诉 Lens 吃了什么，或帮我定制饮食方案',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: LL.inkSoft, fontSize: 14),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: LL.brandSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    color: LL.brand,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 9),
        const Row(
          children: [
            Icon(Icons.auto_awesome_outlined, size: 14, color: LL.brand),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                '直达 Lens 助手 · 支持自然语言记账、查趋势与制定阶段计划',
                style: TextStyle(fontSize: 12, color: LL.inkFaint),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _WaterCard extends StatelessWidget {
  const _WaterCard({
    required this.totalMl,
    required this.goalMl,
    required this.isDefault,
    required this.onOpen,
    required this.onQuickAdd,
  });

  final int totalMl;
  final int goalMl;
  final bool isDefault;
  final VoidCallback onOpen;
  final ValueChanged<int> onQuickAdd;

  @override
  Widget build(BuildContext context) {
    final progress = totalMl / goalMl;
    final left = goalMl - totalMl;
    final goalName = isDefault ? '默认目标' : '目标';
    return LLCard(
      onTap: onOpen,
      child: Row(
        children: [
          ProgressRing(
            value: progress,
            color: LL.water,
            track: LL.waterSoft,
            size: 92,
            stroke: 10,
            child: const Icon(
              Icons.water_drop_rounded,
              color: LL.water,
              size: 26,
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('饮水', style: LL.caption),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    AnimatedNumber(value: totalMl, style: LL.number(26)),
                    const SizedBox(width: 3),
                    Text(
                      '/ $goalMl ml',
                      style: const TextStyle(color: LL.inkFaint, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  left > 0 ? '离$goalName还差 $left ml' : '已达到$goalName',
                  style: LL.caption,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _QuickChip(label: '+200', onTap: () => onQuickAdd(200)),
                    const SizedBox(width: 8),
                    _QuickChip(label: '+350', onTap: () => onQuickAdd(350)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: '快速记录饮水 $label 毫升',
    child: Container(
      constraints: const BoxConstraints(minHeight: 36, minWidth: 64),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: LL.waterSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$label ml',
        style: const TextStyle(
          color: LL.water,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// 首页半宽小卡：图标 + 标题，下面一个数字，再一行说明。
class _MiniCard extends StatelessWidget {
  const _MiniCard({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.value,
    required this.unit,
    required this.note,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;

  /// null 表示还没有记录
  final String? value;
  final String unit;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LLCard(
    onTap: onTap,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconBadge(
              icon: icon,
              color: color,
              background: background,
              size: 32,
            ),
            const SizedBox(width: 8),
            Text(title, style: LL.caption),
          ],
        ),
        const SizedBox(height: 12),
        if (value == null)
          const Text('还没有记录', style: TextStyle(fontSize: 15, color: LL.inkSoft))
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(child: Text(value!, style: LL.number(22))),
              const SizedBox(width: 3),
              Text(unit, style: LL.caption),
            ],
          ),
        const SizedBox(height: 4),
        Text(
          note,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: LL.inkFaint, fontSize: 11),
        ),
      ],
    ),
  );
}

class _WeightCard extends StatelessWidget {
  const _WeightCard({
    required this.latest,
    required this.targetG,
    required this.onTap,
  });

  final WeightRecord? latest;
  final int? targetG;
  final VoidCallback onTap;

  /// 有目标时显示离目标多远，没有就显示记录时间
  String _note(WeightRecord? record) {
    if (record == null) return '点按记录';
    final t = targetG;
    if (t == null) return '${relativeDay(record.recordedAt)}记录';
    final diff = record.grams - t;
    if (diff == 0) return '已到目标';
    final kg = WeightRepository.formatGrams(diff.abs());
    return diff > 0 ? '离目标 −$kg kg' : '离目标 +$kg kg';
  }

  @override
  Widget build(BuildContext context) => _MiniCard(
    icon: Icons.monitor_weight_outlined,
    color: LL.weight,
    background: LL.weightSoft,
    title: '体重',
    value: latest?.label,
    unit: 'kg',
    note: _note(latest),
    onTap: onTap,
  );
}

class _SleepCard extends StatelessWidget {
  const _SleepCard({required this.last, required this.onTap});

  final SleepRecord? last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = last;
    // 超过一天半没记，就不当作“昨晚”展示，避免误导
    final stale = r == null || DateTime.now().difference(r.wakeAt).inHours > 36;
    final d = r?.duration;
    return _MiniCard(
      icon: Icons.bedtime_outlined,
      color: LL.sleep,
      background: LL.sleepSoft,
      title: stale ? '睡眠' : '昨晚',
      value: d == null
          ? null
          : (d.inMinutes % 60 == 0
                ? '${d.inHours}'
                : (d.inMinutes / 60).toStringAsFixed(1)),
      unit: '小时',
      note: r == null
          ? '点按记录'
          : stale
          ? '${relativeDay(r.wakeAt)}醒来'
          : '${hhmm(r.bedAt)} – ${hhmm(r.wakeAt)}',
      onTap: onTap,
    );
  }
}

/// 今天的运动：没记时一行提示，记了显示总时长和各项。
class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.records, required this.onTap});

  final List<ExerciseRecord> records;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final minutes = records.fold<int>(0, (s, r) => s + r.minutes);
    final kcalKnown = records.every((r) => r.kcal != null);
    final kcal = records.fold<int>(0, (s, r) => s + (r.kcal ?? 0));
    final names = records.map((r) => r.title).toSet().join('、');
    return LLCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(
        children: [
          const IconBadge(
            icon: Icons.directions_run_rounded,
            color: LL.move,
            background: LL.moveSoft,
            size: 32,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: records.isEmpty
                ? const Text(
                    '今天还没有运动记录',
                    style: TextStyle(fontSize: 14, color: LL.inkSoft),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('$minutes', style: LL.number(20)),
                          const SizedBox(width: 3),
                          const Text('分钟', style: LL.caption),
                          if (kcalKnown && kcal > 0) ...[
                            const SizedBox(width: 8),
                            Text(
                              '约 $kcal kcal',
                              style: const TextStyle(
                                fontSize: 11,
                                color: LL.inkFaint,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        names,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: LL.inkSoft),
                      ),
                    ],
                  ),
          ),
          Icon(
            records.isEmpty ? Icons.add_rounded : Icons.chevron_right_rounded,
            color: LL.inkFaint,
            size: 20,
          ),
        ],
      ),
    );
  }
}
