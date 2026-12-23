import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'features/assistant/assistant_page.dart';
import 'features/assistant/assistant_config.dart';
import 'features/assistant/assistant_config_store.dart';
import 'features/assistant/lens_persona.dart';
import 'features/assistant/memory_page.dart';
import 'features/assistant/persona_page.dart';
import 'features/assistant/usage_page.dart';
import 'features/assistant/usage_repository.dart';
import 'features/exercise/exercise_page.dart';
import 'features/food/food_page.dart';
import 'features/food/food_repository.dart';
import 'features/exercise/exercise_repository.dart';
import 'features/profile/goal_repository.dart';
import 'features/profile/goals_page.dart';
import 'features/profile/data_backup_page.dart';
import 'features/profile/demo_data_seeder.dart';
import 'features/profile/profile_page.dart';
import 'features/profile/profile_repository.dart';
import 'features/sleep/sleep_page.dart';
import 'features/sleep/sleep_repository.dart';
import 'features/today/today_page.dart';
import 'features/trends/trends_page.dart';
import 'features/water/water_page.dart';
import 'features/water/water_repository.dart';
import 'features/weight/weight_page.dart';
import 'features/weight/weight_repository.dart';
import 'ui/tokens.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 一次性导入近 21 天体验与答辩演示数据（幂等，已导入过会自动跳过，不碰 API Key/形象）
  await DemoDataSeeder.seedOnceIfNeeded();
  final waterTotal = await const WaterRepository().totalForDay(DateTime.now());
  final weights = await const WeightRepository().recent(limit: 1);
  // 内置食物库按版本号导入，版本没变时直接跳过；放在后台，不阻塞首屏
  const FoodRepository().ensureBuiltin().ignore();
  runApp(
    LifeLensApp(
      initialWaterTotalMl: waterTotal,
      initialWeight: weights.isEmpty ? null : weights.first,
    ),
  );
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: LL.brand,
    surface: LL.paper,
  ).copyWith(primary: LL.brand);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: LL.paper,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: LL.paper,
      surfaceTintColor: Colors.transparent,
      foregroundColor: LL.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      // 返回箭头后标题紧跟，不留 Material 默认的大空隙
      titleSpacing: 0,
      titleTextStyle: TextStyle(
        color: LL.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: LL.brand,
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: LL.surfaceMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: LL.brand, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: LL.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}

class LifeLensApp extends StatelessWidget {
  const LifeLensApp({
    super.key,
    this.initialWaterTotalMl = 0,
    this.initialWeight,
  });

  final int initialWaterTotalMl;
  final WeightRecord? initialWeight;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LifeLens',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    // 时间、日期选择器等系统控件用中文
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: HomeShell(
      initialWaterTotalMl: initialWaterTotalMl,
      initialWeight: initialWeight,
    ),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.initialWaterTotalMl,
    this.initialWeight,
  });

  final int initialWaterTotalMl;
  final WeightRecord? initialWeight;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int selectedIndex = 0;
  late int waterTotalMl = widget.initialWaterTotalMl;
  late WeightRecord? latestWeight = widget.initialWeight;
  Goals goals = Goals.empty;
  SleepRecord? lastSleep;
  List<ExerciseRecord> todayExercise = const [];
  List<MealItem> todayMeals = const [];
  int trendsVersion = 0;
  int assistantConfigVersion = 0;

  void select(int index) {
    if (index == selectedIndex) return;
    HapticFeedback.selectionClick();
    // 趋势页只在数据变化时（refresh 里 trendsVersion++）重新计算，切页本身不重查
    setState(() => selectedIndex = index);
  }

  @override
  void initState() {
    super.initState();
    refresh();
  }

  void openSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsPage(
        onChanged: refresh,
        onAssistantConfigChanged: () {
          if (mounted) setState(() => assistantConfigVersion++);
        },
        onOpenAssistant: () => select(3),
      ),
    ),
  );

  Future<void> refresh() async {
    final int total;
    final List<WeightRecord> weights;
    final Goals g;
    final List<SleepRecord> sleeps;
    final List<ExerciseRecord> exercise;
    final List<MealItem> meals;
    try {
      total = await const WaterRepository().totalForDay(DateTime.now());
      weights = await const WeightRepository().recent(limit: 1);
      g = await const GoalRepository().load();
      sleeps = await const SleepRepository().recent(limit: 1);
      exercise = await const ExerciseRepository().forDay(DateTime.now());
      meals = await const FoodRepository().itemsForDay(DateTime.now());
    } catch (_) {
      // 读取失败时保留当前显示，不让首页崩掉
      return;
    }
    if (mounted) {
      setState(() {
        goals = g;
        lastSleep = sleeps.firstOrNull;
        todayExercise = exercise;
        todayMeals = meals;
        // 目标变了，趋势页的参考线也要跟着变
        trendsVersion++;
        waterTotalMl = total;
        latestWeight = weights.isEmpty ? null : weights.first;
      });
    }
  }

  void openWater() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => WaterPage(onChanged: refresh)),
  );

  void openWeight() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => WeightPage(onChanged: refresh)),
  );

  void openSleep() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => SleepPage(onChanged: refresh)),
  );

  void openFood([Meal? meal]) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FoodPage(onChanged: refresh, initialMeal: meal),
    ),
  );

  void openExercise() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ExercisePage(onChanged: refresh)),
  );

  void openGoals() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GoalsPage(
        onChanged: refresh,
        onAskAssistant: () => select(3),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pages = [
      TodayPage(
        onSettings: openSettings,
        onAssistant: () => select(3),
        onGoals: openGoals,
        onWaterRecord: openWater,
        onWeightRecord: openWeight,
        onSleepRecord: openSleep,
        onExerciseRecord: openExercise,
        onFoodRecord: openFood,
        onDataChanged: refresh,
        waterTotalMl: waterTotalMl,
        goals: goals,
        latestWeight: latestWeight,
        lastSleep: lastSleep,
        todayExercise: todayExercise,
        todayMeals: todayMeals,
      ),
      RecordsPage(
        onSettings: openSettings,
        onWaterRecord: openWater,
        onWeightRecord: openWeight,
        onSleepRecord: openSleep,
        onExerciseRecord: openExercise,
        onFoodRecord: openFood,
        waterTotalMl: waterTotalMl,
        latestWeight: latestWeight,
        lastSleep: lastSleep,
        todayExerciseMinutes: todayExercise.fold(0, (s, r) => s + r.minutes),
        todayKcal: todayMeals.fold(0.0, (s, i) => s + (i.nutrients.kcal ?? 0)),
      ),
      TrendsPage(dataVersion: trendsVersion, onSettings: openSettings),
      AssistantPage(
        onSettings: openSettings,
        onDataChanged: refresh,
        configVersion: assistantConfigVersion,
      ),
    ];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: LL.surface,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          // 各页只在第一次打开时建一次，之后保留状态，切换只做淡入。
          // 以前用 AnimatedSwitcher：切换的 220ms 里新旧两页同时完整布局，
          // 趋势页还每次重建、重新查库，所以切过去会卡。
          child: _TabStack(index: selectedIndex, children: pages),
        ),
        bottomNavigationBar: _NavBar(selected: selectedIndex, onSelect: select),
      ),
    );
  }
}

/// 底栏四页：第一次切到某页时才建它，之后一直保留；当前页 160ms 淡入。
/// 不可见的页用 Offstage + TickerMode 停掉，不布局、不绘制、不跑动画。
class _TabStack extends StatefulWidget {
  const _TabStack({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_TabStack> createState() => _TabStackState();
}

class _TabStackState extends State<_TabStack>
    with SingleTickerProviderStateMixin {
  late final Set<int> _built = {widget.index};
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    value: 1,
  );
  late final _curve = CurvedAnimation(parent: _fade, curve: Curves.easeOut);

  @override
  void didUpdateWidget(covariant _TabStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _built.add(widget.index);
      _fade.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (var i = 0; i < widget.children.length; i++)
        if (_built.contains(i))
          Offstage(
            offstage: i != widget.index,
            child: TickerMode(
              enabled: i == widget.index,
              // 结构必须固定：每页都套 FadeTransition，只换动画，
              // 否则切换时包装层增减会让页面状态丢失
              child: FadeTransition(
                opacity: i == widget.index ? _curve : kAlwaysCompleteAnimation,
                child: widget.children[i],
              ),
            ),
          ),
    ],
  );
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  static const _items = [
    (Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, '今日'),
    (Icons.event_note_outlined, Icons.event_note_rounded, '记录'),
    (Icons.insights_outlined, Icons.insights_rounded, '趋势'),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, '助手'),
  ];

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: LL.surface,
      boxShadow: [
        BoxShadow(
          color: Color(0x0D1F2A24),
          blurRadius: 16,
          offset: Offset(0, -4),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 64,
        child: Row(
          children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: Semantics(
                  selected: selected == i,
                  button: true,
                  label: _items[i].$3,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelect(i),
                    child: _NavItem(
                      icon: selected == i ? _items[i].$2 : _items[i].$1,
                      label: _items[i].$3,
                      selected: selected == i,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: selected ? 56 : 40,
        height: 30,
        decoration: BoxDecoration(
          color: selected ? LL.brandSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Icon(icon, size: 22, color: selected ? LL.brand : LL.inkFaint),
      ),
      const SizedBox(height: 3),
      AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 220),
        style: TextStyle(
          fontSize: 11,
          color: selected ? LL.brand : LL.inkFaint,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
        child: Text(label),
      ),
    ],
  );
}

class RecordsPage extends StatelessWidget {
  const RecordsPage({
    super.key,
    required this.onSettings,
    required this.onWaterRecord,
    required this.onWeightRecord,
    required this.onSleepRecord,
    required this.onExerciseRecord,
    required this.onFoodRecord,
    this.waterTotalMl = 0,
    this.latestWeight,
    this.lastSleep,
    this.todayExerciseMinutes = 0,
    this.todayKcal = 0,
  });

  final VoidCallback onSettings;
  final VoidCallback onWaterRecord;
  final VoidCallback onWeightRecord;
  final VoidCallback onSleepRecord;
  final VoidCallback onExerciseRecord;
  final void Function([Meal? meal]) onFoodRecord;
  final int waterTotalMl;
  final WeightRecord? latestWeight;
  final SleepRecord? lastSleep;
  final int todayExerciseMinutes;
  final double todayKcal;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.only(bottom: 28),
    children: [
      PageHeader(eyebrow: '添加、查看和修改', title: '记录', onSettings: onSettings),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: LL.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _RecordTile(
                    icon: Icons.water_drop_outlined,
                    title: '饮水',
                    value: waterTotalMl == 0 ? '今天还没记' : '今天 $waterTotalMl ml',
                    color: LL.water,
                    background: LL.waterSoft,
                    onTap: onWaterRecord,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _RecordTile(
                    icon: Icons.monitor_weight_outlined,
                    title: '体重',
                    value: latestWeight == null
                        ? '还没有记录'
                        : '最近 ${latestWeight!.label} kg',
                    color: LL.weight,
                    background: LL.weightSoft,
                    onTap: onWeightRecord,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _RecordTile(
                    icon: Icons.bedtime_outlined,
                    title: '睡眠',
                    value: lastSleep == null
                        ? '还没有记录'
                        : '${relativeDay(lastSleep!.wakeAt)} ${formatSleep(lastSleep!.duration)}',
                    color: LL.sleep,
                    background: LL.sleepSoft,
                    onTap: onSleepRecord,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _RecordTile(
                    icon: Icons.directions_run_rounded,
                    title: '运动',
                    value: todayExerciseMinutes == 0
                        ? '今天还没记'
                        : '今天 $todayExerciseMinutes 分钟',
                    color: LL.move,
                    background: LL.moveSoft,
                    onTap: onExerciseRecord,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _RecordTile(
                    icon: Icons.restaurant_rounded,
                    title: '饮食',
                    value: todayKcal == 0
                        ? '今天还没记'
                        : '今天 ${todayKcal.round()} kcal',
                    color: LL.food,
                    background: LL.foodSoft,
                    onTap: onFoodRecord,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(child: SizedBox()),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
    required this.background,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final Color color;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LLCard(
    onTap: onTap,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconBadge(icon: icon, color: color, background: background),
            const Spacer(),
            const Icon(Icons.add_rounded, color: LL.inkFaint),
          ],
        ),
        const SizedBox(height: 18),
        Text(title, style: LL.title),
        const SizedBox(height: 2),
        Text(
          value,
          style: LL.caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.onChanged,
    required this.onAssistantConfigChanged,
    this.onOpenAssistant,
  });

  final VoidCallback onChanged;
  final VoidCallback onAssistantConfigChanged;
  final VoidCallback? onOpenAssistant;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Profile _profile = Profile.empty;
  Goals _goals = Goals.empty;
  AssistantConfig _assistantConfig = AssistantConfig.empty;
  LensPersona _persona = LensPersona.defaults;
  String _usageSummary = '查看 Token 消耗与余额预警';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final Profile p;
    final Goals g;
    final AssistantConfig ai;
    final LensPersona persona;
    String usageSummary = '查看 Token 消耗与余额预警';
    try {
      p = await const ProfileRepository().load();
      g = await const GoalRepository().load();
      ai = await const AssistantConfigStore().load() ?? AssistantConfig.empty;
      persona = await const LensPersonaStore().load();
      final budget = await const UsageRepository().loadBudget();
      final sum = await const UsageRepository().summary();
      final bal = UsageRepository.evaluateBalance(
        budget: budget,
        totalCostCny: sum.totalCostCny,
      );
      if (bal != null) {
        final flag = bal.isLow ? '（低于预警线）' : '';
        usageSummary = '剩余约 ¥${bal.remainingCny.toStringAsFixed(2)}$flag';
      } else if (sum.totalTokens > 0) {
        usageSummary = '累计 ${sum.totalTokens} tokens · 约 ¥${sum.totalCostCny.toStringAsFixed(2)}';
      }
    } catch (_) {
      return;
    }
    if (mounted) {
      setState(() {
        _profile = p;
        _goals = g;
        _assistantConfig = ai;
        _persona = persona;
        _usageSummary = usageSummary;
      });
    }
  }

  void _changed() {
    _load();
    widget.onChanged();
  }

  Future<void> _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  String get _goalSummary {
    final eff = _goals.nutritionFor(DateTime.now());
    final parts = <String>[
      if (_goals.dietPlan != null) _goals.dietPlan!.name,
      if (eff.displayKcal != null) '${eff.displayKcal} kcal',
      if (_goals.type != null) _goals.type!.label,
      if (_goals.targetWeightG != null)
        '${WeightRepository.formatGrams(_goals.targetWeightG!)} kg',
      if (!_goals.waterIsDefault) '饮水 ${_goals.waterMl} ml',
    ];
    return parts.isEmpty ? '未设置' : parts.join(' · ');
  }

  String get _aiModelSummary {
    if (!_assistantConfig.isReady) return '未配置';
    final preset = providerById(_assistantConfig.providerId);
    final label = _assistantConfig.providerId == 'custom'
        ? '自定义模型'
        : preset.label;
    return '$label · ${_assistantConfig.modelId}';
  }

  Future<void> _openAiModel() async {
    final saved = await openAssistantConfigSheet(
      context,
      initial: _assistantConfig,
    );
    if (saved == null) return;
    await const AssistantConfigStore().save(saved);
    if (!mounted) return;
    setState(() => _assistantConfig = saved);
    widget.onAssistantConfigChanged();
  }

  Future<void> _openPersona() async {
    final updated = await Navigator.of(context).push<LensPersona>(
      MaterialPageRoute<LensPersona>(
        builder: (_) => PersonaPage(initial: _persona),
      ),
    );
    if (updated == null || !mounted) return;
    setState(() => _persona = updated);
    widget.onAssistantConfigChanged();
  }

  Future<void> _openUsage() async {
    await _open(UsagePage(onChanged: widget.onAssistantConfigChanged));
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('设置')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(LL.gutter, 4, LL.gutter, 28),
      children: [
        _SettingsGroup(
          title: '我',
          items: [
            InfoCard(
              icon: Icons.person_outline,
              title: '个人档案',
              detail: _profile.summary(DateTime.now().year),
              onTap: () => _open(ProfilePage(onChanged: _changed)),
            ),
            InfoCard(
              icon: Icons.flag_outlined,
              title: '健康目标',
              detail: _goalSummary,
              onTap: () => _open(
                GoalsPage(
                  onChanged: _changed,
                  onAskAssistant: widget.onOpenAssistant == null
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          widget.onOpenAssistant!();
                        },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _SettingsGroup(
          title: '助手与模型',
          items: [
            InfoCard(
              icon: Icons.smart_toy_outlined,
              title: 'AI 模型',
              detail: _aiModelSummary,
              onTap: _openAiModel,
            ),
            InfoCard(
              icon: Icons.face_retouching_natural_outlined,
              title: '助手形象',
              detail: '${_persona.displayName} · ${_persona.hasCustomAvatar ? '自定义头像' : lensPresetById(_persona.presetId).label}',
              onTap: _openPersona,
            ),
            InfoCard(
              icon: Icons.account_balance_wallet_outlined,
              title: '用量与预警',
              detail: _usageSummary,
              onTap: _openUsage,
            ),
            InfoCard(
              icon: Icons.bookmark_outline_rounded,
              title: '长期记忆',
              detail: '查看和管理助手记住的偏好与习惯',
              onTap: () => _open(const MemoryPage()),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _SettingsGroup(
          title: '数据',
          items: [
            InfoCard(
              icon: Icons.storage_outlined,
              title: '数据与备份',
              detail: '存储位置与 21 天体验数据导入',
              onTap: () => _open(DataBackupPage(onDataChanged: _changed)),
            ),
          ],
        ),
      ],
    ),
  );
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.items});

  final String title;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title, style: LL.overline),
      ),
      LLCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LL.rLg),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: LL.line, indent: 68),
                items[i],
              ],
            ],
          ),
        ),
      ),
    ],
  );
}

class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          IconBadge(
            icon: icon,
            color: onTap == null ? LL.inkFaint : LL.brand,
            background: onTap == null ? LL.surfaceMuted : LL.brandSoft,
            size: 38,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: onTap == null ? LL.inkSoft : LL.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: LL.inkFaint),
                ),
              ],
            ),
          ),
          if (onTap != null)
            const Icon(
              Icons.chevron_right_rounded,
              color: LL.inkFaint,
              size: 20,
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
          IconBadge(
            icon: icon,
            color: LL.brand,
            background: LL.brandSoft,
            size: 64,
          ),
          const SizedBox(height: 18),
          Text(title, style: LL.title),
          const SizedBox(height: 6),
          Text(detail, style: LL.caption, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
