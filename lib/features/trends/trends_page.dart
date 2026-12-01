import 'dart:math' as math;

import 'package:flutter/foundation.dart';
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
import 'trend_stats.dart';

class TrendsPage extends StatefulWidget {
  const TrendsPage({super.key, required this.onSettings, this.dataVersion = 0});

  final VoidCallback onSettings;

  /// 外面的数据变了就加一，页面就地重新统计，不整页重建
  final int dataVersion;

  @override
  State<TrendsPage> createState() => _TrendsPageState();
}

class _TrendsPageState extends State<TrendsPage> {
  int _span = 7;
  bool _loading = true;
  late DayRange _range;
  late DailySeries _water, _sleep, _exercise;
  late FoodStats _food;
  List<WeightRecord> _weights = const [];
  Goals _goals = Goals.empty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TrendsPage old) {
    super.didUpdateWidget(old);
    if (old.dataVersion != widget.dataVersion) _load();
  }

  Future<void> _load() async {
    final r = DayRange.lastDays(_span);
    try {
      final water = await const WaterRepository().between(
        r.first,
        r.endExclusive,
      );
      final sleep = await const SleepRepository().wokeBetween(
        r.first,
        r.endExclusive,
      );
      final ex = await const ExerciseRepository().between(
        r.first,
        r.endExclusive,
      );
      final meals = await const FoodRepository().itemsBetween(r.first, r.last);
      final weights = await const WeightRepository().recent(
        limit: _span == 7 ? 7 : 30,
      );
      final goals = await const GoalRepository().load();
      if (!mounted) return;
      setState(() {
        _range = r;
        _water = waterSeries(r, water);
        _sleep = sleepSeries(r, sleep);
        _exercise = exerciseSeries(r, ex);
        _food = foodStats(r, meals);
        // 体重只取区间内的，避免 7 天视图里出现两个月前的点
        _weights = weights
            .where((w) => !w.recordedAt.isBefore(r.first))
            .toList();
        _goals = goals;
        _loading = false;
      });
    } catch (_) {
      if (mounted) showLLToast(context, '读取记录失败');
    }
  }

  void _setSpan(int s) {
    if (s == _span) return;
    setState(() => _span = s);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final header = PageHeader(
      eyebrow: '最近 $_span 天',
      title: '趋势',
      onSettings: widget.onSettings,
    );
    if (_loading) return ListView(children: [header]);
    return ListView(
      padding: const EdgeInsets.only(bottom: 28),
      children: [
        header,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LL.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SpanSwitch(span: _span, onChanged: _setSpan),
              const SizedBox(height: 14),
              _CompletenessCard(
                range: _range,
                food: _food.kcal,
                water: _water,
                sleep: _sleep,
                exercise: _exercise,
              ),
              const SizedBox(height: 14),
              _foodCard(),
              const SizedBox(height: 14),
              _waterCard(),
              const SizedBox(height: 14),
              _sleepCard(),
              const SizedBox(height: 14),
              _exerciseCard(),
              const SizedBox(height: 14),
              _weightCard(),
              const SizedBox(height: 12),
              const Text(
                '只用你保存的记录计算。“日均”只算有记录的日子，没记的日子不当 0。',
                style: LL.caption,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _foodCard() {
    final k = _food.kcal;
    final share = energyShare(_food.macros);
    final partial = _food.partialDays.isNotEmpty;
    return _TrendCard(
      icon: Icons.restaurant_rounded,
      color: LL.food,
      background: LL.foodSoft,
      title: '饮食',
      stats: [
        _Stat(
          label: '记录日均',
          value: _fmt(k.average, partial: partial),
          unit: 'kcal',
        ),
        _Stat(label: '记录天数', value: '${k.recordedDays}', unit: '/ $_span'),
      ],
      empty: k.recordedDays == 0 ? '这段时间还没有饮食记录' : null,
      children: [
        _DayBars(
          range: _range,
          values: k.values,
          color: LL.food,
          label: (v) => '${v.round()}',
        ),
        if (share != null) ...[
          const SizedBox(height: 16),
          const Text('三大营养素供能占比', style: LL.caption),
          const SizedBox(height: 8),
          MacroBar(sum: _food.macros),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            children: [
              _ShareDot(MacroBar.proteinColor, '蛋白', share.protein),
              _ShareDot(MacroBar.fatColor, '脂肪', share.fat),
              _ShareDot(MacroBar.carbsColor, '碳水', share.carbs),
            ],
          ),
        ],
        if (partial) ...[
          const SizedBox(height: 10),
          Text(
            '有 ${_food.partialDays.length} 天里有食物缺热量数据，那几天实际可能更多。',
            style: const TextStyle(fontSize: 11, color: LL.inkFaint),
          ),
        ],
      ],
    );
  }

  Widget _waterCard() {
    final w = _water;
    return _TrendCard(
      icon: Icons.water_drop_rounded,
      color: LL.water,
      background: LL.waterSoft,
      title: '饮水',
      stats: [
        _Stat(label: '记录日均', value: _fmt(w.average), unit: 'ml'),
        _Stat(
          label: '达标天数',
          value:
              '${w.values.where((v) => v != null && v >= _goals.waterOrDefault).length}',
          unit: '/ ${w.recordedDays}',
        ),
      ],
      empty: w.recordedDays == 0 ? '这段时间还没有饮水记录' : null,
      children: [
        _DayBars(
          range: _range,
          values: w.values,
          color: LL.water,
          goal: _goals.waterOrDefault.toDouble(),
          goalLabel:
              '${_goals.waterIsDefault ? '默认' : '目标'} ${_goals.waterOrDefault}',
          label: (v) => '${v.round()}',
        ),
      ],
    );
  }

  Widget _sleepCard() {
    final s = _sleep;
    return _TrendCard(
      icon: Icons.bedtime_outlined,
      color: LL.sleep,
      background: LL.sleepSoft,
      title: '睡眠',
      stats: [
        _Stat(
          label: '记录日均',
          value: s.average == null
              ? '—'
              : formatSleep(Duration(minutes: (s.average! * 60).round())),
          unit: '',
        ),
        _Stat(label: '记录天数', value: '${s.recordedDays}', unit: '/ $_span'),
      ],
      empty: s.recordedDays == 0 ? '这段时间还没有睡眠记录' : null,
      children: [
        _DayBars(
          range: _range,
          values: s.values,
          color: LL.sleep,
          label: (v) => v.toStringAsFixed(1),
        ),
      ],
    );
  }

  Widget _exerciseCard() {
    final e = _exercise;
    return _TrendCard(
      icon: Icons.directions_run_rounded,
      color: LL.move,
      background: LL.moveSoft,
      title: '运动',
      stats: [
        _Stat(label: '合计', value: formatMinutes(e.total.round()), unit: ''),
        _Stat(label: '运动天数', value: '${e.recordedDays}', unit: '/ $_span'),
      ],
      empty: e.recordedDays == 0 ? '这段时间还没有运动记录' : null,
      children: [
        _DayBars(
          range: _range,
          values: e.values,
          color: LL.move,
          label: (v) => '${v.round()}',
        ),
      ],
    );
  }

  Widget _weightCard() {
    final w = _weights;
    final target = _goals.targetWeightG;
    return _TrendCard(
      icon: Icons.monitor_weight_outlined,
      color: LL.weight,
      background: LL.weightSoft,
      title: '体重',
      stats: w.isEmpty
          ? const []
          : [
              _Stat(label: '最新', value: w.first.label, unit: 'kg'),
              _Stat(
                label: '区间变化',
                value: w.length < 2
                    ? '—'
                    : _signed(w.first.grams - w.last.grams),
                unit: w.length < 2 ? '' : 'kg',
              ),
              if (target != null)
                _Stat(
                  label: '离目标',
                  value: _signed(w.first.grams - target),
                  unit: 'kg',
                ),
            ],
      empty: w.isEmpty ? '这段时间没有体重记录' : null,
      children: [
        if (w.length >= 2)
          _WeightChart(records: w.reversed.toList())
        else
          const EmptyHint(
            icon: Icons.show_chart_rounded,
            text: '再记一次，就能看到体重变化',
          ),
      ],
    );
  }

  static String _fmt(double? v, {bool partial = false}) =>
      v == null ? '—' : '${partial ? '≥' : ''}${v.round()}';

  static String _signed(int grams) {
    if (grams == 0) return '0';
    return '${grams > 0 ? '+' : '−'}${WeightRepository.formatGrams(grams.abs())}';
  }
}

class _SpanSwitch extends StatelessWidget {
  const _SpanSwitch({required this.span, required this.onChanged});

  final int span;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: LL.surfaceMuted,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        for (final s in const [7, 30])
          Expanded(
            child: Pressable(
              onTap: () => onChanged(s),
              scale: 0.98,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: span == s ? LL.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: span == s ? LL.shadow : null,
                ),
                child: Text(
                  '$s 天',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: span == s ? FontWeight.w600 : FontWeight.w400,
                    color: span == s ? LL.ink : LL.inkSoft,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// 记录完整度：每天一格，格子里四个小点分别代表饮食、饮水、睡眠、运动有没有记。
/// 帮用户看出哪几天漏记了，也提醒趋势结论依赖于数据覆盖。
/// 整个网格一次画完，不用几十个小组件拼。
class _CompletenessCard extends StatelessWidget {
  const _CompletenessCard({
    required this.range,
    required this.food,
    required this.water,
    required this.sleep,
    required this.exercise,
  });

  final DayRange range;
  final DailySeries food, water, sleep, exercise;

  static const kinds = [
    ('饮食', LL.food),
    ('饮水', LL.water),
    ('睡眠', LL.sleep),
    ('运动', LL.move),
  ];

  @override
  Widget build(BuildContext context) {
    final series = [food, water, sleep, exercise];
    final per = completeness(food, water, sleep, exercise);
    final full = per.where((c) => c == 4).length;
    final any = per.where((c) => c > 0).length;
    final n = range.days.length;
    final cols = n <= 7 ? 7 : 10;
    final rows = (n / cols).ceil();
    final flags = [
      for (var i = 0; i < n; i++) [for (final s in series) s.values[i] != null],
    ];
    return LLCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Text('记录完整度', style: LL.title),
              const Spacer(),
              Text(
                any == 0 ? '还没有记录' : '$any 天有记录 · $full 天四项齐全',
                style: LL.caption,
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 格子是正方形：宽度定了，高度按行数算
          AspectRatio(
            aspectRatio: n <= 7 ? cols / (rows * 1.15) : cols / rows,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _GridPainter(
                  days: range.days,
                  flags: flags,
                  cols: cols,
                  showDate: n <= 7,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            children: [
              for (final (label, color) in kinds)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: const TextStyle(fontSize: 11, color: LL.inkSoft),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.days,
    required this.flags,
    required this.cols,
    required this.showDate,
  });

  final List<DateTime> days;
  final List<List<bool>> flags;
  final int cols;
  final bool showDate;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 6.0;
    final n = days.length;
    final rows = (n / cols).ceil();
    final cellW = (size.width - gap * (cols - 1)) / cols;
    final cellH = (size.height - gap * (rows - 1)) / rows;
    final dot = (cellW * 0.16).clamp(3.5, 6.0);

    for (var i = 0; i < n; i++) {
      final r = i ~/ cols, c = i % cols;
      final rect = Rect.fromLTWH(
        c * (cellW + gap),
        r * (cellH + gap),
        cellW,
        cellH,
      );
      final f = flags[i];
      final count = f.where((x) => x).length;
      final isToday = i == n - 1;
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(9));
      canvas.drawRRect(
        rr,
        Paint()..color = count == 0 ? LL.surfaceMuted : const Color(0xFFFAF9F5),
      );
      if (isToday) {
        canvas.drawRRect(
          rr.deflate(0.75),
          Paint()
            ..color = LL.ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }

      // 日期数字
      var dotsTop = rect.center.dy - dot - 1;
      if (showDate) {
        final tp = TextPainter(
          text: TextSpan(
            text: isToday ? '今' : '${days[i].day}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
              color: count == 0 ? LL.inkFaint : LL.ink,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final blockH = tp.height + 4 + dot * 2 + 2;
        final y0 = rect.center.dy - blockH / 2;
        tp.paint(canvas, Offset(rect.center.dx - tp.width / 2, y0));
        dotsTop = y0 + tp.height + 4;
      }

      // 2×2 小点：左上饮食、右上饮水、左下睡眠、右下运动
      for (var k = 0; k < 4; k++) {
        final dx = rect.center.dx + (k.isEven ? -(dot / 2 + 1) : dot / 2 + 1);
        final dy = dotsTop + (k < 2 ? dot / 2 : dot * 1.5 + 2);
        canvas.drawCircle(
          Offset(dx, dy),
          dot / 2,
          Paint()..color = f[k] ? _CompletenessCard.kinds[k].$2 : LL.line,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) =>
      old.cols != cols ||
      old.days.length != days.length ||
      !_same(old.flags, flags);

  static bool _same(List<List<bool>> a, List<List<bool>> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!listEquals(a[i], b[i])) return false;
    }
    return true;
  }
}

/// 卡片外壳：标题、统计数字，空数据时一句提示
class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.stats,
    required this.children,
    this.empty,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final List<Widget> stats;
  final List<Widget> children;
  final String? empty;

  @override
  Widget build(BuildContext context) => LLCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconBadge(
              icon: icon,
              color: color,
              background: background,
              size: 34,
            ),
            const SizedBox(width: 10),
            Text(title, style: LL.title),
          ],
        ),
        if (empty != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(empty!, style: LL.caption),
          )
        else ...[
          if (stats.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(children: stats),
          ],
          const SizedBox(height: 18),
          ...children,
        ],
      ],
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.unit});

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: LL.inkFaint)),
        const SizedBox(height: 3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: LL.number(19),
              ),
            ),
            if (unit.isNotEmpty) ...[
              const SizedBox(width: 3),
              Text(
                unit,
                style: const TextStyle(fontSize: 11, color: LL.inkSoft),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

class _ShareDot extends StatelessWidget {
  const _ShareDot(this.color, this.label, this.share);

  final Color color;
  final String label;
  final double share;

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
      Text(
        '$label ${(share * 100).round()}%',
        style: const TextStyle(fontSize: 12, color: LL.inkSoft),
      ),
    ],
  );
}

/// 按天的柱状图，整块用一个 CustomPainter 画：
/// 柱子、数值、日期标签、目标线都在画布上，不走 Flex 布局，
/// 7 天和 30 天都只是一次绘制，切页时不会因为几十个小组件卡顿。
/// 没有记录的日子画一条很短的灰线，和“记了 0”区分开。
class _DayBars extends StatelessWidget {
  const _DayBars({
    required this.range,
    required this.values,
    required this.color,
    required this.label,
    this.goal,
    this.goalLabel,
  });

  final DayRange range;
  final List<double?> values;
  final Color color;
  final String Function(double v) label;
  final double? goal;
  final String? goalLabel;

  @override
  Widget build(BuildContext context) {
    final n = values.length;
    final dense = n > 7;
    final days = range.days;
    final xLabels = List<String>.generate(n, (i) {
      final d = days[i];
      if (i == n - 1) return '今天';
      if (!dense) return weekdayNames[d.weekday - 1];
      return (n - 1 - i) % 7 == 0 ? '${d.month}/${d.day}' : '';
    });
    final valueLabels = [
      for (final v in values) dense || v == null || v <= 0 ? '' : label(v),
    ];
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => SizedBox(
          height: dense ? 140 : 156,
          width: double.infinity,
          child: CustomPaint(
            painter: _BarsPainter(
              values: values,
              color: color,
              valueLabels: valueLabels,
              xLabels: xLabels,
              goal: goal,
              goalLabel: goalLabel,
              dense: dense,
              progress: t,
            ),
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.color,
    required this.valueLabels,
    required this.xLabels,
    required this.goal,
    required this.goalLabel,
    required this.dense,
    required this.progress,
  });

  final List<double?> values;
  final Color color;
  final List<String> valueLabels;
  final List<String> xLabels;
  final double? goal;
  final String? goalLabel;
  final bool dense;
  final double progress;

  static const _xLabelH = 22.0;
  static const _valueLabelH = 16.0;

  TextPainter _text(String s, double size, Color c, {bool bold = false}) =>
      TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontSize: size,
            color: c,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    final goalTp = goal == null || goalLabel == null
        ? null
        : _text(goalLabel!, 9, LL.inkFaint);
    // 目标线标签放在线的右上方、画布内，不占横向空间，
    // 这样有目标线和没目标线的图，柱子和星期都对得齐
    final chartW = size.width;
    final topPad = math.max(
      dense ? 4.0 : _valueLabelH,
      goalTp == null ? 0.0 : goalTp.height + 4,
    );
    final chartH = size.height - _xLabelH - topPad;
    final baseY = topPad + chartH;

    final maxV = math.max(
      goal ?? 0,
      values.whereType<double>().fold<double>(0, math.max),
    );
    final top = maxV <= 0 ? 1.0 : maxV;

    // 目标线
    if (goal != null) {
      final y = baseY - goal! / top * chartH;
      final p = Paint()
        ..color = LL.inkFaint.withValues(alpha: 0.5)
        ..strokeWidth = 1;
      // 虚线，和柱子区分开
      for (var x = 0.0; x < chartW; x += 6) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 3, chartW), y), p);
      }
      goalTp?.paint(
        canvas,
        Offset(chartW - goalTp.width, y - goalTp.height - 2),
      );
    }

    final slot = chartW / n;
    final barW = dense
        ? math.max(2.0, slot * 0.62)
        : math.min(26.0, slot * 0.55);
    final radius = Radius.circular(dense ? 2 : 6);

    for (var i = 0; i < n; i++) {
      final v = values[i];
      final isToday = i == n - 1;
      final cx = slot * i + slot / 2;
      final recorded = v != null && v > 0;
      final h = recorded ? math.max(6.0, v / top * chartH) * progress : 3.0;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, baseY - h, barW, h),
        topLeft: radius,
        topRight: radius,
        bottomLeft: recorded ? Radius.zero : radius,
        bottomRight: recorded ? Radius.zero : radius,
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..color = !recorded
              ? LL.surfaceMuted
              : isToday
              ? color
              : color.withValues(alpha: 0.45),
      );

      // 数值（只在 7 天视图画）
      if (valueLabels[i].isNotEmpty && progress > 0.6) {
        final tp = _text(
          valueLabels[i],
          10,
          isToday ? color : LL.inkSoft,
          bold: isToday,
        );
        tp.paint(canvas, Offset(cx - tp.width / 2, baseY - h - tp.height - 2));
      }

      // 横轴标签
      if (xLabels[i].isNotEmpty) {
        final tp = _text(
          xLabels[i],
          dense ? 10 : 11,
          isToday ? color : LL.inkFaint,
          bold: isToday,
        );
        // 两端的标签不出画布
        final x = (cx - tp.width / 2).clamp(0.0, size.width - tp.width);
        tp.paint(canvas, Offset(x, baseY + 6));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.goal != goal ||
      !listEquals(old.values, values);
}

class _WeightChart extends StatelessWidget {
  const _WeightChart({required this.records});

  final List<WeightRecord> records;

  @override
  Widget build(BuildContext context) {
    final first = records.first.recordedAt;
    final last = records.last.recordedAt;
    return Column(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => SizedBox(
            height: 130,
            width: double.infinity,
            child: CustomPaint(
              painter: _WeightLinePainter(
                records.map((e) => e.kilograms).toList(),
                t,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${first.month}/${first.day}',
              style: const TextStyle(fontSize: 11, color: LL.inkFaint),
            ),
            Text(
              '${last.month}/${last.day}',
              style: const TextStyle(fontSize: 11, color: LL.inkFaint),
            ),
          ],
        ),
      ],
    );
  }
}

class _WeightLinePainter extends CustomPainter {
  const _WeightLinePainter(this.values, this.progress);

  final List<double> values;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final span = math.max(0.5, maxValue - minValue);
    const inset = 12.0;
    final points = List.generate(
      values.length,
      (index) => Offset(
        inset + index * (size.width - inset * 2) / (values.length - 1),
        size.height -
            inset -
            (values[index] - minValue + (span - (maxValue - minValue)) / 2) /
                span *
                (size.height - inset * 2),
      ),
    );

    // 平滑曲线：相邻点之间用水平控制点的三次贝塞尔
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      final mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));

    final fill = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            LL.weight.withValues(alpha: 0.22),
            LL.weight.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = LL.weight
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < points.length; i++) {
      final isLast = i == points.length - 1;
      canvas.drawCircle(points[i], isLast ? 6 : 4, Paint()..color = LL.surface);
      canvas.drawCircle(
        points[i],
        isLast ? 4.5 : 3,
        Paint()..color = LL.weight,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WeightLinePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      !listEquals(values, oldDelegate.values);
}
