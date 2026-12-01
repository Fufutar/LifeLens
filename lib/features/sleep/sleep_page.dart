import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'sleep_repository.dart';

class SleepPage extends StatefulWidget {
  const SleepPage({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<SleepPage> createState() => _SleepPageState();
}

class _SleepPageState extends State<SleepPage> {
  final _repository = const SleepRepository();
  List<SleepRecord> _records = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final records = await _repository.recent();
    if (mounted) {
      setState(() {
        _records = records;
        _loading = false;
      });
    }
  }

  Future<void> _changed() async {
    await _reload();
    widget.onChanged();
  }

  Future<void> _add() async {
    // 默认值用上一次的作息，大多数人每天差不多，改一两分钟就行
    final last = _records.firstOrNull;
    final saved = await showLLSheet<bool>(
      context,
      builder: (_) => _SleepSheet(
        title: '记录睡眠',
        initialBed: last == null
            ? const TimeOfDay(hour: 23, minute: 30)
            : TimeOfDay.fromDateTime(last.bedAt),
        initialWake: last == null
            ? const TimeOfDay(hour: 7, minute: 30)
            : TimeOfDay.fromDateTime(last.wakeAt),
        initialDay: DateTime.now(),
      ),
    );
    if (saved == true) {
      HapticFeedback.lightImpact();
      await _changed();
      if (mounted) showLLToast(context, '睡眠已保存');
    }
  }

  Future<void> _edit(SleepRecord record) async {
    final saved = await showLLSheet<bool>(
      context,
      builder: (_) => _SleepSheet(
        title: '修改睡眠',
        editing: record,
        initialBed: TimeOfDay.fromDateTime(record.bedAt),
        initialWake: TimeOfDay.fromDateTime(record.wakeAt),
        initialDay: record.day,
      ),
    );
    if (saved == true) await _changed();
  }

  Future<void> _delete(SleepRecord record) async {
    setState(
      () => _records = _records.where((r) => r.id != record.id).toList(),
    );
    await _repository.delete(record.id);
    await _changed();
    if (!mounted) return;
    showLLToast(
      context,
      '已删除 ${relativeDay(record.wakeAt)}的睡眠',
      onUndo: () async {
        await _repository.add(record.bedAt, record.wakeAt);
        await _changed();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final latest = _records.firstOrNull;
    final avg = weeklyAverage(_records);
    return Scaffold(
      appBar: AppBar(title: const Text('睡眠')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: LL.brand,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.add_rounded),
        label: const Text('记录睡眠'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 100),
        children: [
          LLCard(
            color: LL.sleepSoft,
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  latest == null ? '最近一次' : '${relativeDay(latest.wakeAt)}醒来',
                  style: const TextStyle(color: LL.sleep, fontSize: 13),
                ),
                const SizedBox(height: 6),
                if (latest == null)
                  const Text('还没有记录', style: LL.title)
                else ...[
                  _DurationText(latest.duration, size: 36),
                  const SizedBox(height: 4),
                  Text(
                    '${hhmm(latest.bedAt)} 入睡 · ${hhmm(latest.wakeAt)} 起床',
                    style: const TextStyle(color: LL.inkSoft, fontSize: 13),
                  ),
                ],
                if (avg != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99FFFFFF),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '近 7 天平均 ${formatSleep(avg)}',
                      style: const TextStyle(
                        color: LL.sleep,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionHeader('历史记录'),
          if (_loading)
            const SizedBox.shrink()
          else if (_records.isEmpty)
            const LLCard(
              child: EmptyHint(
                icon: Icons.bedtime_outlined,
                text: '记下一晚的入睡和起床时间\n跨过零点也没关系，会自动算',
                color: LL.sleep,
              ),
            )
          else ...[
            LLCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (final r in _records)
                    _SleepRow(
                      key: ValueKey(r.id),
                      record: r,
                      onTap: () => _edit(r),
                      onDelete: () => _delete(r),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('点按修改，向左滑动删除', style: LL.caption),
            ),
          ],
        ],
      ),
    );
  }
}

/// “7 小时 45 分”，数字大、单位小
class _DurationText extends StatelessWidget {
  const _DurationText(this.d, {required this.size});

  final Duration d;
  final double size;

  @override
  Widget build(BuildContext context) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final unit = TextStyle(fontSize: size * 0.4, color: LL.inkSoft);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        if (h > 0) ...[
          Text('$h', style: LL.number(size)),
          Text(' 小时 ', style: unit),
        ],
        if (m > 0 || h == 0) ...[
          Text('$m', style: LL.number(size)),
          Text(h == 0 ? ' 分钟' : ' 分', style: unit),
        ],
      ],
    );
  }
}

class _SleepRow extends StatelessWidget {
  const _SleepRow({
    super.key,
    required this.record,
    required this.onTap,
    required this.onDelete,
  });

  final SleepRecord record;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Dismissible(
    key: ValueKey('sleep-${record.id}'),
    direction: DismissDirection.endToStart,
    onDismissed: (_) => onDelete(),
    background: Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 22),
      color: const Color(0xFFFBE9E6),
      child: const Icon(Icons.delete_outline_rounded, color: LL.danger),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Text(
                relativeDay(record.wakeAt),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatSleep(record.duration),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _NightBar(record: record),
                ],
              ),
            ),
            IconButton(
              tooltip: '删除睡眠记录',
              onPressed: onDelete,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: LL.inkFaint,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// 一条 20:00 → 次日 12:00 的横轴，标出这段睡眠的位置。
/// 一眼能看出是早睡还是晚睡，比单看时长多一层信息。
class _NightBar extends StatelessWidget {
  const _NightBar({required this.record});

  final SleepRecord record;

  static const _spanHours = 16.0;

  @override
  Widget build(BuildContext context) {
    final w = record.wakeAt;
    final axisStart = DateTime(w.year, w.month, w.day - 1, 20);
    double pos(DateTime t) =>
        (t.difference(axisStart).inMinutes / 60 / _spanHours).clamp(0.0, 1.0);
    final a = pos(record.bedAt);
    final b = pos(record.wakeAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 8,
          child: LayoutBuilder(
            builder: (context, c) => Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: LL.surfaceMuted,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Positioned(
                  left: c.maxWidth * a,
                  width: (c.maxWidth * (b - a)).clamp(4.0, c.maxWidth),
                  top: 0,
                  bottom: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: LL.sleep,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${hhmm(record.bedAt)} – ${hhmm(record.wakeAt)}',
          style: const TextStyle(fontSize: 11, color: LL.inkFaint),
        ),
      ],
    );
  }
}

/// 新增和修改共用。自己负责校验和写库，成功后返回 true。
class _SleepSheet extends StatefulWidget {
  const _SleepSheet({
    required this.title,
    required this.initialBed,
    required this.initialWake,
    required this.initialDay,
    this.editing,
  });

  final String title;
  final TimeOfDay initialBed;
  final TimeOfDay initialWake;
  final DateTime initialDay;
  final SleepRecord? editing;

  @override
  State<_SleepSheet> createState() => _SleepSheetState();
}

class _SleepSheetState extends State<_SleepSheet> {
  late TimeOfDay _bed = widget.initialBed;
  late TimeOfDay _wake = widget.initialWake;
  late DateTime _day = DateTime(
    widget.initialDay.year,
    widget.initialDay.month,
    widget.initialDay.day,
  );
  String? _error;
  bool _saving = false;

  ({DateTime bed, DateTime wake}) get _range =>
      SleepRepository.resolve(_day, _bed, _wake);

  Future<void> _pickTime(bool bed) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: bed ? _bed : _wake,
      helpText: bed ? '入睡时间' : '起床时间',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      if (bed) {
        _bed = picked;
      } else {
        _wake = picked;
      }
      _error = null;
    });
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
      helpText: '哪天早上醒来',
    );
    if (picked != null) {
      setState(() {
        _day = picked;
        _error = null;
      });
    }
  }

  Future<void> _save() async {
    final r = _range;
    final err = SleepRepository.validate(r.bed, r.wake);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() => _saving = true);
    try {
      const repo = SleepRepository();
      final clash = await repo.conflict(
        r.bed,
        r.wake,
        excludeId: widget.editing?.id ?? -1,
      );
      if (clash != null) {
        setState(() {
          _error = clash;
          _saving = false;
        });
        return;
      }
      if (widget.editing == null) {
        await repo.add(r.bed, r.wake);
      } else {
        await repo.update(widget.editing!.id, r.bed, r.wake);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '保存失败，请重试';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _range;
    final crossed = r.bed.day != r.wake.day;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final isOtherDay = _day != todayDate && _day != yesterday;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: LL.title),
        const SizedBox(height: 14),
        Row(
          children: [
            const Text('醒来那天', style: LL.caption),
            const Spacer(),
            _DayChip(
              label: '今天',
              selected: _day == todayDate,
              onTap: () => setState(() {
                _day = todayDate;
                _error = null;
              }),
            ),
            const SizedBox(width: 6),
            _DayChip(
              label: '昨天',
              selected: _day == yesterday,
              onTap: () => setState(() {
                _day = yesterday;
                _error = null;
              }),
            ),
            const SizedBox(width: 6),
            _DayChip(
              label: isOtherDay ? '${_day.month}月${_day.day}日' : '其他',
              selected: isOtherDay,
              onTap: _pickDay,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _TimeBlock(
                label: '入睡',
                icon: Icons.bedtime_outlined,
                time: _bed,
                note: crossed ? '前一天' : null,
                onTap: () => _pickTime(true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TimeBlock(
                label: '起床',
                icon: Icons.wb_sunny_outlined,
                time: _wake,
                onTap: () => _pickTime(false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          child: Text(
            _error ?? '共 ${formatSleep(r.wake.difference(r.bed))}',
            key: ValueKey(_error ?? 'ok'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _error == null ? LL.sleep : LL.danger,
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: selected ? LL.sleep : LL.surfaceMuted,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          color: selected ? Colors.white : LL.inkSoft,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    ),
  );
}

class _TimeBlock extends StatelessWidget {
  const _TimeBlock({
    required this.label,
    required this.icon,
    required this.time,
    required this.onTap,
    this.note,
  });

  final String label;
  final IconData icon;
  final TimeOfDay time;
  final VoidCallback onTap;
  final String? note;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: '$label时间 ${time.hour} 点 ${time.minute} 分，点按修改',
    child: Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: LL.sleepSoft,
        borderRadius: BorderRadius.circular(LL.rMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: LL.sleep),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(fontSize: 13, color: LL.sleep),
              ),
              const Spacer(),
              if (note != null)
                Text(
                  note!,
                  style: const TextStyle(fontSize: 11, color: LL.inkSoft),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${twoDigits(time.hour)}:${twoDigits(time.minute)}',
            style: LL.number(30),
          ),
        ],
      ),
    ),
  );
}
