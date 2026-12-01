import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'edit_sheets.dart';
import 'profile_repository.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _repository = const ProfileRepository();
  Profile _profile = Profile.empty;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await _repository.load();
    if (mounted) {
      setState(() {
        _profile = p;
        _loading = false;
      });
    }
  }

  /// 每改一项立即保存，不设“保存”按钮，退出也不会丢。
  Future<void> _save(Profile next) async {
    try {
      await _repository.save(next);
      setState(() => _profile = next);
      widget.onChanged();
    } catch (_) {
      if (mounted) showLLToast(context, '保存失败，请重试');
    }
  }

  Profile _copy({
    Object? sex = _keep,
    Object? birthYear = _keep,
    Object? heightMm = _keep,
    Object? activity = _keep,
    Object? dietNote = _keep,
  }) => Profile(
    sex: sex == _keep ? _profile.sex : sex as Sex?,
    birthYear: birthYear == _keep ? _profile.birthYear : birthYear as int?,
    heightMm: heightMm == _keep ? _profile.heightMm : heightMm as int?,
    activity: activity == _keep
        ? _profile.activity
        : activity as ActivityLevel?,
    dietNote: dietNote == _keep ? _profile.dietNote : dietNote as String?,
  );

  Future<void> _editSex() async {
    final r = await pickChoice<Sex>(
      context,
      title: '性别',
      current: _profile.sex,
      choices: const [Choice(Sex.male, '男'), Choice(Sex.female, '女')],
    );
    if (r != null) await _save(_copy(sex: r.value));
  }

  /// 问年龄而不是出生年份：大多数人对年龄更直接。存的是出生年，明年自动 +1。
  Future<void> _editAge() async {
    final year = DateTime.now().year;
    final r = await pickNumber(
      context,
      title: '年龄',
      unit: '岁',
      hint: '例如 25',
      current: _profile.ageIn(year),
      validate: (v) => v < ProfileLimits.minAge || v > ProfileLimits.maxAge
          ? '请输入 6–110 岁'
          : null,
    );
    if (r != null) {
      await _save(
        _copy(birthYear: r.value == null ? null : year - r.value!.toInt()),
      );
    }
  }

  Future<void> _editHeight() async {
    final r = await pickNumber(
      context,
      title: '身高',
      unit: 'cm',
      hint: '例如 170',
      decimal: true,
      current: _profile.heightCm,
      validate: (v) =>
          v < ProfileLimits.minHeightCm || v > ProfileLimits.maxHeightCm
          ? '请输入 80–250 厘米'
          : null,
    );
    if (r != null) {
      await _save(
        _copy(heightMm: r.value == null ? null : (r.value! * 10).round()),
      );
    }
  }

  Future<void> _editActivity() async {
    final r = await pickChoice<ActivityLevel>(
      context,
      title: '平时的活动量',
      current: _profile.activity,
      choices: [
        for (final a in ActivityLevel.values) Choice(a, a.label, a.detail),
      ],
    );
    if (r != null) await _save(_copy(activity: r.value));
  }

  Future<void> _editDiet() async {
    final text = await pickText(
      context,
      title: '饮食习惯与偏好',
      current: _profile.dietNote,
      hint: '例如：不吃香菜；乳糖不耐；工作日中午吃食堂',
      note: '以后给建议时会参考这里。想写多少写多少。',
    );
    if (text != null) await _save(_copy(dietNote: text));
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    final year = DateTime.now().year;
    return Scaffold(
      appBar: AppBar(title: const Text('个人档案')),
      body: _loading
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
              children: [
                const Text(
                  '都是选填。填得越全，目标和建议越贴合你。资料只保存在这台手机上。',
                  style: LL.caption,
                ),
                const SizedBox(height: 16),
                SettingGroup(
                  children: [
                    SettingRow(
                      label: '性别',
                      value: p.sex == null
                          ? '未填写'
                          : (p.sex == Sex.male ? '男' : '女'),
                      placeholder: p.sex == null,
                      onTap: _editSex,
                    ),
                    SettingRow(
                      label: '年龄',
                      value: p.birthYear == null ? '未填写' : '${p.ageIn(year)} 岁',
                      placeholder: p.birthYear == null,
                      onTap: _editAge,
                    ),
                    SettingRow(
                      label: '身高',
                      value: p.heightMm == null
                          ? '未填写'
                          : '${formatHeight(p.heightMm!)} cm',
                      placeholder: p.heightMm == null,
                      onTap: _editHeight,
                    ),
                    SettingRow(
                      label: '活动量',
                      value: p.activity?.label ?? '未填写',
                      placeholder: p.activity == null,
                      onTap: _editActivity,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SettingGroup(
                  title: '饮食',
                  children: [
                    InkWell(
                      onTap: _editDiet,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                (p.dietNote?.isNotEmpty ?? false)
                                    ? p.dietNote!
                                    : '忌口、过敏、口味、作息…',
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.5,
                                  color: (p.dietNote?.isNotEmpty ?? false)
                                      ? LL.ink
                                      : LL.inkFaint,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: LL.inkFaint,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('体重在“记录”里单独记，这里不重复填写。', style: LL.caption),
              ],
            ),
    );
  }
}

const _keep = Object();
