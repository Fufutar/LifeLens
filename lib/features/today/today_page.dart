import 'package:flutter/material.dart';

const homeInk = Color(0xFF173F34);
const homePaper = Color(0xFFF4F3ED);

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.onSettings,
    required this.onAssistant,
    required this.onManualRecord,
    required this.onWaterRecord,
    required this.waterTotalMl,
  });

  final VoidCallback onSettings;
  final VoidCallback onAssistant;
  final VoidCallback onManualRecord;
  final VoidCallback onWaterRecord;
  final int waterTotalMl;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: homePaper,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            decoration: const BoxDecoration(
              color: homeInk,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
            ),
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'LIFELENS',
                      style: TextStyle(
                        color: Color(0xFFD9E7D8),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 3,
                      ),
                    ),
                    IconButton(
                      tooltip: '设置',
                      onPressed: onSettings,
                      icon: const Icon(
                        Icons.tune_rounded,
                        color: Color(0xFFE8F1E7),
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF285849),
                        minimumSize: const Size(48, 48),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 19),
                const Text(
                  '今天想记下什么？',
                  style: TextStyle(
                    color: Color(0xFFF5F6EA),
                    fontSize: 29,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 13),
                const Text(
                  '一句话可以同时记饮食、饮水和运动。\n保存前会让你检查。',
                  style: TextStyle(
                    color: Color(0xFFC8DCCC),
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 22),
                Material(
                  color: const Color(0xFFF8F8F0),
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    key: const Key('assistant-entry'),
                    onTap: onAssistant,
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                      width: double.infinity,
                      height: 126,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 15, 13, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              '例如：早餐两个鸡蛋、一杯牛奶…',
                              style: TextStyle(
                                color: Color(0xFF79887D),
                                fontSize: 13,
                              ),
                            ),
                            Row(
                              children: [
                                const Icon(
                                  Icons.mic_none_rounded,
                                  size: 22,
                                  color: Color(0xFF416F59),
                                ),
                                const SizedBox(width: 9),
                                const Expanded(
                                  child: Text(
                                    '智能记录即将开放',
                                    style: TextStyle(
                                      color: Color(0xFF718478),
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDDEBAE),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.arrow_upward_rounded,
                                    color: Color(0xFF194333),
                                    size: 22,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    _ExampleChip(label: '早上吃了…', onTap: onAssistant),
                    _ExampleChip(label: '今天喝了…', onTap: onAssistant),
                    _ExampleChip(label: '刚运动完', onTap: onAssistant),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '或者，手动添加',
                  style: TextStyle(
                    color: Color(0xFF26372D),
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  waterTotalMl == 0
                      ? '选择一项，开始今天的第一笔记录'
                      : '今天已喝水 $waterTotalMl 毫升',
                  style: const TextStyle(
                    color: Color(0xFF758479),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 14),
                GridView.count(
                  padding: EdgeInsets.zero,
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.85,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _RecordTile(
                      label: '饮食',
                      icon: Icons.restaurant_outlined,
                      background: const Color(0xFFE9E8CF),
                      foreground: const Color(0xFF60613E),
                      onTap: onManualRecord,
                    ),
                    _RecordTile(
                      label: '饮水',
                      icon: Icons.water_drop_outlined,
                      background: const Color(0xFFDFECE9),
                      foreground: const Color(0xFF315F60),
                      onTap: onWaterRecord,
                    ),
                    _RecordTile(
                      label: '运动',
                      icon: Icons.directions_run_rounded,
                      background: const Color(0xFFEEE1D7),
                      foreground: const Color(0xFF805743),
                      onTap: onManualRecord,
                    ),
                    _RecordTile(
                      label: '睡眠',
                      icon: Icons.dark_mode_outlined,
                      background: const Color(0xFFE6E4EF),
                      foreground: const Color(0xFF5D587A),
                      onTap: onManualRecord,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  '手动记录无需配置模型，智能记录接入后会在上方开放。',
                  style: TextStyle(color: Color(0xFF7D887B), fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExampleChip extends StatelessWidget {
  const _ExampleChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
    label: Text(label),
    onPressed: onTap,
    labelStyle: const TextStyle(color: Color(0xFFDCEADD), fontSize: 11),
    backgroundColor: const Color(0xFF285D4A),
    side: const BorderSide(color: Color(0xFF78A087)),
    padding: const EdgeInsets.symmetric(horizontal: 2),
    visualDensity: VisualDensity.compact,
  );
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: background,
    borderRadius: BorderRadius.circular(17),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: foreground, size: 24),
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
