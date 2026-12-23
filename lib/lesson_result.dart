import 'package:material_ui/material_ui.dart';

import 'learning_progress.dart';
import 'theme.dart';
import 'effects.dart';

class LessonResultScreen extends StatefulWidget {
  const LessonResultScreen({
    super.key,
    required this.lessonId,
    required this.title,
    required this.stars,
    required this.errors,
    this.reviewXp = 0,
    required this.store,
    required this.onSaved,
    required this.onRepeat,
    required this.onNext,
  });
  final String lessonId, title;
  final int stars, errors, reviewXp;
  final ProgressStore store;
  final ValueChanged<LearningProgress>? onSaved;
  final VoidCallback onRepeat;
  final VoidCallback? onNext;

  @override
  State<LessonResultScreen> createState() => _LessonResultScreenState();
}

class _LessonResultScreenState extends State<LessonResultScreen> {
  LessonReward? reward;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    save();
  }

  Future<void> save() async {
    late final LessonReward saved;
    try {
      saved = await widget.store.complete(widget.lessonId, widget.stars, reviewXp: widget.reviewXp);
    } catch (error) {
      debugPrint('Saving lesson: $error');
      if (mounted) setState(() => failed = true);
      return;
    }
    if (!mounted) return;
    effects.play("lesson");
    setState(() => reward = saved);
    widget.onSaved?.call(saved.progress);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = reward;
    final saving = value == null && !failed;
    return PopScope<void>(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Вернуться на путь',
            onPressed: saving ? null : () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
          title: Text(widget.title, overflow: TextOverflow.ellipsis),
        ),
        body: SafeArea(
          child: PageWidth(
            child: LayoutBuilder(
              builder: (context, bounds) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bounds.maxHeight),
                  child: Padding(
                    padding: const EdgeInsets.all(Spacing.lg),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Celebration(
                          active: value != null,
                          child: _Stars(count: widget.stars),
                        ),
                        Spacing.medium,
                        Text(
                          'Урок пройден',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineLarge,
                        ),
                        Spacing.small,
                        Text(
                          'Ошибок: ${widget.errors}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge,
                        ),
                        Spacing.large,
                        if (saving) const Center(child: CircularProgressIndicator()),
                        if (failed) ...[
                          const Text(
                            'Не удалось сохранить результат.',
                            textAlign: TextAlign.center,
                          ),
                          Spacing.medium,
                          ChunkyButton(
                            onPressed: () {
                              setState(() => failed = false);
                              save();
                            },
                            child: const Text('Сохранить ещё раз'),
                          ),
                        ],
                        if (value != null) ...[
                          Card(
                            child: Padding(
                              padding: Spacing.inset,
                              child: Column(
                                children: [
                                  XpText(
                                    value.earned,
                                    start: 0,
                                    prefix: '+',
                                    style: theme.textTheme.headlineLarge!.copyWith(
                                      color: context.palette.textPrimary,
                                    ),
                                  ),
                                  Spacing.small,
                                  Text(
                                    'За звёзды +${value.earned - value.bonus} XP  ·  За серию +${value.bonus - widget.reviewXp} XP',
                                    style: theme.textTheme.bodySmall,
                                    textAlign: TextAlign.center,
                                  ),
                                  if (widget.reviewXp > 0)
                                    Text('За повторение +${widget.reviewXp} XP'),
                                  const Divider(height: 32),
                                  Wrap(
                                    spacing: Spacing.lg,
                                    runSpacing: Spacing.sm,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.local_fire_department_rounded,
                                            color: context.palette.gold,
                                          ),
                                          Text(
                                            dayCount(value.progress.streak),
                                            style: theme.textTheme.labelLarge,
                                          ),
                                        ],
                                      ),
                                      XpText(
                                        value.progress.totalXp,
                                        start: value.progress.totalXp - value.earned,
                                        prefix: 'Всего ',
                                        style: theme.textTheme.labelLarge,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Spacing.large,
                          ChunkyButton(
                            onPressed: widget.onNext ?? () => Navigator.pop(context),
                            child: const Text('Дальше'),
                          ),
                          Spacing.small,
                          OutlinedButton.icon(
                            onPressed: widget.onRepeat,
                            icon: const Icon(Icons.replay_rounded),
                            label: const Text('Повторить'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Звёзд: $count из 3',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.time(context, Motion.slow * 3),
        builder: (context, t, _) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int i = 0; i < 3; i++)
                Transform.translate(
                  offset: Offset(0, i == 1 ? -8 : 8),
                  child: Transform.rotate(
                    angle: (i - 1) * .14,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(Icons.star_rounded, size: i == 1 ? 96 : 72, color: c.outlineVariant),
                        if (i < count)
                          Transform.scale(
                            key: ValueKey('star-$i'),
                            scale: Interval(
                              i * .28,
                              i * .28 + .43,
                              curve: Curves.easeOutBack,
                            ).transform(t),
                            child: Icon(
                              Icons.star_rounded,
                              size: i == 1 ? 96 : 72,
                              color: context.palette.gold,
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
    );
  }
}
