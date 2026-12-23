part of 'games.dart';

class DailyGame extends GameScreen {
  const DailyGame({super.key, required super.store, required this.dictionaryBuilder})
    : super(title: 'Угадай слово');
  final WidgetBuilder dictionaryBuilder;

  @override
  State<DailyGame> createState() => _DailyGameState();
}

class _DailyGameState extends GameState<DailyGame> with WidgetsBindingObserver {
  DailyPuzzle? puzzle;
  int? revealing;
  String input = '';
  bool loading = false, saving = false, failed = false;
  Timer? midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) checkDate();
  }

  void checkDate() {
    if (loading || saving) return;
    if (puzzle?.day != gameDay(widget.store.now())) {
      load();
    } else {
      scheduleMidnight();
    }
  }

  void scheduleMidnight() {
    midnight?.cancel();
    final now = widget.store.now().toLocal();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    midnight = Timer(tomorrow.difference(now), checkDate);
  }

  Future<void> load() async {
    if (loading) return;
    setState(() {
      revealing = null;
      loading = true;
      failed = false;
      input = '';
    });
    try {
      final result = await widget.store.today(create: true);
      if (!mounted) return;
      setState(() => puzzle = result);
      scheduleMidnight();
    } catch (error) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void type(String letter) {
    final current = puzzle;
    if (current == null || current.done || saving || loading) return;
    if (current.day != gameDay(widget.store.now())) {
      load();
      return;
    }
    if (letter == '⌫') {
      if (input.isNotEmpty) setState(() => input = input.substring(0, input.length - 1));
    } else if (input.length < current.target.length) {
      setState(() => input += letter);
    }
  }

  Future<void> submit() async {
    final current = puzzle;
    if (current == null || saving || loading) return;
    if (current.day != gameDay(widget.store.now())) {
      await load();
      return;
    }
    final next = current.submit(input);
    if (next == current) return;
    setState(() => saving = true);
    try {
      await widget.store.savePuzzle(next);
      if (next.done) await quests.game();
      WordStore.daily(next.target, next.translation, next.won);
      if (!mounted) return;
      setState(() {
        revealing = next.guesses.length - 1;
        puzzle = next;
        input = '';
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось сохранить попытку. Попробуй ещё раз.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
        checkDate();
      }
    }
  }

  KeyEventResult handleKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace) {
      type('⌫');
    } else if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      submit();
    } else if (RegExp(r'^[A-Z]$').hasMatch(key.keyLabel.toUpperCase())) {
      type(key.keyLabel.toUpperCase());
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget content(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (failed) {
      return Center(
        child: TextButton(onPressed: load, child: const Text('Ошибка загрузки. Повторить')),
      );
    }
    final game = puzzle;
    if (game == null) {
      return _GameMessage(
        title: 'Добавь слово в словарь',
        description: 'Для игры нужно хотя бы одно английское слово из букв A–Z без пробелов.',
        action: 'Открыть словарь',
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute<void>(builder: widget.dictionaryBuilder));
          if (mounted) await load();
        },
      );
    }
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final keys = game.keyboard;
    final attempt = min(6, game.guesses.length + 1);
    return Focus(
      autofocus: true,
      onKeyEvent: game.done ? null : handleKey,
      child: LayoutBuilder(
        builder: (context, box) {
          final short = box.maxHeight < 590;
          final rowSize = min(51.0, max(29.0, (box.maxHeight - (short ? 300 : 360)) / 6));
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: max(0, box.maxHeight - 24)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.calendar_today_rounded, color: context.palette.accent, size: 19),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text('Слово дня', style: theme.textTheme.titleMedium),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            game.done ? 'Попыток: ${game.guesses.length}/6' : 'Попытка $attempt/6',
                            style: theme.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Spacing.small,
                  Column(
                    children: [
                      for (final (i, guess) in game.guesses.indexed)
                        _GuessLine(
                          key: ValueKey('guess-$i'),
                          length: game.target.length,
                          reveal: i == revealing,
                          input: guess,
                          marks: gradeLetters(game.target, guess),
                          size: rowSize,
                        ),
                      if (!game.done)
                        _GuessLine(length: game.target.length, input: input, size: rowSize),
                      if (!game.done)
                        for (int i = attempt; i < 6; i++)
                          _GuessLine(
                            length: game.target.length,
                            input: '',
                            size: rowSize,
                            unused: true,
                          ),
                    ],
                  ),
                  Spacing.small,
                  if (game.done) ...[
                    Card(
                      child: Padding(
                        padding: Spacing.inset,
                        child: Column(
                          children: [
                            Text(
                              game.won ? 'Слово угадано!' : 'Попытки закончились',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleLarge!.copyWith(
                                color: game.won ? context.palette.success : context.palette.accent,
                              ),
                            ),
                            Spacing.small,
                            Text(
                              '${game.target.toLowerCase()} — ${game.translation}',
                              style: theme.textTheme.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                            Spacing.small,
                            Text('Следующее слово завтра', style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ),
                    Spacing.medium,
                    ChunkyButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('К играм'),
                    ),
                  ] else ...[
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        for (final (tone, label, icon) in [
                          (context.palette.success, 'На месте', Icons.check_rounded),
                          (context.palette.accent, 'Не на месте', Icons.swap_horiz_rounded),
                          (c.outline, 'Нет', Icons.close_rounded),
                        ])
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 18, color: tone),
                              const SizedBox(width: 4),
                              Text(label, style: theme.textTheme.bodySmall),
                            ],
                          ),
                      ],
                    ),
                    Spacing.small,
                    Column(
                      children: [
                        for (final row in ['QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM⌫'])
                          FractionallySizedBox(
                            widthFactor: row.length == 10 ? 1 : .91,
                            child: Row(
                              children: [
                                for (final letter in row.split(''))
                                  Expanded(
                                    flex: letter == '⌫' ? 2 : 1,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                        vertical: 3,
                                      ),
                                      child: _LetterKey(
                                        letter: letter,
                                        mark: keys[letter],
                                        onTap: () => type(letter),
                                        height: short ? 39 : 47,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        Spacing.small,
                        SizedBox(
                          width: double.infinity,
                          child: ChunkyButton(
                            onPressed: saving || input.length != game.target.length ? null : submit,
                            child: const Text('Проверить'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

Color _tone(ColorScheme c, LetterMark mark) => switch (mark) {
  LetterMark.exact => c.tertiary,
  LetterMark.misplaced => c.secondary,
  LetterMark.absent => c.surfaceContainerHigh,
};

String _hint(LetterMark? mark) => switch (mark) {
  LetterMark.exact => 'на месте',
  LetterMark.misplaced => 'на другом месте',
  LetterMark.absent => 'нет в слове',
  null => '',
};

class _GuessLine extends StatelessWidget {
  const _GuessLine({
    super.key,
    required this.length,
    required this.input,
    required this.size,
    this.marks,
    this.unused = false,
    this.reveal = false,
  });
  final int length;
  final String input;
  final List<LetterMark>? marks;
  final double size;
  final bool unused, reveal;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final side = min(size, box.maxWidth / min(length, 12));
        return Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (int i = 0; i < length; i++)
              Builder(
                builder: (context) {
                  final letter = i < input.length ? input[i] : '';
                  Widget cell(LetterMark? mark) {
                    final bright = mark != null && mark != LetterMark.absent;
                    final current = !unused && mark == null && i == input.length;
                    return SizedBox(
                      width: side,
                      height: side,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: mark != null
                                ? _tone(c, mark)
                                : unused
                                ? c.surface
                                : c.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(side * .21),
                            border: mark == null
                                ? Border.all(
                                    color: current
                                        ? c.primary
                                        : unused
                                        ? c.outlineVariant
                                        : c.outline,
                                    width: current ? 2 : 1,
                                  )
                                : null,
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Center(
                                child: FittedBox(
                                  child: Text(
                                    letter,
                                    semanticsLabel: mark == null
                                        ? letter
                                        : '$letter, ${_hint(mark)}',
                                    style: theme.textTheme.titleLarge!.copyWith(
                                      fontSize: side * .52,
                                      color: !bright
                                          ? c.onSurface
                                          : mark == LetterMark.misplaced
                                          ? c.onSecondary
                                          : c.onTertiary,
                                    ),
                                  ),
                                ),
                              ),
                              if (mark != null)
                                Positioned(
                                  bottom: 0,
                                  right: 1,
                                  child: Icon(
                                    switch (mark) {
                                      LetterMark.exact => Icons.check_rounded,
                                      LetterMark.misplaced => Icons.swap_horiz_rounded,
                                      LetterMark.absent => Icons.close_rounded,
                                    },
                                    size: side * .31,
                                    color: switch (mark) {
                                      LetterMark.exact => c.onTertiary,
                                      LetterMark.misplaced => c.onSecondary,
                                      LetterMark.absent => c.onSurface,
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  final face = cell(marks?[i]);
                  if (!reveal || !Motion.enabled(context)) return face;
                  final delay = i * .68 / max(1, length - 1);
                  final back = cell(null);
                  return RepaintBoundary(
                    child: MotionEvent(
                      duration: Motion.slow * 2,
                      builder: (t, child) {
                        final f = Interval(delay, delay + .32, curve: Motion.smooth).transform(t);
                        return Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, .002)
                            ..rotateX(pi * (f < .5 ? f : f - 1)),
                          child: f < .5 ? back : child,
                        );
                      },
                      child: face,
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _LetterKey extends StatelessWidget {
  const _LetterKey({
    required this.letter,
    required this.mark,
    required this.onTap,
    required this.height,
  });
  final String letter;
  final LetterMark? mark;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final used = mark == LetterMark.absent;
    final color = used
        ? c.surfaceDim
        : mark == null
        ? c.surfaceContainerHighest
        : _tone(c, mark!);
    return Material(
      color: color,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: ValueKey('key-$letter'),
        onTap: onTap,
        child: SizedBox(
          height: height,
          child: Center(
            child: letter == '⌫'
                ? const Icon(Icons.backspace_outlined, size: 21, semanticLabel: 'Стереть')
                : FittedBox(
                    child: Text(
                      letter,
                      semanticsLabel: mark == null ? letter : '$letter, ${_hint(mark)}',
                      style: theme.textTheme.titleMedium!.copyWith(
                        decoration: mark == LetterMark.exact
                            ? TextDecoration.underline
                            : used
                            ? TextDecoration.lineThrough
                            : null,
                        decorationColor: used ? context.palette.textSecondary : c.onTertiary,
                        color: used
                            ? context.palette.textSecondary
                            : mark == null
                            ? c.onSurface
                            : mark == LetterMark.misplaced
                            ? c.onSecondary
                            : c.onTertiary,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
