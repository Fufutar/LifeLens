import 'package:flutter/material.dart';

void main() => runApp(const LifeLensApp());

class LifeLensApp extends StatelessWidget {
  const LifeLensApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LifeLens',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF168A72)),
      scaffoldBackgroundColor: const Color(0xFFF8FAF7),
    ),
    home: const HomeShell(),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int selectedIndex = 0;
  static const titles = ['今日', '记录', '趋势', 'AI 助手'];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(titles[selectedIndex]),
      actions: [
        IconButton(
          tooltip: '设置',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
        ),
      ],
    ),
    body: SafeArea(
      child: IndexedStack(
        index: selectedIndex,
        children: const [
          TodayPage(),
          RecordsPage(),
          TrendsPage(),
          AssistantPage(),
        ],
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: selectedIndex,
      onDestinationSelected: (index) => setState(() => selectedIndex = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.today_outlined), label: '今日'),
        NavigationDestination(
          icon: Icon(Icons.edit_note_outlined),
          label: '记录',
        ),
        NavigationDestination(icon: Icon(Icons.insights_outlined), label: '趋势'),
        NavigationDestination(
          icon: Icon(Icons.auto_awesome_outlined),
          label: 'AI 助手',
        ),
      ],
    ),
  );
}

class TodayPage extends StatelessWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: const [
      Text(
        '你好，今天也照顾好自己。',
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
      ),
      SizedBox(height: 8),
      Text('从记录一件小事开始。'),
      SizedBox(height: 24),
      InfoCard(
        icon: Icons.restaurant_outlined,
        title: '饮食',
        detail: '今天还没有饮食记录',
      ),
      InfoCard(
        icon: Icons.water_drop_outlined,
        title: '饮水',
        detail: '今天还没有饮水记录',
      ),
      InfoCard(
        icon: Icons.directions_run_outlined,
        title: '运动',
        detail: '今天还没有运动记录',
      ),
      InfoCard(icon: Icons.bedtime_outlined, title: '睡眠', detail: '还没有睡眠记录'),
    ],
  );
}

class RecordsPage extends StatelessWidget {
  const RecordsPage({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: const [
      Text('生活记录', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
      SizedBox(height: 8),
      Text('饮食、饮水、运动、睡眠与体重的手动录入将在下一阶段接入。'),
      SizedBox(height: 24),
      InfoCard(icon: Icons.restaurant_menu, title: '饮食', detail: '食物与份量'),
      InfoCard(icon: Icons.water_drop_outlined, title: '饮水', detail: '每次饮水量'),
      InfoCard(icon: Icons.directions_run, title: '运动', detail: '类型与时长'),
      InfoCard(icon: Icons.bedtime_outlined, title: '睡眠', detail: '入睡与起床时间'),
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
