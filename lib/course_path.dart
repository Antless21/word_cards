import 'dart:math' as math;

import 'isometric_tile.dart';
import 'path_art.dart';

import 'package:material_ui/material_ui.dart';

import 'course.dart';
import 'settings_service.dart';
import 'tts_service.dart';
import 'grammar_intro.dart';
import 'lesson_plan.dart';
import 'word_store.dart';
import 'course_repository.dart';
import 'learning_progress.dart';
import 'lesson_intro.dart';
import 'lesson_screen.dart';
import 'repository.dart' as vocabulary;
import 'theme.dart';
import 'training.dart' show Word;

part 'path_map.dart';

class CourseScreen extends StatefulWidget {
  const CourseScreen({super.key, this.repository, this.active = true});
  final bool active;
  final CourseRepository? repository;
  @override
  State<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends State<CourseScreen> {
  late final courses = widget.repository ?? CourseRepository();
  final store = ProgressStore();
  late Course course;
  late LearningProgress progress;
  bool grammar = false;
  late List<Unit> units;
  late List<Lesson> sequence;
  late Map<String, int> indices;
  bool failed = false;
  bool loading = true;
  bool opening = false;
  int? finishedIndex;
  int completion = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(CourseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) load();
  }

  Future<void> load() async {
    try {
      course = await courses.load();

      if (!vocabulary.repository.isLoaded) await vocabulary.repository.load();
      progress = await store.load();
      selectTrack(grammar);
      if (mounted) {
        setState(() {
          loading = false;
          failed = false;
        });
      }
    } catch (error) {
      debugPrint('Course load failed: $error');
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  void selectTrack(bool value) {
    final list = course.units.where((u) => u.lessons.first.grammar == value).toList();
    if (list.isEmpty && course.units.isNotEmpty) {
      selectTrack(!value);
      return;
    }
    grammar = value;
    units = list;
    if (!grammar) {
      final ordered = prioritizeTopics(list, (unit) => unit.id, settings.goal);
      // A new goal must never lock a completed or partially studied unit.
      bool started(Unit unit) => unit.lessons.any((l) => progress.unlocked(l.id));
      units = [...ordered.where(started), ...ordered.where((u) => !started(u))];
    }
    sequence = units.expand((u) => u.lessons).toList();
    indices = {for (final (i, lesson) in sequence.indexed) lesson.id: i};
  }

  bool available(int index) =>
      progress.unlocked(sequence[index].id) ||
      progress.unlocked(index == 0 ? null : sequence[index - 1].id) &&
          sequence.take(index).where((l) => l.exam).every((l) => progress.unlocked(l.id));

  Future<void> open(int index) async {
    if (opening || !available(index)) return;
    opening = true;
    LearningProgress? saved;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => _LessonSession(
            lessons: sequence,
            initial: index,
            store: store,
            onSaved: (value) {
              saved = value;
            },
          ),
        ),
      );
    } finally {
      opening = false;
      final latest = saved;
      if (mounted && latest != null) {
        setState(() {
          final last = sequence.lastIndexWhere(
            (l) => !progress.unlocked(l.id) && latest.unlocked(l.id),
          );
          progress = latest;
          if (last >= 0) {
            finishedIndex = last;
            completion++;
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Путь'),
        actions: [
          if (!loading && !failed)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: Spacing.lg),
              child: Row(
                children: [
                  Icon(Icons.bolt_rounded, color: context.palette.gold, size: 22),
                  XpText(progress.totalXp, style: Theme.of(context).textTheme.labelLarge),
                ],
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: PageWidth(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : failed
              ? Center(
                  child: TextButton(
                    onPressed: () {
                      setState(() => loading = true);
                      load();
                    },
                    child: const Text('Не удалось загрузить путь. Повторить'),
                  ),
                )
              : Column(
                  children: [
                    // Let the tabs take their actual scaled height without squeezing the toolbar.
                    if (course.units.any((u) => !u.lessons.first.grammar) &&
                        course.units.any((u) => u.lessons.first.grammar))
                      Material(
                        color: Theme.of(context).colorScheme.surface,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Spacing.md,
                            vertical: Spacing.sm,
                          ),
                          child: SegmentedButton<bool>(
                            expandedInsets: EdgeInsets.zero,
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(value: false, label: FittedBox(child: Text('Слова'))),
                              ButtonSegment(
                                value: true,
                                label: FittedBox(child: Text('Грамматика')),
                              ),
                            ],
                            selected: {grammar},
                            onSelectionChanged: (v) => setState(() => selectTrack(v.single)),
                          ),
                        ),
                      ),
                    Expanded(
                      child: _PathMap(
                        key: ValueKey(grammar),
                        units: units,
                        course: course,
                        progress: progress,
                        active: widget.active,
                        available: available,
                        open: open,
                        indices: indices,
                        current: sequence.indexWhere(
                          (l) => !progress.unlocked(l.id) && available(indices[l.id]!),
                        ),
                        completed: finishedIndex,
                        completion: completion,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

// A single route owns the introduction, exercises and result. Back always returns to the path.
class _LessonSession extends StatefulWidget {
  const _LessonSession({
    required this.lessons,
    required this.initial,
    required this.store,
    required this.onSaved,
  });
  final List<Lesson> lessons;
  final int initial;
  final ProgressStore store;
  final ValueChanged<LearningProgress> onSaved;
  @override
  State<_LessonSession> createState() => _LessonSessionState();
}

class _LessonSessionState extends State<_LessonSession> {
  late int index = widget.initial;
  bool started = false;
  late Future<Lesson> plan = prepare();
  Future<Lesson> prepare() async {
    final l = widget.lessons[index];
    if (l.exam) return buildExam(l, widget.lessons);
    final progress = await widget.store.load();
    final audio =
        (l.listening.isNotEmpty || l.exercises.any((e) => e is Listening)) && await tts.refresh();
    return mixReviews(
      withListening(l, audio),
      widget.lessons.take(index).where((e) => progress.unlocked(e.id)),
      await WordStore.load(),
      DateTime.now(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lesson = widget.lessons[index];
    final words = lesson.introWords.map(vocabulary.repository.wordById).whereType<Word>().toList();
    if (!started && lesson.grammar) {
      return GrammarIntro(lesson: lesson, onStart: () => setState(() => started = true));
    }
    if (!started && words.isNotEmpty) {
      return LessonIntroScreen(
        title: lesson.title,
        words: words,
        onStart: () => setState(() => started = true),
      );
    }
    return FutureBuilder<Lesson>(
      future: plan,
      key: ValueKey(index),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Не удалось подготовить задания')),
          );
        }
        if (!snapshot.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return LessonScreen(
          key: ObjectKey(snapshot.data),
          lesson: snapshot.data!,
          retryExam: () => setState(() => plan = prepare()),
          store: widget.store,
          onSaved: widget.onSaved,
          onNext: index + 1 == widget.lessons.length
              ? null
              : () => setState(() {
                  index++;
                  started = false;
                  plan = prepare();
                }),
        );
      },
    );
  }
}

class _UnitBanner extends StatelessWidget {
  const _UnitBanner({
    required this.unit,
    required this.index,
    required this.course,
    required this.progress,
  });
  final Unit unit;
  final int index;
  final Course course;
  final LearningProgress progress;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final done = unit.lessons.where((e) => !e.exam && progress.unlocked(e.id)).length;
    final total = unit.lessons.where((e) => !e.exam).length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  MediaQuery.textScalerOf(context).scale(14) > 17
                      ? 'Раздел ${index + 1}'
                      : 'Раздел ${index + 1}  ·  ${course.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium!.copyWith(color: c.primary, height: 1.5),
                ),
              ),
              const SizedBox(width: 8),
              Text('Уроки  $done/$total', style: theme.textTheme.bodySmall),
            ],
          ),
          Spacing.small,
          Text(
            unit.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(height: 1.25),
          ),
          Spacing.small,
          SmoothProgress(
            value: total == 0 ? 0 : done / total,
            color: c.primary,
            backgroundColor: c.surfaceContainerHigh,
          ),
        ],
      ),
    );
  }
}
