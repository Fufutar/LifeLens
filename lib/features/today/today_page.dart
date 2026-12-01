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
    required this.onManualRecord,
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
  final VoidCallback onManualRecord;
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
      final id = await const WaterRepository().add(amount);
      await onDataChanged();
      if (!context.mounted) return;
      showLLToast(
        context,
        '已记录 $amount 毫升',
        onUndo: () async {
          await const WaterRepository().delete(id);
          await onDataChanged();
        },
      );
    } catch (_) {
      if (context.mounted) showLLToast(context, '保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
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
              _AskCard(onTap: onAssistant),
              const SizedBox(height: 28),
              const SectionHeader('今天'),
              _FoodCard(
                meals: todayMeals,
                onOpen: () => onFoodRecord(),
                onAdd: () => onFoodRecord(Meal.guess(DateTime.now())),
              ),
              const SizedBox(height: 12),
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
              const SizedBox(height: 28),
              SectionHeader('手动记录', action: '全部', onAction: onManualRecord),
              LLCard(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: _CategoryRow(
                  onWater: onWaterRecord,
                  onWeight: onWeightRecord,
                  onSleep: onSleepRecord,
                  onExercise: onExerciseRecord,
                  onFood: () => onFoodRecord(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 输入入口：长得就是一个输入框。不用渐变、星星图标这类“AI 感”装饰，
/// 未接入模型时如实说明，同时给出可用的替代路径。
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
          semanticLabel: '用一句话记录',
          child: Container(
            height: 50,
            padding: const EdgeInsets.only(left: 14, right: 6),
            decoration: BoxDecoration(
              color: LL.surfaceMuted,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                Expanded(
                  child: Text(
                    '说说今天吃了什么、喝了多少',
                    style: TextStyle(color: LL.inkFaint, fontSize: 14),
                  ),
                ),
                Icon(Icons.mic_none_rounded, color: LL.inkSoft, size: 22),
                SizedBox(width: 10),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 14, color: LL.inkFaint),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                '一句话记录还没开放，先用下面的手动记录',
                style: TextStyle(fontSize: 12, color: LL.inkFaint),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// 今天吃了多少：热量 + 供能比例条 + 每餐小计，右侧“记一餐”按当前时间猜餐次。
class _FoodCard extends StatelessWidget {
  const _FoodCard({
    required this.meals,
    required this.onOpen,
    required this.onAdd,
  });

  final List<MealItem> meals;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final sum = NutrientSum();
    final byMeal = <Meal, double>{};
    for (final i in meals) {
      sum.add(i.nutrients);
      byMeal[i.meal] = (byMeal[i.meal] ?? 0) + (i.nutrients.kcal ?? 0);
    }
    final next = Meal.guess(DateTime.now());
    return LLCard(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(
                icon: Icons.restaurant_rounded,
                color: LL.food,
                background: LL.foodSoft,
                size: 32,
              ),
              const SizedBox(width: 8),
              const Text('饮食', style: LL.caption),
              const Spacer(),
              Pressable(
                onTap: onAdd,
                semanticLabel: '记${next.label}',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: LL.foodSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add_rounded, size: 16, color: LL.food),
                      const SizedBox(width: 2),
                      Text(
                        '记${next.label}',
                        style: const TextStyle(
                          fontSize: 13,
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
          const SizedBox(height: 12),
          if (meals.isEmpty)
            const Text(
              '今天还没有饮食记录',
              style: TextStyle(fontSize: 14, color: LL.inkSoft),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                AnimatedNumber(value: sum.kcal, style: LL.number(26)),
                const SizedBox(width: 4),
                Text(sum.kcalPartial ? 'kcal 以上' : 'kcal', style: LL.caption),
              ],
            ),
            const SizedBox(height: 10),
            MacroBar(sum: sum, height: 6),
            const SizedBox(height: 8),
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
                      style: TextStyle(color: LL.inkFaint, fontSize: 12),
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

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.onWater,
    required this.onWeight,
    required this.onSleep,
    required this.onExercise,
    required this.onFood,
  });

  final VoidCallback onWater;
  final VoidCallback onWeight;
  final VoidCallback onSleep;
  final VoidCallback onExercise;
  final VoidCallback onFood;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _Category(
        '饮水',
        Icons.water_drop_outlined,
        LL.water,
        LL.waterSoft,
        onWater,
      ),
      _Category(
        '体重',
        Icons.monitor_weight_outlined,
        LL.weight,
        LL.weightSoft,
        onWeight,
      ),
      _Category('睡眠', Icons.bedtime_outlined, LL.sleep, LL.sleepSoft, onSleep),
      _Category(
        '运动',
        Icons.directions_run_rounded,
        LL.move,
        LL.moveSoft,
        onExercise,
      ),
      _Category('饮食', Icons.restaurant_rounded, LL.food, LL.foodSoft, onFood),
    ],
  );
}

class _Category extends StatelessWidget {
  const _Category(
    this.label,
    this.icon,
    this.color,
    this.background,
    this.onTap,
  );

  final String label;
  final IconData icon;
  final Color color;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Pressable(
      onTap: onTap,
      semanticLabel: '记录$label',
      child: Column(
        children: [
          IconBadge(icon: icon, color: color, background: background, size: 48),
          const SizedBox(height: 7),
          Text(label, style: const TextStyle(fontSize: 12, color: LL.ink)),
        ],
      ),
    ),
  );
}
