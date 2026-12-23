import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'effects.dart';
import 'learning_progress.dart';
import 'quest_service.dart';
import 'reminders.dart';
import 'settings_service.dart';
import 'theme.dart';
import 'word_store.dart';
import 'progress_engine.dart';

Future<void> initializeMotivation() async {
  effects.enabled = true;
  final rules = (jsonDecode(await rootBundle.loadString('assets/achievements.json')) as List)
      .cast<Map<String, dynamic>>()
      .map(Achievement.fromJson)
      .toList();
  final progress = await ProgressStore().load();
  await quests.initialize(
    achievements: rules,
    pastDays: progress.activityDays,
    cards: await readStats(),
    lessons: progress.stars.values.where((n) => n > 0).length,
    learned: (await WordStore.load()).values
        .where((p) => p.status == ProgressStatus.learned)
        .length,
  );
}

class MotivationHost extends StatefulWidget {
  const MotivationHost({super.key, required this.child});
  final Widget child;
  @override
  State<MotivationHost> createState() => _Host();
}

class _Host extends State<MotivationHost> with WidgetsBindingObserver {
  Timer? midnight;
  StreamSubscription<String>? notices;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!quests.ready) return;
    notices = quests.notices.stream.listen((message) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1700),
          content: TweenAnimationBuilder<double>(
            tween: Tween(begin: .85, end: 1),
            duration: Motion.time(context, Motion.slow),
            builder: (context, t, child) => Transform.scale(scale: t, child: child),
            child: Row(
              children: [
                MotionEvent(
                  duration: Motion.slow,
                  builder: (t, c) => Stack(
                    clipBehavior: Clip.none,
                    children: [
                      c,
                      Positioned(
                        right: -8,
                        top: -6,
                        child: Transform.scale(
                          scale: 4 * t * (1 - t),
                          child: const Icon(Icons.auto_awesome, size: 16),
                        ),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.emoji_events_rounded,
                    color: Theme.of(context).colorScheme.inversePrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(message)),
              ],
            ),
          ),
        ),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) refresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && quests.ready) refresh();
  }

  Future<void> refresh({bool opening = true}) async {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () => refresh(opening: false),
    );
    await quests.rollover();
    if (settings.reminders) reminders.sync();
    if (opening && await quests.claimSunday() && mounted) {
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ReportScreen()));
    }
  }

  @override
  void dispose() {
    midnight?.cancel();
    notices?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class QuestCard extends StatelessWidget {
  const QuestCard({super.key, this.details = false});
  final bool details;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    return ListenableBuilder(
      listenable: quests,
      builder: (context, _) {
        if (!quests.ready) return const SizedBox.shrink();
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: details
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Квесты')),
                        body: SafeArea(
                          child: PageWidth(
                            child: ListView(
                              padding: Spacing.inset,
                              children: const [QuestCard(details: true)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
            child: Padding(
              padding: Spacing.inset,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.flag_rounded, color: c.primary),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Квесты дня', style: theme.textTheme.titleLarge)),
                      if (!details) const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  for (final q in quests.today) ...[
                    Spacing.medium,
                    Text(switch (q.type) {
                      QuestType.words => 'Верно переведи ${q.target} разных слов',
                      QuestType.lesson => 'Пройди один урок',
                      QuestType.game => 'Сыграй в игру',
                      QuestType.accuracy => 'Набери 90% в раунде карточек',
                    }, style: theme.textTheme.titleSmall),
                    if (details)
                      Text(switch (q.type) {
                        QuestType.words => 'Повторный ответ на то же слово не увеличивает счётчик.',
                        QuestType.lesson => 'Подойдёт и повтор урока на «Пути».',
                        QuestType.game => 'Дойди до результата в любой мини-игре.',
                        QuestType.accuracy => 'Считаются первые ответы до повторения ошибок.',
                      }, style: theme.textTheme.bodySmall),
                    Spacing.small,
                    Row(
                      children: [
                        Expanded(
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey(q.id),
                            tween: Tween(begin: 0, end: (q.progress / q.target).clamp(0, 1)),
                            duration: Motion.time(context, Motion.slow),
                            builder: (_, v, _) => LinearProgressIndicator(value: v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedSwitcher(
                          duration: Motion.time(context, Motion.normal),
                          child: Text(
                            q.done
                                ? 'Получено'
                                : q.type == QuestType.accuracy
                                ? '${q.progress}%'
                                : '${q.progress}/${q.target}',
                            key: ValueKey(q.done),
                            style: theme.textTheme.labelMedium!.copyWith(
                              color: q.done ? context.palette.success : c.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(
                          '  +${q.rewardXp} XP',
                          style: theme.textTheme.labelLarge!.copyWith(
                            color: context.palette.accent,
                          ),
                        ),
                      ],
                    ),
                  ],
                  Spacing.medium,
                  Text(
                    quests.complete ? 'Бонус получен · +25 XP' : 'Все три за день · ещё 25 XP',
                    style: theme.textTheme.titleSmall!.copyWith(color: context.palette.accent),
                  ),
                  if (details) ...[
                    Spacing.small,
                    const Text(
                      'Новые квесты появятся в полночь. Награды начисляются автоматически.',
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Достижения')),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: Spacing.inset,
            children: [
              for (final a in quests.rules)
                Card(
                  child: ListTile(
                    leading: Icon(
                      quests.earned.contains(a.id)
                          ? Icons.emoji_events_rounded
                          : Icons.lock_outline,
                      color: quests.earned.contains(a.id) ? context.palette.accent : c.outline,
                    ),
                    title: Text(a.title),
                    contentPadding: Spacing.inset,
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.description),
                        if (!quests.earned.contains(a.id)) ...[
                          Spacing.small,
                          SmoothProgress(value: quests.progressFor(a) / a.target),
                          Spacing.small,
                          Text(
                            '${quests.progressFor(a)} из ${a.target}',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ],
                      ],
                    ),
                    trailing: quests.earned.contains(a.id)
                        ? Icon(Icons.check_circle, color: context.palette.success)
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final now = quests.week(), previous = quests.week(-1);
    const names = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    String best(WeekSummary w) => w.best == null ? '—' : names[w.best!];
    final theme = Theme.of(context);
    Widget row(String name, String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.md),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(name)),
          Expanded(
            child: Text(
              a,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium!.copyWith(color: context.palette.success),
            ),
          ),
          Expanded(child: Text(b, textAlign: TextAlign.center)),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Итоги недели')),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: Spacing.inset,
            children: [
              StatusIcon(now.sessions > 0 ? Icons.insights_rounded : Icons.event_note_outlined),
              if (now.sessions == 0)
                const Text('На этой неделе занятий пока не было.', textAlign: TextAlign.center),
              Card(
                child: Padding(
                  padding: Spacing.inset,
                  child: Column(
                    children: [
                      row('Неделя', 'Эта', 'Прошлая'),
                      const Divider(),
                      row('Слов выучено', '${now.learned}', '${previous.learned}'),
                      row('Точность', '${now.accuracy}%', '${previous.accuracy}%'),
                      row('Занятий', '${now.sessions}', '${previous.sessions}'),
                      row('Лучший день', best(now), best(previous)),
                    ],
                  ),
                ),
              ),
              Spacing.medium,
              const Text(
                'Неделя начинается в понедельник. Лучший день определяется по сумме ответов и занятий. Учитываются слова, перешедшие в статус «Выучено».',
              ),
              Spacing.large,
              ChunkyButton(onPressed: () => Navigator.pop(context), child: const Text('Готово')),
            ],
          ),
        ),
      ),
    );
  }
}
