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
    try {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => _LessonSession(
            lessons: sequence,
            initial: index,
            store: store,
            onSaved: (value) {
              if (mounted) setState(() => progress = value);
            },
          ),
        ),
      );
    } finally {
      opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Путь'),
        bottom:
            !loading &&
                !failed &&
                course.units.any((u) => !u.lessons.first.grammar) &&
                course.units.any((u) => u.lessons.first.grammar)
            ? PreferredSize(
                preferredSize: const Size.fromHeight(64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.md, vertical: Spacing.sm),
                  child: SegmentedButton<bool>(
                    expandedInsets: EdgeInsets.zero,
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: FittedBox(child: Text('Слова'))),
                      ButtonSegment(value: true, label: FittedBox(child: Text('Грамматика'))),
                    ],
                    selected: {grammar},
                    onSelectionChanged: (v) => setState(() => selectTrack(v.single)),
                  ),
                ),
              )
            : null,
        actions: [
          if (!loading && !failed)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: Spacing.lg),
              child: Row(
                children: [
                  Icon(Icons.bolt_rounded, color: context.palette.gold, size: 22),
                  Text('${progress.totalXp} XP', style: Theme.of(context).textTheme.labelLarge),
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
              : ListView(
                  key: PageStorageKey('course-$grammar'),
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.md, vertical: Spacing.lg),
                  children: [
                    for (final (u, unit) in units.indexed) ...[
                      _UnitBanner(unit: unit, index: u, course: course, progress: progress),
                      Spacing.small,
                      for (final (i, lesson) in unit.lessons.indexed)
                        _node(lesson, i, unit.lessons.length),
                      Spacing.large,
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  Widget _node(Lesson lesson, int i, int count) {
    final index = indices[lesson.id]!;
    final stars = progress.stars[lesson.id] ?? -1;
    final enabled = available(index);
    return _LessonNode(
      lesson: lesson,
      number: i + 1,
      stars: stars,
      enabled: enabled,
      above: i > 0,
      below: i + 1 < count,
      onTap: enabled ? () => open(index) : null,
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
    return Container(
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: BoxDecoration(
        borderRadius: Spacing.corners,
        color: context.palette.surface,
        border: Border.all(color: context.palette.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Раздел ${index + 1}  ·  ${course.title}',
                  style: theme.textTheme.labelMedium!.copyWith(color: c.primary, height: 1.5),
                ),
                Spacing.small,
                Text(unit.title, style: theme.textTheme.titleLarge?.copyWith(height: 1.35)),
                Spacing.medium,
                Text('Уроки  $done/$total', style: theme.textTheme.bodySmall),
                Spacing.small,
                LinearProgressIndicator(
                  value: total == 0 ? 0 : done / total,
                  color: c.primary,
                  backgroundColor: c.surfaceContainerHigh,
                ),
              ],
            ),
          ),
          const SizedBox(width: Spacing.md),
          ExcludeSemantics(
            child: Transform.rotate(
              angle: -.1,
              child: Icon(
                unit.id == 'food_drinks' ? Icons.local_cafe_rounded : Icons.auto_stories_rounded,
                size: 64,
                color: c.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LessonNode extends StatelessWidget {
  const _LessonNode({
    required this.lesson,
    required this.number,
    required this.stars,
    required this.enabled,
    required this.above,
    required this.below,
    required this.onTap,
  });
  final Lesson lesson;
  final int number, stars;
  final bool enabled, above, below;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final left = number.isOdd;
    final done = stars >= 0;
    final active = enabled && !done;
    final accent = done
        ? context.palette.success
        : lesson.exam
        ? context.palette.accent
        : c.primary;
    final face = enabled ? accent : context.palette.disabled;
    final status = done
        ? 'Пройден, звёзд: $stars'
        : active
        ? 'Доступен'
        : 'Закрыт';
    return Semantics(
      label: 'Урок $number. ${lesson.title}. $status',
      button: true,
      enabled: enabled,
      onTap: onTap,
      excludeSemantics: true,
      child: CustomPaint(
        painter: _Connector(
          left: left,
          before: !above
              ? null
              : enabled
              ? context.palette.success
              : c.outlineVariant,
          after: !below
              ? null
              : done
              ? context.palette.success
              : c.outlineVariant,
        ),
        child: InkWell(
          key: ValueKey('lesson-${lesson.id}'),
          borderRadius: Spacing.round,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 164),
            padding: const EdgeInsets.symmetric(vertical: Spacing.lg),
            child: Row(
              textDirection: left ? TextDirection.ltr : TextDirection.rtl,
              children: [
                Expanded(
                  child: Center(
                    child: Container(
                      width: lesson.exam ? 116 : 96,
                      height: lesson.exam ? 116 : 96,
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.surface,
                        border: Border.all(
                          width: 3,
                          color: active ? accent.withValues(alpha: .45) : c.surface,
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: face, shape: BoxShape.circle),
                        child: Icon(
                          lesson.exam
                              ? Icons.emoji_events_rounded
                              : lesson.grammar
                              ? Icons.menu_book_rounded
                              : done
                              ? Icons.check_rounded
                              : active
                              ? Icons.play_arrow_rounded
                              : Icons.lock_rounded,
                          size: active ? 44 : 34,
                          color: !enabled
                              ? context.palette.onDisabled
                              : done
                              ? context.palette.onSuccess
                              : lesson.exam
                              ? context.palette.onAccent
                              : c.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: left ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                      children: [
                        Text(
                          lesson.exam
                              ? 'Контрольная'
                              : lesson.grammar
                              ? 'Грамматика · ${lesson.level}${enabled ? "" : " · Закрыт"}'
                              : 'Урок $number',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          lesson.title,
                          textAlign: left ? TextAlign.start : TextAlign.end,
                          style: theme.textTheme.titleMedium!.copyWith(
                            color: enabled ? c.onSurface : c.onSurfaceVariant,
                          ),
                        ),
                        Spacing.small,
                        if (stars == 0)
                          Text('Зачтено · Повторить', style: theme.textTheme.labelLarge)
                        else if (done)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (int n = 0; n < 3; n++)
                                Icon(
                                  Icons.star_rounded,
                                  size: 24,
                                  color: n < stars ? context.palette.gold : c.outlineVariant,
                                ),
                            ],
                          )
                        else
                          Text(
                            active ? 'Начать →' : 'Закрыт',
                            style: theme.textTheme.labelLarge!.copyWith(
                              color: active ? accent : c.onSurfaceVariant,
                            ),
                          ),
                      ],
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

// Each row paints half the curve to the adjacent circle. Anchors follow the actual row size.
class _Connector extends CustomPainter {
  const _Connector({required this.left, this.before, this.after});
  final bool left;
  final Color? before, after;
  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width * (left ? .25 : .75);
    final h = size.height / 2;
    void line(double direction, Color color) {
      final path = Path()
        ..moveTo(x, h)
        ..cubicTo(
          x,
          h + direction * h * .86,
          x,
          h + direction * h,
          size.width / 2,
          h + direction * h,
        );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round,
      );
    }

    if (before != null) line(-1, before!);
    if (after != null) line(1, after!);
  }

  @override
  bool shouldRepaint(_Connector old) =>
      left != old.left || before != old.before || after != old.after;
}
