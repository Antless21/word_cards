part of 'games.dart';

class QuickGame extends _TimedScreen {
  final bool audio;
  const QuickGame({super.key, required super.store, required super.words, this.audio = false})
    : super(title: audio ? 'Аудио-раунд' : 'Быстрый раунд');
  @override
  State<QuickGame> createState() => _QuickGameState();
}

class _QuickGameState extends _TimedState<QuickGame> {
  late QuickRound round;
  Timer? deadline;
  bool unavailable = false;
  @override
  void initState() {
    super.initState();
    if (widget.audio) tts.addListener(voiceChanged);
  }

  void voiceChanged() {
    if (!ended && !tts.available) {
      stopClock();
      setState(() => unavailable = true);
    }
  }

  @override
  void dispose() {
    if (widget.audio) tts.removeListener(voiceChanged);
    super.dispose();
  }

  @override
  void reset() {
    unavailable = widget.audio && !tts.available;
    if (unavailable || words.learned.length < (widget.audio ? 4 : 1)) return;
    round = QuickRound(words.learned, words.basic, audio: widget.audio);
    WordStore.record(round.prompt);
    startClock();
    deadline = Timer(round.duration, () {
      stopClock();
      setState(() => ended = true);
    });
  }

  @override
  void stopClock() {
    if (widget.audio) tts.stop();
    deadline?.cancel();
    super.stopClock();
  }

  @override
  void tick() {
    if (round.finished(elapsed)) {
      stopClock();
      ended = true;
    }
    super.tick();
  }

  void select(String choice) {
    if (!round.answer(choice, elapsed)) {
      if (round.finished(elapsed)) tick();
      return;
    }
    setState(() {});
    if (widget.audio) tts.stop();
    final right = choice == round.solution;
    WordStore.record(round.prompt, right);
    if (round.lives == 0) stopClock();
    delay = Timer(Duration(milliseconds: right ? 380 : 780), () {
      if (round.finished(elapsed)) {
        tick();
      } else {
        setState(round.next);
        WordStore.record(round.prompt);
      }
    });
  }

  @override
  Widget board(BuildContext context) {
    if (unavailable) {
      return _GameMessage(
        title: 'Нужен английский голос',
        description:
            'Включи звук в настройках приложения и проверь английские голоса на устройстве.',
        action: 'Назад',
        onPressed: () => Navigator.pop(context),
      );
    }
    if (words.learned.length < (widget.audio ? 4 : 1)) {
      return _GameMessage(
        title: widget.audio ? 'Нужно четыре слова' : 'Сначала выучи слово',
        description: widget.audio ? 'Открой четыре разных слова в карточках или пройди урок.' : 'Пройди урок или правильно переведи хотя бы одну карточку. Здесь появятся знакомые слова.',
        action: 'Открыть обучение',
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const CourseScreen()),
          );
          if (context.mounted) Navigator.pop(context);
        },
      );
    }
    if (ended) {
      return _Result(
        title: round.lives == 0 ? 'Жизни закончились' : 'Время вышло',
        summary: 'Очки: ${round.score}  ·  Верных ответов: ${round.correct}',
        replayLabel: widget.audio ? 'Ещё раз' : 'Сыграть ещё',
        save: () async =>
            'Лучший результат: ${await (widget.audio ? widget.store.saveAudio(round.score) : widget.store.saveQuick(round.score))}',
        replay: replay,
      );
    }
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final remaining = max(0, (round.duration - elapsed).inMilliseconds);
    final timeColor = remaining <= 15000 ? c.error : context.palette.success;
    final answer = round.solution;
    return ListView(
      padding: Spacing.inset,
      children: [
        Row(
          children: [
            Icon(Icons.timer_outlined, color: timeColor, size: 22),
            const SizedBox(width: 4),
            Text(
              _time(remaining + 999),
              style: theme.textTheme.titleMedium!.copyWith(color: timeColor),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: context.palette.accent),
                    Text('${round.score}', style: theme.textTheme.titleLarge),
                    const SizedBox(width: 6),
                    Text(
                      '×${round.multiplier}',
                      style: theme.textTheme.titleMedium!.copyWith(color: context.palette.accent),
                    ),
                  ],
                ),
              ),
            ),
            if (!widget.audio)
              Semantics(
                label: 'Жизни: ${round.lives} из 3',
                child: Row(
                  children: [
                    for (int i = 0; i < 3; i++)
                      Icon(
                        Icons.favorite_rounded,
                        size: 22,
                        color: i < round.lives ? c.error : c.surfaceContainerHighest,
                      ),
                  ],
                ),
              ),
          ],
        ),
        Spacing.medium,
        LinearProgressIndicator(value: remaining / round.duration.inMilliseconds, color: timeColor),
        Spacing.large,
        Card(
          child: Container(
            alignment: Alignment.center,
            padding: Spacing.inset,
            constraints: BoxConstraints(
              minHeight: MediaQuery.sizeOf(context).height < 640 ? 104 : 152,
            ),
            child: widget.audio
                ? Column(
                    children: [
                      Text('Выбери написание', style: theme.textTheme.titleMedium),
                      Spacing.small,
                      ListenControls(round.solution, key: ObjectKey(round.prompt)),
                    ],
                  )
                : Column(
                    children: [
                      Text(
                        'Выбери перевод',
                        style: theme.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                      ),
                      Spacing.small,
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          round.prompt.en.first,
                          key: const ValueKey('quick-word'),
                          style: theme.textTheme.displaySmall,
                        ),
                      ),
                      if (round.prompt.sense case final sense?) Text(sense),
                    ],
                  ),
          ),
        ),
        Spacing.medium,
        for (final (i, option) in round.options.indexed) ...[
          Builder(
            builder: (context) {
              final Color? color = round.selected == null
                  ? null
                  : option == answer
                  ? context.palette.success
                  : option == round.selected
                  ? c.error
                  : null;
              return Material(
                borderRadius: Spacing.buttonCorners,
                color: color == null
                    ? context.palette.surface
                    : option == answer
                    ? context.palette.successSurface
                    : context.palette.errorSurface,
                child: InkWell(
                  key: ValueKey('quick-$i'),
                  borderRadius: Spacing.buttonCorners,
                  onTap: round.selected == null ? () => select(option) : null,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 56),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.md,
                      vertical: Spacing.sm,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: color == null
                              ? Text(
                                  '${i + 1}',
                                  style: theme.textTheme.titleMedium!.copyWith(
                                    color: c.onSurfaceVariant,
                                  ),
                                )
                              : Icon(
                                  option == answer ? Icons.check_rounded : Icons.close_rounded,
                                  color: color,
                                ),
                        ),
                        Expanded(
                          child: Text(
                            option,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium!.copyWith(color: color),
                          ),
                        ),
                        const SizedBox(width: 28),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          Spacing.small,
        ],
        Spacing.small,
        Text(
          'Серия: ${round.streak}  ·  Множитель растёт каждые 3 ответа до ×5',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
