import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'course.dart';
import 'effects.dart';
import 'support.dart';
import 'quest_service.dart';
import 'lesson_plan.dart';
import 'word_store.dart';
import 'progress_engine.dart';
import 'repository.dart' show repository;
import 'learning_progress.dart';
import 'lesson_result.dart';
import 'lesson_controller.dart';
import 'theme.dart';
import 'tts_service.dart';
import 'listen_controls.dart';
import 'training.dart' show exampleParts, normalize;

part 'lesson_exercises.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({
    super.key,
    required this.lesson,
    this.onNext,
    this.onSaved,
    this.store,
    this.retryExam,
    this.practice = false,
  });
  final VoidCallback? onNext, retryExam;
  final ValueChanged<LearningProgress>? onSaved;
  final ProgressStore? store;
  final Lesson lesson;
  final bool practice;
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  late LessonController lesson = LessonController(widget.lesson, repeatMistakes: !widget.practice);
  late final progressStore = widget.store ?? ProgressStore();

  @override
  void initState() {
    super.initState();
    tts.addListener(audioChanged);
    showCurrent();
  }

  void audioChanged() {
    if (!mounted || tts.available || lesson.current is! Listening || lesson.result != null) return;
    setState(() {
      lesson.skipUnavailableAudio();
      step++;
      answer = null;
      status = null;
      showCurrent();
    });
  }

  void showCurrent() {
    if (!tts.available) lesson.skipUnavailableAudio();
    final exercise = lesson.current;
    if (exercise == null) return;
    final word = exerciseWord(exercise);
    priorStatus = null;
    final shown = step;
    if (word != null) {
      WordStore.record(word).then((p) {
        if (mounted && shown == step) priorStatus = p.status;
      });
    }
    if (exercise is MatchPairs) {
      for (final e in exercise.pairs.entries) {
        final target = repository.matching(e.key, [e.value]);
        if (target != null) WordStore.record(target);
      }
    }
  }

  void repeat() {
    setState(() {
      lesson.dispose();
      lesson = LessonController(widget.lesson, repeatMistakes: !widget.practice);
      step = 0;
      status = null;
      showCurrent();
      answer = null;
    });
  }

  ProgressStatus? priorStatus;
  ProgressStatus? status;
  Object? answer;
  bool confirming = false;
  int step = 0;

  @override
  void dispose() {
    tts.removeListener(audioChanged);
    tts.stop();
    lesson.dispose();
    super.dispose();
  }

  Future<void> close() async {
    if (confirming) return;

    confirming = true;
    FocusScope.of(context).unfocus();
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.practice ? 'Завершить практику?' : 'Выйти из урока?'),
        content: Text(
          widget.practice
              ? 'Ответы этой сессии не сохранятся.'
              : 'В следующий раз этот урок начнётся сначала.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Продолжить')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Выйти', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
          ),
        ],
      ),
    );
    confirming = false;
    if (mounted && leave == true) Navigator.pop(context);
  }

  void select(Object value) {
    if (lesson.result != null) return;
    if (lesson.current is MatchPairs) {
      answer = value;
      check();
      return;
    }
    setState(() => answer = value is String && normalize(value).isEmpty ? null : value);
  }

  void check() {
    if (answer == null || lesson.result != null) return;
    FocusScope.of(context).unfocus();
    if (lesson.current is Listening) tts.stop();
    final result = lesson.submit(answer!);
    if (!widget.lesson.exam) effects.answer(result.correct);
    final word = exerciseWord(result.exercise);
    if (word == null && result.exercise is! MatchPairs) {
      quests.answer(result.correct, start: widget.practice && step == 0);
    }
    if (word != null) {
      final current = step;
      WordStore.record(word, result.correct).then((p) {
        if (mounted && current == step && !widget.lesson.exam) setState(() => status = p.status);
      });
    }
    if (widget.lesson.exam) {
      next();
    } else {
      setState(() {});
    }
  }

  void next() {
    if (lesson.result == null) return;
    setState(() {
      if (lesson.current is Listening) tts.stop();
      lesson.next();
      showCurrent();
      answer = null;
      step++;
      status = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (lesson.finished) {
      if (widget.practice) {
        return Scaffold(
          appBar: AppBar(title: Text(widget.lesson.title)),
          body: SafeArea(
            child: PageWidth(
              child: Center(
                child: SingleChildScrollView(
                  padding: Spacing.inset,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusIcon(
                        lesson.errors == 0
                            ? Icons.emoji_events_outlined
                            : Icons.fact_check_outlined,
                        color: lesson.errors == 0 ? context.palette.accent : c.primary,
                      ),
                      Spacing.medium,
                      Text(
                        'Верно ${lesson.total - lesson.errors} из ${lesson.total}',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      Spacing.large,
                      ChunkyButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Готово'),
                      ),
                      Spacing.small,
                      TextButton(onPressed: repeat, child: const Text('Повторить')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
      if (widget.lesson.exam) {
        return ExamResult(
          controller: lesson,
          store: progressStore,
          onSaved: widget.onSaved,
          next: widget.onNext,
          retry: widget.retryExam ?? repeat,
        );
      }
      return LessonResultScreen(
        reviewXp: lesson.reviewXp,
        lessonId: widget.lesson.id,
        title: widget.lesson.title,
        stars: lesson.stars(),
        errors: lesson.errors,
        store: progressStore,
        onSaved: widget.onSaved,
        onNext: widget.onNext,
        onRepeat: repeat,
      );
    }
    final exercise = lesson.current!;
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Закрыть урок',
            onPressed: close,
            icon: const Icon(Icons.close_rounded),
          ),
          title: Text(
            widget.lesson.reviews.contains(exercise)
                ? 'Повторение · +1 XP'
                : lesson.reviewing
                ? 'Повторение ошибок'
                : widget.lesson.title,
            overflow: TextOverflow.ellipsis,
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(8),
            child: PageWidth(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
                child: SmoothProgress(
                  value: lesson.progress,
                  color: c.primary,
                  semanticsLabel: 'Прогресс урока',
                  minHeight: 8,
                ),
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: PageWidth(
            child: Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, limits) => SingleChildScrollView(
                      key: ValueKey(step),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: limits.maxHeight),
                        child: Center(
                          child: Padding(
                            padding: Spacing.inset,
                            child: _ExerciseView(
                              exercise: exercise,
                              selected: answer,
                              result: lesson.result,
                              select: select,
                              check: check,
                              position: lesson.position,
                              total: lesson.total,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.lesson.exam)
                  TextButton(
                    onPressed: () {
                      answer = '';
                      check();
                    },
                    child: const Text('Не знаю'),
                  ),
                if (status != null)
                  Chip(
                    label: FlashStatus(
                      status!.label,
                      changed: priorStatus != null && priorStatus != status,
                    ),
                  ),
                if (exercise is! MatchPairs || lesson.result != null)
                  _LessonPanel(
                    lesson: widget.lesson,
                    visibleHeight:
                        MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom,
                    result: lesson.result,
                    onPressed: lesson.result != null
                        ? next
                        : answer != null
                        ? check
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LessonPanel extends StatelessWidget {
  final double visibleHeight;
  const _LessonPanel({
    required this.visibleHeight,
    required this.result,
    required this.onPressed,
    required this.lesson,
  });
  final Lesson lesson;
  final ExerciseResult? result;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final feedback = result;
    final color = feedback?.correct == false ? c.error : context.palette.success;
    final expected = feedback?.expected;
    final solution = expected is Map<String, String>
        ? expected.entries.map((e) => '${e.key} — ${e.value}').join('   ·   ')
        : expected.toString();
    return AnimatedContainer(
      duration: Motion.time(context, Motion.fast),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Spacing.lg)),
        color: feedback == null
            ? c.surface
            : feedback.correct
            ? context.palette.successSurface
            : context.palette.errorSurface,
      ),
      padding: Spacing.inset,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (feedback != null) ...[
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: visibleHeight * .29),
              child: SingleChildScrollView(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            feedback.correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
                            color: color,
                          ),
                          const SizedBox(width: Spacing.sm),
                          Expanded(
                            child: Text(
                              feedback.almost
                                  ? 'Почти! Ответ засчитан'
                                  : feedback.correct
                                  ? 'Верно!'
                                  : feedback.exercise is MatchPairs
                                  ? 'Есть ошибки в парах'
                                  : 'Неверно',
                              style: theme.textTheme.titleMedium!.copyWith(color: color),
                            ),
                          ),
                        ],
                      ),
                      Spacing.small,
                      Text(
                        'Правильный ответ: $solution',
                        style: theme.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (feedback.explanation case final explanation?) ...[
                        Spacing.small,
                        Text(explanation),
                      ],
                      ReportButton(lesson.title, {
                        'lessonId': lesson.id,
                        'exercise': feedback.exercise.toJson(),
                      }),
                    ],
                  ),
                ),
              ),
            ),
            Spacing.medium,
          ],
          ChunkyButton(
            onPressed: onPressed,
            error: feedback?.correct == false,
            child: Text(feedback == null ? 'Проверить' : 'Дальше'),
          ),
        ],
      ),
    );
  }
}

class ExamResult extends StatefulWidget {
  const ExamResult({
    super.key,
    required this.controller,
    required this.store,
    required this.onSaved,
    required this.retry,
    required this.next,
  });
  final LessonController controller;
  final ProgressStore store;
  final ValueChanged<LearningProgress>? onSaved;
  final VoidCallback retry;
  final VoidCallback? next;
  @override
  State<ExamResult> createState() => _ExamResultState();
}

class _ExamResultState extends State<ExamResult> {
  LessonController get c => widget.controller;
  bool get passed => c.percent >= c.lesson.passPercent;
  bool saving = false, failed = false;
  @override
  void initState() {
    super.initState();
    if (passed) save();
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      final award = await widget.store.complete(c.lesson.id, c.stars());
      effects.play("lesson");
      if (mounted) widget.onSaved?.call(award.progress);
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final e in c.mistakes) {
      counts.update(c.lesson.origins[e] ?? '', (v) => v + 1, ifAbsent: () => 1);
    }
    final ranked = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final theme = Theme.of(context);
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Результат контрольной'),
          automaticallyImplyLeading: !saving,
        ),
        body: SafeArea(
          child: PageWidth(
            child: ListView(
              padding: Spacing.inset,
              children: [
                StatusIcon(
                  passed ? Icons.emoji_events_outlined : Icons.replay_rounded,
                  color: passed ? context.palette.accent : context.palette.primary,
                ),
                Text(
                  '${c.percent}%',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall,
                ),
                Text(
                  passed ? 'Контрольная пройдена' : 'Для зачёта нужно ${c.lesson.passPercent}%',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                Spacing.medium,
                if (!passed)
                  Text(
                    'Стоит повторить — ${ranked.where((s) => counts[s] == counts[ranked.first]).join(', ')}',
                  ),
                if (failed) TextButton(onPressed: save, child: const Text('Повторить сохранение')),
                if (!saving && !failed) ...[
                  if (passed)
                    ChunkyButton(
                      onPressed: widget.next ?? () => Navigator.pop(context),
                      child: const Text('Дальше'),
                    ),
                  OutlinedButton(onPressed: widget.retry, child: const Text('Повторить')),
                ],
                Spacing.medium,
                Text('Ошибок — ${c.errors}', style: theme.textTheme.titleMedium),
                for (final e in c.mistakes)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(prompt(e)),
                        trailing: ReportButton(c.lesson.title, {
                          'lessonId': c.lesson.id,
                          'exercise': e.toJson(),
                        }, compact: true),
                        subtitle: Text(
                          'Твой ответ — ${c.given[e] == '' ? 'Не знаю' : c.given[e]}\nПравильно — ${e.answer}\n${e.explain ?? ''}',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
