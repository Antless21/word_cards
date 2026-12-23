import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'course.dart';
import 'course_repository.dart';
import 'learning_progress.dart';
import 'placement.dart';
import 'repository.dart';
import 'settings_service.dart';
import 'theme.dart';
import 'word_store.dart';

export 'placement.dart' show Placement;

Future<void> applyLevel(String level) async {
  if (level == 'A1') return;
  final earlier = levels.take(levels.indexOf(level)).toSet();
  final course = await CourseRepository().load();
  final prefs = SharedPreferencesAsync();
  final Json data = jsonDecode(await prefs.getString(progressKey) ?? '{}');
  final stars = Map<String, int>.from(data['stars'] ?? {});
  for (final unit in course.units) {
    final unitLevel = unit.lessons.first.level ?? 'A1';
    if (earlier.contains(unitLevel)) {
      for (final lesson in unit.lessons) {
        stars.putIfAbsent(lesson.id, () => 0);
      }
    }
  }
  await WordStore.place(earlier);
  await prefs.setString(progressKey, jsonEncode({...data, 'stars': stars}));
}

class Onboarding extends StatefulWidget {
  const Onboarding({super.key, this.replay = false});
  final bool replay;
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int page = 0;
  late String goal = settings.goal ?? 'Для себя';
  late int target = settings.onboarded ? settings.target : 10;
  Placement? test;
  bool busy = false;
  String? selected;
  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось продолжить. Попробуй ещё раз.')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void finish() => run(() async {
    final level = test?.done == true ? test!.level : null;
    if (level != null) await applyLevel(level);
    await settings.update(goal: goal, target: target, level: level);
    if (mounted && widget.replay) Navigator.pop(context, true);
  });
  void answer(String? value) => setState(() {
    test!.submit(value);
    selected = null;
  });

  void beginTest() => run(() async {
    final bank = jsonDecode(await rootBundle.loadString('assets/placement.json')) as List;
    test = Placement(bank.cast<Json>());
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), t = theme.textTheme, c = theme.colorScheme;
    final exam = test;
    Widget title(String s) => Text(s, style: t.headlineMedium, textAlign: TextAlign.center);
    Widget choice(String label, bool active, VoidCallback onTap) => Card(
      color: active ? c.primaryContainer : null,
      child: ListTile(
        title: Text(
          label,
          style: t.titleMedium?.copyWith(color: active ? c.onPrimaryContainer : null),
        ),
        trailing: Icon(
          active ? Icons.check_circle : Icons.circle_outlined,
          color: active ? c.onPrimaryContainer : c.outline,
        ),
        onTap: onTap,
      ),
    );
    Widget action(String label, VoidCallback? onTap) =>
        ChunkyButton(onPressed: busy ? null : onTap, child: Text(label));
    return Scaffold(
      appBar: AppBar(
        leading: page > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: busy
                    ? null
                    : () => setState(() {
                        if (test != null) {
                          test = null;
                          selected = null;
                        } else {
                          page--;
                        }
                      }),
              )
            : null,
        centerTitle: true,
        title: Text(exam == null ? 'Знакомство' : 'Тест уровня'),
      ),
      body: SafeArea(
        child: PageWidth(
          child: Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              key: ValueKey((page, exam?.index)),
              padding: const EdgeInsets.all(Spacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (exam == null) ...[
                    LinearProgressIndicator(value: (page + 1) / 4),
                    Spacing.large,
                    if (page == 0) ...[
                      title('Привет! Давай знакомиться'),
                      Spacing.large,
                      const StatusIcon(Icons.auto_stories_outlined, size: 80),
                      Spacing.medium,
                      const Text(
                        'Будем учить английский по несколько слов в день. Подберём цель и стартовый уровень.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (page == 1) ...[
                      title('Для чего тебе английский?'),
                      Spacing.large,
                      for (final item in ['Путешествия', 'Работа', 'Учёба', 'Для себя'])
                        choice(item, goal == item, () => setState(() => goal = item)),
                    ],
                    if (page == 2) ...[
                      title('Сколько слов в день?'),
                      Spacing.large,
                      for (final n in [5, 10, 20])
                        choice('$n слов', target == n, () => setState(() => target = n)),
                    ],
                    if (page < 3) Spacing.large,
                    if (page < 3)
                      action('Дальше', () => setState(() => page++))
                    else ...[
                      title('С чего начнём?'),
                      const StatusIcon(Icons.route_outlined),
                      Spacing.medium,
                      const Text(
                        'На каждом уровне будет два или три вопроса. Таймера нет.',
                        textAlign: TextAlign.center,
                      ),
                      Spacing.large,
                      action('Пройти тест уровня', beginTest),
                      Spacing.small,
                      OutlinedButton(
                        onPressed: busy ? null : finish,
                        child: const Text('Начать с нуля'),
                      ),
                    ],
                  ] else if (exam.done) ...[
                    StatusIcon(Icons.school_outlined, color: context.palette.accent, size: 72),
                    title('Твой уровень: ${exam.level}'),
                    Spacing.medium,
                    Text(
                      exam.level == 'A1' ? 'Начнём с основ.' : 'Предыдущие разделы будут зачтены без звёзд. Ты сможешь пройти их повторно.',
                      textAlign: TextAlign.center,
                    ),
                    Spacing.large,
                    action('Начать', finish),
                  ] else ...[
                    Text(
                      'Вопрос ${exam.index + 1} · ${exam.current['level']}',
                      style: t.titleMedium,
                    ),
                    Spacing.large,
                    title(exam.current['prompt']),
                    Spacing.medium,
                    Text(
                      exam.current['type'] == 'cloze_choice' ? 'Заполни пропуск' : 'Выбери перевод',
                      textAlign: TextAlign.center,
                    ),
                    Spacing.medium,
                    for (final option in List<String>.from(exam.current['options']))
                      choice(option, selected == option, () => setState(() => selected = option)),
                    Spacing.large,
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: busy ? null : () => answer(null),
                            child: const Text('Не знаю'),
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: action('Дальше', selected == null ? null : () => answer(selected)),
                        ),
                      ],
                    ),
                    Spacing.small,
                    TextButton(
                      onPressed: busy ? null : finish,
                      child: const Text('Пропустить тест'),
                    ),
                    Text(
                      'Уровень можно изменить позже',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
