part of 'games.dart';

class MemoryGame extends _TimedScreen {
  const MemoryGame({super.key, required super.store, required super.words})
    : super(title: 'Найди пары');

  @override
  State<MemoryGame> createState() => _MemoryGameState();
}

class _MemoryGameState extends _TimedState<MemoryGame> {
  late MemoryBoard game;
  @override
  void reset() {
    game = MemoryBoard(words.learned, words.basic);
  }

  void flip(int index) {
    final before = game.first;
    if (!game.flip(index)) return;
    if (before == null) WordStore.record(game.pairWords[game.cards[index].pair]);
    if (before != null) {
      final a = game.cards[before].pair, b = game.cards[index].pair;
      WordStore.record(game.pairWords[a], a == b);
      if (a != b) WordStore.record(game.pairWords[b], false);
    }
    startClock();
    setState(() {});
    if (game.complete) {
      stopClock();
      delay = Timer(const Duration(milliseconds: 500), () => setState(() => ended = true));
    } else if (game.mismatch) {
      delay = Timer(const Duration(milliseconds: 1000), () => setState(game.conceal));
    }
  }

  @override
  Widget board(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    if (ended) {
      final ms = elapsed.inMilliseconds;
      return _Result(
        title: 'Все пары найдены!',
        summary: 'Ходов: ${game.moves}  ·  Время: ${_time(ms, tenths: true)}',
        save: () async {
          final best = await widget.store.savePairs(game.moves, ms);
          return 'Меньше всего ходов: ${best.moves}\nЛучшее время: ${_time(best.milliseconds!, tenths: true)}';
        },
        replay: replay,
      );
    }
    return ListView(
      padding: Spacing.inset,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timer_outlined, color: c.primary, size: 22),
                const SizedBox(width: 4),
                Text(_time(elapsed.inMilliseconds), style: theme.textTheme.titleMedium),
              ],
            ),
            Text('Ходы: ${game.moves}', style: theme.textTheme.titleMedium),
            Text(
              '${game.matched.length}/6 пар',
              style: theme.textTheme.titleMedium!.copyWith(color: context.palette.success),
            ),
          ],
        ),
        Spacing.medium,
        SmoothProgress(value: game.matched.length / 6),
        Spacing.large,
        LayoutBuilder(
          builder: (context, box) {
            const gap = Spacing.sm;
            final width = (box.maxWidth - 3 * gap) / 4;
            final height = min(
              width * 1.42,
              max(88.0, (MediaQuery.sizeOf(context).height - 264) / 3),
            );
            return Wrap(
              spacing: gap,
              runSpacing: gap + 4,
              children: [
                for (int i = 0; i < game.cards.length; i++)
                  SizedBox(
                    width: width,
                    height: height,
                    child: RepaintBoundary(
                      child: _MemoryCard(
                        key: ValueKey('memory-$i'),
                        index: i,
                        visible: game.visible(i),
                        text: game.cards[i].text,
                        found: game.found(i),
                        wrong: game.visible(i) && !game.found(i) && game.mismatch,
                        onTap: game.visible(i) || game.mismatch ? null : () => flip(i),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        Spacing.large,
        Text(
          game.first == null && game.moves == 0
              ? 'Открой первую карту, чтобы запустить таймер.'
              : 'Найди английское слово и его перевод.',
          style: theme.textTheme.bodyLarge,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({
    super.key,
    required this.index,
    required this.text,
    required this.visible,
    required this.found,
    required this.wrong,
    required this.onTap,
  });
  final int index;
  final String text;
  final bool visible, found, wrong;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Semantics(
      button: true,
      enabled: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      label: found
          ? 'Пара найдена, $text'
          : visible
          ? text
          : 'Карта ${index + 1}',
      child: MouseRegion(
        cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: visible ? 1 : 0),
            duration: Motion.time(context),
            builder: (context, t, _) {
              final face = t >= .5;
              final color = !face
                  ? c.primary
                  : found
                  ? context.palette.success
                  : wrong
                  ? c.error
                  : c.onSurface;
              final background = !face
                  ? context.palette.selected
                  : found
                  ? context.palette.successSurface
                  : wrong
                  ? context.palette.errorSurface
                  : context.palette.surface;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.rotationY(pi * (face ? 1 - t : t)),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: Spacing.corners,
                    color: background,
                    border: Border.all(color: found || wrong ? color : context.palette.border),
                  ),
                  child: face
                      ? Stack(
                          alignment: Alignment.center,
                          fit: StackFit.expand,
                          children: [
                            if (found || wrong)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Icon(
                                  found ? Icons.check_circle_rounded : Icons.cancel_rounded,
                                  color: color,
                                  size: 16,
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.all(4),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  text,
                                  style: theme.textTheme.titleLarge!.copyWith(color: color),
                                ),
                              ),
                            ),
                          ],
                        )
                      : Icon(Icons.auto_awesome_rounded, color: c.primary, size: 32),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
