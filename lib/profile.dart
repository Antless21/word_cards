part of 'main.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.active, required this.onReset});
  final bool active;
  final VoidCallback onReset;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with WidgetsBindingObserver {
  ProfileStats stats = const ProfileStats();
  bool failed = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void didUpdateWidget(ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.active && state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> refresh() async {
    final request = ++revision;
    try {
      final result = await ProfileStats.load();
      if (mounted && request == revision) {
        setState(() {
          stats = result;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted && request == revision) setState(() => failed = true);
    }
  }

  Future<void> openSettings() async {
    final reset = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    if (mounted && reset == true) {
      widget.onReset();
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final text = theme.textTheme;
    Widget total(IconData icon, String title, String value, Color color) => Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PopIn(
                Icon(icon, size: 26, color: context.palette.gold),
                key: ValueKey(value),
                play: icon == Icons.local_fire_department_rounded,
              ),
              const SizedBox(width: Spacing.sm),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: icon == Icons.bolt_rounded
                      ? XpText(
                          stats.xp,
                          style: text.headlineSmall?.copyWith(color: context.palette.textPrimary),
                        )
                      : Text(
                          value,
                          style: text.headlineSmall?.copyWith(color: context.palette.textPrimary),
                        ),
                ),
              ),
            ],
          ),
          Spacing.small,
          Text(title, style: text.bodySmall, textAlign: TextAlign.center),
        ],
      ),
    );
    Widget metric(String name, String value, IconData icon, Color color) => Expanded(
      child: Card(
        child: Padding(
          padding: Spacing.inset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 22, color: color),
                  const SizedBox(width: Spacing.sm),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value, style: text.headlineSmall),
                    ),
                  ),
                ],
              ),
              Spacing.small,
              Text(name, style: text.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
    Widget pair(Widget left, Widget right) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [left, const SizedBox(width: 12), right],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Профиль'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: Spacing.sm),
            child: IconButton(
              tooltip: 'Настройки',
              onPressed: openSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: Spacing.inset,
            children: [
              if (failed)
                TextButton(
                  onPressed: refresh,
                  child: const Text('Не удалось загрузить прогресс. Повторить'),
                ),
              Card(
                color: c.surfaceContainerLow,
                child: Padding(
                  padding: Spacing.inset,
                  child: Row(
                    children: [
                      total(
                        Icons.local_fire_department_rounded,
                        'Серия',
                        dayCount(stats.streak),
                        context.palette.accent,
                      ),
                      const SizedBox(height: 48, child: VerticalDivider()),
                      total(
                        Icons.bolt_rounded,
                        'Всего опыта',
                        '${stats.xp} XP',
                        context.palette.accent,
                      ),
                    ],
                  ),
                ),
              ),
              Spacing.medium,
              pair(
                metric(
                  'Слов выучено',
                  '${stats.learned}',
                  Icons.check_circle_outline_rounded,
                  context.palette.success,
                ),
                metric('Слов в изучении', '${stats.learning}', Icons.layers_outlined, c.primary),
              ),
              const SizedBox(height: 12),
              pair(
                metric(
                  'Точность за 7 дней',
                  '${stats.accuracy}%',
                  Icons.track_changes_rounded,
                  context.palette.accent,
                ),
                metric(
                  'Пройдено уроков',
                  '${stats.lessons}',
                  Icons.school_outlined,
                  context.palette.success,
                ),
              ),
              Spacing.medium,
              ActivityCalendar(activity: stats.activity),
              Spacing.medium,
              ListTile(
                leading: Icon(Icons.ac_unit, color: c.primary),
                title: Text('Заморозки серии · ${stats.freezes}/2'),
                subtitle: const Text(
                  'Одна за каждые 7 дней занятий подряд. Пропущенный день защищается автоматически.',
                ),
              ),
              ListTile(
                leading: Icon(Icons.emoji_events_rounded, color: context.palette.gold),
                title: const Text('Достижения'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const AchievementsScreen()),
                ),
              ),
              ListTile(
                leading: Icon(Icons.date_range_rounded, color: context.palette.success),
                title: const Text('Итоги недели'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const ReportScreen()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
