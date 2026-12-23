part of 'main.dart';

int get dailyTarget => settings.target;

Set<String> practicedToday(Map<String, WordStats> stats, DateTime today) => {
  for (final entry in stats.entries)
    if (DateUtils.isSameDay(entry.value.lastPracticed?.toLocal(), today))
      entry.key.substring(entry.key.indexOf(':') + 1),
};

String wordCount(int n, {bool phrases = false}) {
  final plural = phrases ? 'фраз' : 'слов';
  final unit = switch (n % 100) {
    >= 11 && <= 14 => plural,
    _ => switch (n % 10) {
      1 => phrases ? 'фраза' : 'слово',
      2 || 3 || 4 => phrases ? 'фразы' : 'слова',
      _ => plural,
    },
  };
  return '$n $unit';
}

class _Home extends StatefulWidget {
  const _Home({required this.active});
  final bool active;
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> with WidgetsBindingObserver {
  Set<String> today = {};
  int streak = 0;
  int? displayedDay;
  void changeDay() {
    if (displayedDay != quests.day) refresh();
  }

  List<(Word, WordProgress)> weak = [];
  @override
  void didUpdateWidget(_Home oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) refresh();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    quests.addListener(changeDay);
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    quests.removeListener(changeDay);
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final stats = await readStats();
      final rows = await WordStore.weak();
      final progress = await ProgressStore().load(cards: stats);
      if (mounted) {
        setState(() {
          today = practicedToday(stats, DateTime.now());
          streak = progress.streak;
          displayedDay = quests.day;
          weak = rows;
        });
      }
    } catch (e) {
      debugPrint('Daily progress: $e');
    }
  }

  Future<void> open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final text = theme.textTheme;
    final remaining = max(0, dailyTarget - today.length);

    Widget tile(String title, String subtitle, IconData icon, Color accent, Widget page) => Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => open(page),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .11),
                  borderRadius: Spacing.corners,
                ),
                child: Icon(icon, color: accent, size: 26),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: text.titleMedium),
                    Text(subtitle, style: text.bodySmall),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg, vertical: Spacing.lg),
            children: [
              Row(
                children: [
                  Expanded(child: Text('Привет!', style: text.headlineLarge)),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.palette.accentSurface,
                      borderRadius: Spacing.round,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.md,
                        vertical: Spacing.sm,
                      ),
                      child: Row(
                        children: [
                          MotionEvent(
                            key: ValueKey(streak),
                            play: streak > 0,
                            duration: Motion.slow,
                            builder: (t, child) => Opacity(
                              opacity: .78 + .22 * cos(t * pi * 4),
                              child: Transform.scale(scale: 1 + .16 * sin(t * pi), child: child),
                            ),
                            child: Icon(
                              Icons.local_fire_department_rounded,
                              color: context.palette.gold,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: Spacing.sm),
                          Text(
                            dayCount(streak),
                            style: text.labelLarge!.copyWith(color: context.palette.accent),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Spacing.medium,
              if (settings.goal != null) ...[
                Text(
                  '${settings.goal} · ${settings.level} · цель ${wordCount(dailyTarget)}',
                  style: text.titleMedium,
                ),
                Spacing.small,
              ],
              ChunkyButton(
                onPressed: () => open(
                  RoundSetup(
                    mode: PracticeMode.levels,
                    daily: true,
                    practiced: today,
                    initialCount: remaining == 0 ? dailyTarget : remaining,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: Spacing.lg, vertical: Spacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Учить', style: text.headlineLarge!.copyWith(color: c.onPrimary)),
                          Spacing.small,
                          Text(
                            remaining == 0
                                ? 'Цель на сегодня выполнена'
                                : '${wordCount(remaining)} на сегодня',
                            style: text.bodyLarge!.copyWith(color: c.onPrimary),
                          ),
                          Spacing.medium,
                          Icon(Icons.arrow_forward_rounded, size: 28, color: c.onPrimary),
                        ],
                      ),
                    ),
                    const Flexible(
                      fit: FlexFit.loose,
                      child: Align(alignment: Alignment.centerRight, child: _CardStack()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              tile(
                'Практика',
                'По уровням и темам',
                Icons.layers_rounded,
                c.primary,
                const PracticeScreen(),
              ),
              if (weak.isNotEmpty) ...[
                Spacing.medium,
                tile(
                  'Слабые слова',
                  wordCount(weak.length),
                  Icons.replay_rounded,
                  context.palette.accent,
                  WeakScreen(weak),
                ),
              ],
              Spacing.medium,
              const QuestCard(),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardStack extends StatelessWidget {
  const _CardStack();
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget sheet(double angle, double x, Color color, {Widget? child}) => Transform.translate(
      offset: Offset(x, 0),
      child: Transform.rotate(
        angle: angle,
        child: Container(
          width: 80,
          height: 104,
          decoration: BoxDecoration(
            color: color,
            borderRadius: Spacing.corners,
            boxShadow: [
              BoxShadow(
                color: c.shadow.withValues(alpha: .13),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
    return ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 152,
          height: 128,
          child: Stack(
            alignment: Alignment.center,
            children: [
              sheet(-.28, -17, c.onPrimary.withValues(alpha: .46)),
              sheet(
                .16,
                9,
                c.onPrimary,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      top: -4,
                      right: 8,
                      child: Icon(Icons.bookmark_rounded, size: 24, color: c.primary),
                    ),
                    Text(
                      'Aa',
                      style: Theme.of(context).textTheme.headlineLarge!.copyWith(color: c.primary),
                    ),
                    Positioned(
                      bottom: 19,
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: c.primary.withValues(alpha: .28),
                          borderRadius: Spacing.round,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: Icon(Icons.auto_awesome, color: c.onPrimary, size: 24),
              ),
              Positioned(
                bottom: 4,
                left: 0,
                child: Icon(Icons.star_rounded, color: c.onPrimary, size: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WeakScreen extends StatelessWidget {
  const WeakScreen(this.rows, {super.key});
  final List<(Word, WordProgress)> rows;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Слабые слова')),
    body: SafeArea(
      child: PageWidth(
        child: Column(
          children: [
            const Text('Ошибки за последние 30 дней'),
            Expanded(
              child: ListView(
                children: [
                  for (final (word, p) in rows)
                    ListTile(
                      title: Text(word.en.first),
                      subtitle: Text(
                        '${word.ru.join(', ')} · Ошибок — ${p.recent(DateTime.now())}',
                      ),
                      trailing: Text(
                        p.status.label,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: context.palette.textSecondary),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: Spacing.inset,
              child: ChunkyButton(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => WordCards(
                        title: 'Слабые слова',
                        personal: false,
                        deck: [for (final row in rows) row.$1],
                        count: rows.length,
                        fromEnglish: settings.fromEnglish,
                      ),
                    ),
                  );
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Тренировать'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
