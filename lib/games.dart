import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'course_path.dart';
import 'game_logic.dart';
import 'quest_service.dart';
import 'tts_service.dart';
import 'listen_controls.dart';
import 'game_store.dart';
import 'word_store.dart';
import 'theme.dart';

part 'quick_game.dart';
part 'memory_game.dart';
part 'daily_game.dart';

String _time(int ms, {bool tenths = false}) {
  final seconds = ms ~/ 1000;
  final mm = (seconds ~/ 60).toString().padLeft(2, '0');
  final ss = (seconds % 60).toString().padLeft(2, '0');
  return tenths ? '$mm:$ss,${ms ~/ 100 % 10}' : '$mm:$ss';
}

class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key, required this.dictionaryBuilder});
  final WidgetBuilder dictionaryBuilder;

  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  final store = GameStore();
  late var data = load();

  Future<(GameRecords, DailyPuzzle?)> load() async => (await store.records(), await store.today());

  Future<void> play(GameScreen screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) {
      setState(() {
        data = load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Игры')),
      body: SafeArea(
        child: PageWidth(
          child: FutureBuilder(
            future: data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      data = load();
                    }),
                    child: const Text('Ошибка загрузки. Повторить'),
                  ),
                );
              }
              final results = snapshot.data;
              if (results == null) return const Center(child: CircularProgressIndicator());
              final (best, puzzle) = results;
              return ListView(
                padding: Spacing.inset,
                children: [
                  _GameTile(
                    title: 'Быстрый раунд',
                    accent: context.palette.success,
                    description: '3 минуты  ·  3 жизни',
                    info: best.score == null ? 'Выбирай перевод' : 'Рекорд  ·  ${best.score} очк.',
                    icon: best.score == null
                        ? Icons.play_arrow_rounded
                        : Icons.emoji_events_rounded,
                    art: _Art.speed,
                    onTap: () => play(QuickGame(store: store, words: GameWords.load())),
                  ),
                  Spacing.medium,
                  _GameTile(
                    title: 'Найди пары',
                    accent: c.primary,
                    description: '6 пар  ·  На время',
                    info: best.moves == null
                        ? 'Открывай по две карты'
                        : '${best.moves} ход.  ·  ${_time(best.milliseconds!, tenths: true)}',
                    icon: best.moves == null
                        ? Icons.play_arrow_rounded
                        : Icons.emoji_events_rounded,
                    art: _Art.pairs,
                    onTap: () => play(MemoryGame(store: store, words: GameWords.load())),
                  ),
                  Spacing.medium,
                  _GameTile(
                    title: 'Угадай слово',
                    accent: context.palette.accent,
                    description: 'Слово дня  ·  6 попыток',
                    info: puzzle == null
                        ? 'Из моего словаря'
                        : puzzle.won
                        ? 'Угадано  ·  ${puzzle.guesses.length}/6'
                        : puzzle.done
                        ? 'До завтра'
                        : 'Продолжить  ·  ${puzzle.guesses.length}/6',
                    icon: puzzle?.won == true
                        ? Icons.check_circle_rounded
                        : Icons.calendar_today_rounded,
                    art: _Art.letters,
                    onTap: () =>
                        play(DailyGame(store: store, dictionaryBuilder: widget.dictionaryBuilder)),
                  ),
                  Spacing.medium,
                  _GameTile(
                    title: 'Аудио-раунд',
                    accent: context.palette.accent,
                    description: '60 секунд  ·  На слух',
                    info: best.audio == null
                        ? 'Выбирай написание'
                        : 'Рекорд  ·  ${best.audio} очк.',
                    icon: best.audio == null
                        ? Icons.play_arrow_rounded
                        : Icons.emoji_events_rounded,
                    art: _Art.audio,
                    onTap: () async {
                      await tts.refresh();
                      if (mounted) {
                        await play(
                          QuickGame(audio: true, store: store, words: GameWords.load(audio: true)),
                        );
                      }
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _GameTile extends StatelessWidget {
  const _GameTile({
    required this.title,
    required this.description,
    required this.info,
    required this.accent,
    required this.icon,
    required this.art,
    required this.onTap,
  });
  final String title, description, info;
  final Color accent;
  final IconData icon;
  final _Art art;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: Spacing.lg),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.headlineSmall),
                    Spacing.small,
                    Text(
                      description,
                      style: theme.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                    Spacing.large,
                    Row(
                      children: [
                        Icon(icon, size: 19, color: accent),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            info,
                            style: theme.textTheme.labelLarge!.copyWith(color: accent),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              SizedBox(
                width: MediaQuery.sizeOf(context).width < 400 ? 72 : 116,
                child: _GameArt(
                  art,
                  accent == context.palette.accent ? context.palette.gold : accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Art { speed, pairs, letters, audio }

class _GameArt extends StatelessWidget {
  const _GameArt(this.art, this.accent);
  final _Art art;
  final Color accent;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dark = context.palette.surfaceHigh;
    Widget block(double x, double y, double angle, double w, double h, Color tone, Widget face) =>
        Transform.translate(
          offset: Offset(x, y),
          child: Transform.rotate(
            angle: angle,
            child: Container(
              width: w,
              height: h,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                color: tone,
                border: Border.all(color: context.palette.border),
              ),
              child: face,
            ),
          ),
        );
    return ExcludeSemantics(
      child: FittedBox(
        child: SizedBox(
          width: 120,
          height: 116,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (art == _Art.audio) ...[
                Transform.translate(
                  offset: const Offset(0, 5),
                  child: Icon(Icons.headphones_rounded, size: 106, color: dark),
                ),
                Icon(Icons.headphones_rounded, size: 106, color: accent),
              ] else if (art == _Art.speed) ...[
                Transform.translate(
                  offset: const Offset(2, 5),
                  child: Icon(Icons.bolt_rounded, size: 118, color: dark),
                ),
                Icon(Icons.bolt_rounded, size: 118, color: accent),
                Positioned(
                  left: 4,
                  top: 26,
                  child: Icon(Icons.auto_awesome, size: 22, color: accent),
                ),
                Positioned(
                  bottom: 22,
                  right: 12,
                  child: Icon(Icons.star_rounded, size: 16, color: accent),
                ),
              ] else if (art == _Art.pairs) ...[
                block(
                  -20,
                  -8,
                  -.25,
                  61,
                  79,
                  dark,
                  Icon(Icons.star_rounded, color: accent, size: 38),
                ),
                block(19, 5, .20, 61, 79, accent, Icon(Icons.star_rounded, color: dark, size: 38)),
              ] else ...[
                block(
                  -20,
                  -14,
                  -.17,
                  58,
                  58,
                  dark,
                  Text(
                    'A',
                    style: TextStyle(color: c.onSurface, fontSize: 35, fontWeight: FontWeight.w900),
                  ),
                ),
                block(
                  19,
                  13,
                  .14,
                  60,
                  60,
                  accent,
                  Text(
                    '?',
                    style: TextStyle(
                      color: c.onSecondary,
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Positioned(
                  top: 2,
                  right: 13,
                  child: Icon(Icons.auto_awesome, size: 24, color: accent),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

abstract class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.store, required this.title});
  final GameStore store;
  final String title;
}

abstract class GameState<T extends GameScreen> extends State<T> {
  Widget content(BuildContext context);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(child: PageWidth(child: content(context))),
  );
}

// Timers only repaint the clock. Elapsed time is measured independently of
// the number of frames delivered while the application is in the background.
abstract class _TimedScreen extends GameScreen {
  const _TimedScreen({super.key, required super.store, required super.title, required this.words});
  final Future<GameWords> words;
}

abstract class _TimedState<T extends _TimedScreen> extends GameState<T> {
  late final GameWords words;
  final watch = Stopwatch();
  Timer? _timer;
  Timer? delay;
  bool loading = true, failed = false;
  bool ended = false;
  Duration get elapsed => watch.elapsed;
  void reset();
  void tick() => setState(() {});
  Widget board(BuildContext context);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await widget.words;
      if (!mounted) return;
      words = result;
      setState(() {
        loading = false;
        reset();
      });
    } catch (e) {
      debugPrint('Game words: $e');
      if (mounted) setState(() => failed = true);
    }
  }

  void startClock() {
    if (watch.isRunning) return;
    watch.start();
    // Both boards display whole seconds. The stopwatch still records exact times.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void stopClock() {
    _timer?.cancel();
    delay?.cancel();
    watch.stop();
  }

  void replay() {
    stopClock();
    watch.reset();
    setState(() {
      ended = false;
      reset();
    });
  }

  @override
  void dispose() {
    stopClock();
    super.dispose();
  }

  @override
  Widget content(BuildContext context) {
    if (failed) return const Center(child: Text('Не удалось загрузить слова.'));
    if (loading) return const Center(child: CircularProgressIndicator());
    return board(context);
  }
}

class _GameMessage extends StatelessWidget {
  const _GameMessage({
    required this.title,
    required this.description,
    required this.action,
    required this.onPressed,
    this.details,
    this.icon = Icons.auto_stories_rounded,
  });
  final String title, description, action;
  final IconData icon;
  final VoidCallback? onPressed;
  final Widget? details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(icon, color: context.palette.accent, size: 72),
            Spacing.medium,
            Text(title, style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
            Spacing.small,
            Text(description, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
            if (details != null) ...[Spacing.large, details!],
            Spacing.large,
            ChunkyButton(onPressed: onPressed, child: Text(action)),
            Spacing.small,
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('К играм')),
          ],
        ),
      ),
    );
  }
}

class _Result extends StatefulWidget {
  const _Result({
    this.replayLabel = "Сыграть ещё",
    required this.title,
    required this.summary,
    required this.save,
    required this.replay,
  });
  final String title, summary, replayLabel;
  final Future<String> Function() save;
  final VoidCallback replay;

  @override
  State<_Result> createState() => _ResultState();
}

class _ResultState extends State<_Result> {
  late var saved = widget.save();
  @override
  void initState() {
    super.initState();
    quests.game();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: saved,
    builder: (context, status) {
      final ready = status.connectionState == ConnectionState.done;
      return PopScope(
        canPop: ready,
        child: _GameMessage(
          icon: Icons.emoji_events_rounded,
          title: widget.title,
          description: widget.summary,
          details: Card(
            child: Padding(
              padding: Spacing.inset,
              child: status.hasError
                  ? TextButton(
                      onPressed: () => setState(() {
                        saved = widget.save();
                      }),
                      child: const Text('Сохранить рекорд ещё раз'),
                    )
                  : Text(
                      status.data ?? 'Сохраняем…',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
            ),
          ),
          action: widget.replayLabel,
          onPressed: ready ? widget.replay : null,
        ),
      );
    },
  );
}
