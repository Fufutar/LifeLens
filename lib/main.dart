import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'features/today/today_page.dart';
import 'features/water/water_page.dart';
import 'features/water/water_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final waterTotal = await const WaterRepository().totalForDay(DateTime.now());
  runApp(LifeLensApp(initialWaterTotalMl: waterTotal));
}

class LifeLensApp extends StatelessWidget {
  const LifeLensApp({super.key, this.initialWaterTotalMl = 0});

  final int initialWaterTotalMl;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LifeLens',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B6249)),
      scaffoldBackgroundColor: homePaper,
    ),
    home: HomeShell(initialWaterTotalMl: initialWaterTotalMl),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.initialWaterTotalMl});

  final int initialWaterTotalMl;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int selectedIndex = 0;
  late int waterTotalMl = widget.initialWaterTotalMl;
  static const titles = ['今日', '记录', '趋势', 'AI 助手'];

  void openSettings() =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));

  Future<void> refreshWaterTotal() async {
    final total = await const WaterRepository().totalForDay(DateTime.now());
    if (mounted) setState(() => waterTotalMl = total);
  }

  void openWater() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WaterPage(onChanged: refreshWaterTotal),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isToday = selectedIndex == 0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: isToday ? homeInk : homePaper,
        statusBarIconBrightness: isToday ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: homePaper,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: isToday ? homeInk : homePaper,
        appBar: isToday
            ? null
            : AppBar(
                title: Text(titles[selectedIndex]),
                backgroundColor: homePaper,
                actions: [
                  IconButton(
                    tooltip: '设置',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: openSettings,
                  ),
                ],
              ),
        body: SafeArea(
          top: isToday,
          bottom: false,
          child: IndexedStack(
            index: selectedIndex,
            children: [
              TodayPage(
                onSettings: openSettings,
                onAssistant: () => setState(() => selectedIndex = 3),
                onManualRecord: () => setState(() => selectedIndex = 1),
                onWaterRecord: openWater,
                waterTotalMl: waterTotalMl,
              ),
              RecordsPage(onWaterRecord: openWater),
              const TrendsPage(),
              const AssistantPage(),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            height: 67,
            decoration: const BoxDecoration(
              color: homePaper,
              border: Border(top: BorderSide(color: Color(0xFFDCE3DA))),
            ),
            child: Row(
              children: [
                _NavItem(
                  icon: Icons.home_outlined,
                  label: '今日',
                  selected: selectedIndex == 0,
                  onTap: () => setState(() => selectedIndex = 0),
                ),
                _NavItem(
                  icon: Icons.format_list_bulleted_rounded,
                  label: '记录',
                  selected: selectedIndex == 1,
                  onTap: () => setState(() => selectedIndex = 1),
                ),
                _NavItem(
                  icon: Icons.show_chart_rounded,
                  label: '趋势',
                  selected: selectedIndex == 2,
                  onTap: () => setState(() => selectedIndex = 2),
                ),
                _NavItem(
                  icon: Icons.auto_awesome_outlined,
                  label: '助手',
                  selected: selectedIndex == 3,
                  onTap: () => setState(() => selectedIndex = 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 23,
              color: selected
                  ? const Color(0xFF1B6249)
                  : const Color(0xFF7C8880),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? const Color(0xFF1B6249)
                    : const Color(0xFF7C8880),
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class RecordsPage extends StatelessWidget {
  const RecordsPage({super.key, required this.onWaterRecord});

  final VoidCallback onWaterRecord;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const Text(
        '生活记录',
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      const Text('选择项目，查看和添加今天的记录。'),
      const SizedBox(height: 24),
      const InfoCard(
        icon: Icons.restaurant_menu,
        title: '饮食',
        detail: '食物与份量 · 开发中',
      ),
      InkWell(
        onTap: onWaterRecord,
        child: const InfoCard(
          icon: Icons.water_drop_outlined,
          title: '饮水',
          detail: '添加、查看和删除饮水记录',
        ),
      ),
      const InfoCard(
        icon: Icons.directions_run,
        title: '运动',
        detail: '类型与时长 · 开发中',
      ),
      const InfoCard(
        icon: Icons.bedtime_outlined,
        title: '睡眠',
        detail: '入睡与起床时间 · 开发中',
      ),
      InfoCard(
        icon: Icons.monitor_weight_outlined,
        title: '体重',
        detail: '体重变化',
      ),
    ],
  );
}

class TrendsPage extends StatelessWidget {
  const TrendsPage({super.key});

  @override
  Widget build(BuildContext context) => const EmptyPage(
    icon: Icons.insights_outlined,
    title: '趋势从记录开始',
    detail: '本地记录功能完成后，这里会显示日、周、月变化。',
  );
}

class AssistantPage extends StatelessWidget {
  const AssistantPage({super.key});

  @override
  Widget build(BuildContext context) => const EmptyPage(
    icon: Icons.auto_awesome_outlined,
    title: 'AI 助手',
    detail: '本地记录完成后，再接入你选择的模型与自然语言操作。',
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('设置')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: const [
        InfoCard(icon: Icons.person_outline, title: '个人档案', detail: '下一阶段接入'),
        InfoCard(icon: Icons.flag_outlined, title: '健康目标', detail: '下一阶段接入'),
        InfoCard(
          icon: Icons.smart_toy_outlined,
          title: 'AI 模型',
          detail: '后续阶段接入',
        ),
        InfoCard(
          icon: Icons.storage_outlined,
          title: '数据与备份',
          detail: '后续阶段接入',
        ),
      ],
    ),
  );
}

class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(detail),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class EmptyPage extends StatelessWidget {
  const EmptyPage({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 20),
          Text(
            title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(detail, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
