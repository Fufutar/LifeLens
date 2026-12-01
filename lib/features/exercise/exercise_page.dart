import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../weight/weight_repository.dart';
import 'exercise_repository.dart';

class ExercisePage extends StatefulWidget {
  const ExercisePage({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<ExercisePage> {
  final _repository = const ExerciseRepository();
  List<ExerciseRecord> _records = const [];
  int? _weightG;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final records = await _repository.recent();
    final w = await const WeightRepository().recent(limit: 1);
    if (mounted) {
      setState(() {
        _records = records;
        _weightG = w.firstOrNull?.grams;
        _loading = false;
      });
    }
  }

  Future<void> _changed() async {
    await _reload();
    widget.onChanged();
  }

  Future<void> _add() async {
    final saved = await showLLSheet<bool>(
      context,
      builder: (_) => _ExerciseSheet(
        title: '记录运动',
        weightG: _weightG,
        last: _records.firstOrNull,
      ),
    );
    if (saved == true) {
      HapticFeedback.lightImpact();
      await _changed();
      if (mounted) showLLToast(context, '运动已保存');
    }
  }

  Future<void> _edit(ExerciseRecord r) async {
    final saved = await showLLSheet<bool>(
      context,
      builder: (_) =>
          _ExerciseSheet(title: '修改运动', weightG: _weightG, editing: r),
    );
    if (saved == true) await _changed();
  }

  Future<void> _delete(ExerciseRecord r) async {
    setState(() => _records = _records.where((e) => e.id != r.id).toList());
    await _repository.delete(r.id);
    await _changed();
    if (!mounted) return;
    showLLToast(
      context,
      '已删除 ${r.title}',
      onUndo: () async {
        await _repository.add(
          type: r.type,
          minutes: r.minutes,
          intensity: r.intensity,
          startedAt: r.startedAt,
          kcal: r.kcal,
          note: r.note,
          customId: r.customId,
          kcalManual: r.kcalManual,
        );
        await _changed();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = DateTime(now.year, now.month, now.day - 6);
    bool onOrAfter(DateTime t, DateTime d) => !t.isBefore(d);
    final todayList = _records.where((r) => onOrAfter(r.startedAt, today));
    final weekList = _records.where((r) => onOrAfter(r.startedAt, weekStart));
    final todayMin = todayList.fold<int>(0, (s, r) => s + r.minutes);
    final weekMin = weekList.fold<int>(0, (s, r) => s + r.minutes);
    final weekDays = weekList
        .map(
          (r) => DateTime(r.startedAt.year, r.startedAt.month, r.startedAt.day),
        )
        .toSet()
        .length;

    return Scaffold(
      appBar: AppBar(title: const Text('运动')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: LL.brand,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.add_rounded),
        label: const Text('记录运动'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 100),
        children: [
          LLCard(
            color: LL.moveSoft,
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                Expanded(
                  child: _Big(label: '今天', value: '$todayMin', unit: '分钟'),
                ),
                Expanded(
                  child: _Big(
                    label: '近 7 天',
                    value: '$weekMin',
                    unit: '分钟',
                    note: weekDays == 0 ? null : '$weekDays 天有运动',
                  ),
                ),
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
                icon: Icons.directions_run_rounded,
                text: '散步、跑步、健身都可以记\n选类型和时长就行',
                color: LL.move,
              ),
            )
          else ...[
            for (final group in _groupByDay(_records)) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8, top: 4),
                child: Text(
                  '${relativeDay(group.day)} · ${formatMinutes(group.minutes)}',
                  style: LL.overline,
                ),
              ),
              LLCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (final r in group.records)
                      _ExerciseRow(
                        key: ValueKey(r.id),
                        record: r,
                        onTap: () => _edit(r),
                        onDelete: () => _delete(r),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            const Text(
              '带“约”的消耗是按运动类型、强度和最近一次体重估算的，仅供参考；没有“约”的是你手填的。',
              style: LL.caption,
            ),
          ],
        ],
      ),
    );
  }
}

class _DayGroup {
  _DayGroup(this.day);
  final DateTime day;
  final List<ExerciseRecord> records = [];
  int get minutes => records.fold(0, (s, r) => s + r.minutes);
}

List<_DayGroup> _groupByDay(List<ExerciseRecord> records) {
  final groups = <_DayGroup>[];
  for (final r in records) {
    final d = DateTime(r.startedAt.year, r.startedAt.month, r.startedAt.day);
    if (groups.isEmpty || groups.last.day != d) groups.add(_DayGroup(d));
    groups.last.records.add(r);
  }
  return groups;
}

class _Big extends StatelessWidget {
  const _Big({
    required this.label,
    required this.value,
    required this.unit,
    this.note,
  });

  final String label;
  final String value;
  final String unit;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: LL.move, fontSize: 13)),
      const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(value, style: LL.number(34)),
          const SizedBox(width: 4),
          Text(unit, style: LL.caption),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        note ?? ' ',
        style: const TextStyle(color: LL.inkSoft, fontSize: 12),
      ),
    ],
  );
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({
    super.key,
    required this.record,
    required this.onTap,
    required this.onDelete,
  });

  final ExerciseRecord record;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final r = record;
    return Dismissible(
      key: ValueKey('exercise-${r.id}'),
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
              IconBadge(
                icon: r.type.icon,
                color: LL.move,
                background: LL.moveSoft,
                size: 38,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r.customId == null
                          ? '${formatMinutes(r.minutes)} · ${r.intensity.label} · ${hhmm(r.startedAt)}'
                          : '${formatMinutes(r.minutes)} · ${hhmm(r.startedAt)}',
                      style: LL.caption,
                    ),
                  ],
                ),
              ),
              if (r.kcal != null)
                Text(
                  r.kcalManual ? '${r.kcal} kcal' : '约 ${r.kcal} kcal',
                  style: const TextStyle(fontSize: 12, color: LL.inkSoft),
                ),
              IconButton(
                tooltip: '删除运动记录',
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
}

/// 新增和修改共用。自己负责校验和写库，成功后返回 true。
class _ExerciseSheet extends StatefulWidget {
  const _ExerciseSheet({
    required this.title,
    required this.weightG,
    this.last,
    this.editing,
  });

  final String title;
  final int? weightG;

  /// 新增时用上一条记录做默认值
  final ExerciseRecord? last;
  final ExerciseRecord? editing;

  @override
  State<_ExerciseSheet> createState() => _ExerciseSheetState();
}

class _ExerciseSheetState extends State<_ExerciseSheet> {
  static const _presets = [15, 30, 45, 60];
  final _repo = const ExerciseRepository();

  late final ExerciseRecord? _seed = widget.editing ?? widget.last;
  late ExerciseType _type = _seed?.type ?? ExerciseType.walk;
  late int? _customId = _seed?.customId;
  late int _minutes = _seed?.minutes ?? 30;
  late Intensity _intensity = _seed?.intensity ?? Intensity.medium;
  late DateTime _day = _dateOnly(widget.editing?.startedAt ?? DateTime.now());
  late final _noteController = TextEditingController(
    text: widget.editing?.note ?? '',
  );

  /// 用户手填的热量；null 表示用自动算的
  late int? _manualKcal = widget.editing?.kcalManual == true
      ? widget.editing!.kcal
      : null;

  List<CustomExercise> _customs = const [];
  String? _error;
  bool _saving = false;

  static DateTime _dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

  @override
  void initState() {
    super.initState();
    _loadCustoms();
  }

  Future<void> _loadCustoms() async {
    final list = await _repo.customs();
    if (!mounted) return;
    setState(() {
      _customs = list;
      // 选中的自定义运动已经被移除了，就退回普通类型
      if (_customId != null && !list.any((c) => c.id == _customId)) {
        _customId = null;
      }
    });
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  CustomExercise? get _custom =>
      _customs.where((c) => c.id == _customId).firstOrNull;

  /// 今天记的用当前时刻；补记以前的，用那天中午，避免落到奇怪的时间
  DateTime get _startedAt {
    final e = widget.editing;
    if (e != null && _dateOnly(e.startedAt) == _day) return e.startedAt;
    final now = DateTime.now();
    if (_day == _dateOnly(now)) {
      return now.subtract(Duration(minutes: _minutes));
    }
    return DateTime(_day.year, _day.month, _day.day, 12);
  }

  /// 自动值：自定义运动按它保存的热量算，内置运动按 MET 公式估
  int? get _autoKcal {
    final c = _custom;
    if (c != null) return c.kcalFor(_minutes);
    return estimateKcal(_type, _intensity, _minutes, widget.weightG);
  }

  int? get _kcal => _manualKcal ?? _autoKcal;

  void _selectType(ExerciseType t) => setState(() {
    _type = t;
    _customId = null;
    _error = null;
  });

  void _selectCustom(CustomExercise c) => setState(() {
    _customId = c.id;
    _type = ExerciseType.other;
    // 按次计的运动通常时长固定，不改用户已选的时长
    _error = null;
  });

  Future<void> _customMinutes() async {
    final v = await showDialog<int>(
      context: context,
      builder: (_) => _IntDialog(
        title: '运动时长',
        unit: '分钟',
        hint: '例如 20',
        initial: _presets.contains(_minutes) ? null : _minutes,
        min: ExerciseLimits.minMinutes,
        max: ExerciseLimits.maxMinutes,
      ),
    );
    if (v != null && mounted) {
      setState(() {
        _minutes = v;
        _error = null;
      });
    }
  }

  Future<void> _editKcal() async {
    final r = await showDialog<({int? value})>(
      context: context,
      builder: (_) => _IntDialog(
        title: '这次消耗多少',
        unit: 'kcal',
        hint: _autoKcal == null ? '例如 200' : '估算 $_autoKcal',
        note: '手表、器械上显示的数字可以直接填在这里。',
        initial: _manualKcal,
        min: 0,
        max: ExerciseLimits.maxKcal,
        clearLabel: _manualKcal == null ? null : '改回自动',
        wrap: true,
      ),
    );
    if (r != null && mounted) setState(() => _manualKcal = r.value);
  }

  Future<void> _newCustom() async {
    final created = await showLLSheet<CustomExercise>(
      context,
      builder: (_) => const _CustomExerciseSheet(),
    );
    if (created == null || !mounted) return;
    await _loadCustoms();
    _selectCustom(created);
  }

  Future<void> _manageCustom(CustomExercise c) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('移除“${c.name}”？'),
        content: const Text('以后不会出现在选项里。已经记过的记录不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (remove != true) return;
    await _repo.archiveCustom(c.id);
    if (_customId == c.id) _customId = null;
    await _loadCustoms();
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
      helpText: '哪天运动的',
    );
    if (picked != null) setState(() => _day = picked);
  }

  Future<void> _save() async {
    if (_type == ExerciseType.other &&
        _customId == null &&
        _noteController.text.trim().isEmpty) {
      setState(() => _error = '给这项运动起个名字');
      return;
    }
    setState(() => _saving = true);
    final note = _customId == null ? _noteController.text : null;
    try {
      final e = widget.editing;
      if (e == null) {
        await _repo.add(
          type: _type,
          minutes: _minutes,
          intensity: _intensity,
          startedAt: _startedAt,
          kcal: _kcal,
          note: note,
          customId: _customId,
          kcalManual: _manualKcal != null,
        );
      } else {
        await _repo.update(
          e.id,
          type: _type,
          minutes: _minutes,
          intensity: _intensity,
          startedAt: _startedAt,
          kcal: _kcal,
          note: note,
          customId: _customId,
          kcalManual: _manualKcal != null,
        );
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

  String get _kcalLine {
    final k = _kcal;
    final time = formatMinutes(_minutes);
    if (_manualKcal != null) return '$time · 消耗 $k kcal（手填）';
    if (_custom != null) return '$time · 消耗约 $k kcal';
    if (k == null) return '$time · 记一次体重后可估算消耗';
    return '$time · 估算消耗约 $k kcal';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = _dateOnly(now);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final isOther = _day != today && _day != yesterday;
    final custom = _custom;
    // 自定义运动的热量已经定好，强度对它没有意义，不显示
    final showIntensity = custom == null;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: LL.title),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.9,
            children: [
              for (final t in ExerciseType.values)
                _TypeTile(
                  label: t.label,
                  icon: t.icon,
                  selected: _customId == null && t == _type,
                  onTap: () => _selectType(t),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text('我的运动', style: LL.caption),
              const Spacer(),
              Pressable(
                onTap: _newCustom,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.add_rounded, size: 16, color: LL.move),
                      SizedBox(width: 2),
                      Text(
                        '新建',
                        style: TextStyle(fontSize: 13, color: LL.move),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_customs.isEmpty)
            const Text(
              '常做的运动可以存下来，连同它的消耗，下次直接选。',
              style: TextStyle(fontSize: 12, color: LL.inkFaint),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in _customs)
                  Pressable(
                    onTap: () => _selectCustom(c),
                    onLongPress: () => _manageCustom(c),
                    semanticLabel: '${c.name}，${c.rateLabel}，长按移除',
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: c.id == _customId ? LL.move : LL.surfaceMuted,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: c.name,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: c.id == _customId
                                    ? Colors.white
                                    : LL.ink,
                              ),
                            ),
                            TextSpan(
                              text: '  ${c.rateLabel}',
                              style: TextStyle(
                                fontSize: 11,
                                color: c.id == _customId
                                    ? const Color(0xCCFFFFFF)
                                    : LL.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          if (_type == ExerciseType.other && custom == null) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _noteController,
              maxLength: 20,
              decoration: const InputDecoration(
                hintText: '叫什么运动？例如 爬山',
                counterText: '',
              ),
            ),
          ],
          const SizedBox(height: 18),
          const Text('时长', style: LL.caption),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final m in _presets) ...[
                Expanded(
                  child: _Seg(
                    label: '$m',
                    selected: _minutes == m,
                    onTap: () => setState(() {
                      _minutes = m;
                      _error = null;
                    }),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _Seg(
                  label: _presets.contains(_minutes) ? '其他' : '$_minutes',
                  selected: !_presets.contains(_minutes),
                  onTap: _customMinutes,
                ),
              ),
            ],
          ),
          if (showIntensity) ...[
            const SizedBox(height: 18),
            const Text('强度', style: LL.caption),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final i in Intensity.values) ...[
                  if (i.index > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _Seg(
                      label: i.label,
                      sub: i.detail,
                      selected: _intensity == i,
                      onTap: () => setState(() => _intensity = i),
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              const Text('日期', style: LL.caption),
              const Spacer(),
              _Chip(
                label: '今天',
                selected: _day == today,
                onTap: () => setState(() => _day = today),
              ),
              const SizedBox(width: 6),
              _Chip(
                label: '昨天',
                selected: _day == yesterday,
                onTap: () => setState(() => _day = yesterday),
              ),
              const SizedBox(width: 6),
              _Chip(
                label: isOther ? '${_day.month}月${_day.day}日' : '其他',
                selected: isOther,
                onTap: _pickDay,
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 结果行本身可以点：点开手填热量
          Pressable(
            onTap: _editKcal,
            semanticLabel: '修改消耗',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: _error == null ? LL.moveSoft : const Color(0xFFFBE9E6),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _error ?? _kcalLine,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _error == null ? LL.move : LL.danger,
                      ),
                    ),
                  ),
                  if (_error == null)
                    const Text(
                      '改',
                      style: TextStyle(fontSize: 13, color: LL.move),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}

/// 整数输入对话框。controller 由自己的 State 管，关闭动画结束后才释放，
/// 避免“dispose 后仍被使用”的报错。
/// wrap 为 true 时返回 (value: x)，允许用 clearLabel 返回 (value: null)。
class _IntDialog extends StatefulWidget {
  const _IntDialog({
    required this.title,
    required this.unit,
    required this.min,
    required this.max,
    this.hint,
    this.note,
    this.initial,
    this.clearLabel,
    this.wrap = false,
  });

  final String title;
  final String unit;
  final int min;
  final int max;
  final String? hint;
  final String? note;
  final int? initial;
  final String? clearLabel;
  final bool wrap;

  @override
  State<_IntDialog> createState() => _IntDialogState();
}

class _IntDialogState extends State<_IntDialog> {
  late final _c = TextEditingController(
    text: widget.initial == null ? '' : '${widget.initial}',
  );
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    final v = int.tryParse(_c.text.trim());
    if (v == null || v < widget.min || v > widget.max) {
      setState(() => _error = '请输入 ${widget.min}–${widget.max}');
      return;
    }
    Navigator.pop(context, widget.wrap ? (value: v) : v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.note != null) ...[
          Text(widget.note!, style: LL.caption),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _c,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _ok(),
          decoration: InputDecoration(
            suffixText: widget.unit,
            hintText: widget.hint,
            errorText: _error,
          ),
        ),
      ],
    ),
    actions: [
      if (widget.clearLabel != null)
        TextButton(
          onPressed: () => Navigator.pop(context, (value: null)),
          child: Text(widget.clearLabel!),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(onPressed: _ok, child: const Text('确定')),
    ],
  );
}

/// 新建自定义运动：名称 + 热量（按分钟或按次）。
/// “用一句话描述，AI 估算”的入口先放着，接入模型后再打开。
class _CustomExerciseSheet extends StatefulWidget {
  const _CustomExerciseSheet();

  @override
  State<_CustomExerciseSheet> createState() => _CustomExerciseSheetState();
}

class _CustomExerciseSheetState extends State<_CustomExerciseSheet> {
  final _name = TextEditingController();
  final _value = TextEditingController();
  KcalMode _mode = KcalMode.perMinute;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final v = double.tryParse(_value.text.trim().replaceAll(',', '.'));
    if (name.isEmpty) {
      setState(() => _error = '填一个名字');
      return;
    }
    final max = _mode == KcalMode.perMinute
        ? ExerciseLimits.maxKcalPerMinute
        : ExerciseLimits.maxKcal.toDouble();
    if (v == null || v <= 0 || v > max) {
      setState(
        () => _error = _mode == KcalMode.perMinute
            ? '每分钟消耗应在 0–30 kcal 之间'
            : '每次消耗应在 0–5000 kcal 之间',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      const repo = ExerciseRepository();
      final id = await repo.addCustom(name, _mode, v);
      if (mounted) {
        Navigator.pop(
          context,
          CustomExercise(id: id, name: name, mode: _mode, value: v),
        );
      }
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
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('新建我的运动', style: LL.title),
      const SizedBox(height: 4),
      const Text('存下来以后，记录时直接选，热量会自动算。', style: LL.caption),
      const SizedBox(height: 16),
      TextField(
        controller: _name,
        autofocus: true,
        maxLength: 20,
        decoration: const InputDecoration(
          hintText: '名称，例如 羽毛球双打',
          counterText: '',
        ),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          for (final m in KcalMode.values) ...[
            if (m.index > 0) const SizedBox(width: 8),
            Expanded(
              child: _Seg(
                label: m.label,
                sub: m == KcalMode.perMinute ? '换时长自动换算' : '不管多久都按这个数',
                selected: _mode == m,
                onTap: () => setState(() {
                  _mode = m;
                  _error = null;
                }),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _value,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          hintText: _mode == KcalMode.perMinute ? '例如 6' : '例如 300',
          suffixText: 'kcal/${_mode == KcalMode.perMinute ? '分钟' : '次'}',
          errorText: _error,
        ),
      ),
      const SizedBox(height: 10),
      // AI 估算入口：未接入模型时如实说明，不假装能用
      Pressable(
        onTap: () => showLLToast(context, '在 设置 → AI 模型 配置好后可用'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: LL.surfaceMuted,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            children: [
              Icon(Icons.edit_note_rounded, size: 20, color: LL.inkFaint),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '用一句话描述，让 AI 估算',
                      style: TextStyle(fontSize: 14, color: LL.inkSoft),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '需要先配置模型。现在可以先手动填。',
                      style: TextStyle(fontSize: 11, color: LL.inkFaint),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('保存')),
    ],
  );
}

class _TypeTile extends StatelessWidget {
  const _TypeTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: label,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: selected ? LL.move : LL.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: selected ? Colors.white : LL.move),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? Colors.white : LL.ink,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// 分段按钮：选中时品类色描边 + 浅底
class _Seg extends StatelessWidget {
  const _Seg({
    required this.label,
    required this.selected,
    required this.onTap,
    this.sub,
  });

  final String label;
  final String? sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: EdgeInsets.symmetric(
        vertical: sub == null ? 11 : 9,
        horizontal: 4,
      ),
      decoration: BoxDecoration(
        color: selected ? LL.moveSoft : LL.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? LL.move : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: selected ? LL.move : LL.ink,
            ),
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(
              sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: LL.inkSoft),
            ),
          ],
        ],
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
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
        color: selected ? LL.move : LL.surfaceMuted,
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
