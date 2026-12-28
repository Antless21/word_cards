part of 'main.dart';

class PracticeTiles extends StatefulWidget {
  const PracticeTiles({super.key});
  @override
  State<PracticeTiles> createState() => _PracticeTilesState();
}

class _PracticeTilesState extends State<PracticeTiles> {
  bool loading = false;
  Future<void> open(Future<Widget> Function() load) async {
    if (loading) return;
    loading = true;
    try {
      final screen = await load();
      if (mounted) {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
      }
    } catch (error) {
      debugPrint('Practice: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось открыть упражнения. Попробуй ещё раз.')),
        );
      }
    } finally {
      loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget tile(String title, IconData icon, Color color, Future<Widget> Function() load) =>
        Expanded(
          child: Card(
            clipBehavior: Clip.antiAlias,
            margin: EdgeInsets.zero,
            child: InkWell(
              onTap: () => open(load),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Spacing.md, horizontal: 4),
                child: Column(
                  children: [
                    Icon(icon, color: color, size: 28),
                    Spacing.small,
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(title, style: Theme.of(context).textTheme.titleSmall),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    return Padding(
      padding: Spacing.inset,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            spacing: Spacing.sm,
            children: [
              tile(
                'Ловушки',
                Icons.warning_amber_rounded,
                context.palette.accent,
                () async => LessonScreen(
                  practice: true,
                  lesson: Lesson(
                    id: 'traps',
                    unit: 'practice',
                    title: 'Ловушки',
                    introWords: [],
                    exercises: await practiceContent.traps(),
                  ),
                ),
              ),
              tile(
                'Фразы',
                Icons.format_quote_rounded,
                context.palette.success,
                () async => _Phrases(await practiceContent.phrases()),
              ),
              tile('Диалоги', Icons.forum_rounded, c.primary, () async {
                final dialogues = await practiceContent.dialogues();
                return Scaffold(
                  appBar: AppBar(title: const Text('Диалоги')),
                  body: SafeArea(
                    child: PageWidth(
                      child: ListView(
                        padding: Spacing.inset,
                        children: [
                          for (final d in dialogues) ...[
                            Card(
                              child: ListTile(
                                leading: Icon(Icons.forum_outlined, color: c.primary),
                                title: Text(d.title),
                                subtitle: Text('${d.level} · Реплик: ${d.lines.length}'),
                                trailing: const Icon(Icons.chevron_right_rounded),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => DialogueScreen(dialogue: d)),
                                ),
                              ),
                            ),
                            Spacing.small,
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
          Spacing.small,
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(Icons.extension_outlined, color: c.primary),
              title: const Text('Фразовые глаголы'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => open(() async => PhrasalScreen(await practiceContent.phrasalVerbs())),
            ),
          ),
        ],
      ),
    );
  }
}

class _Phrases extends StatefulWidget {
  const _Phrases(this.items);
  final List<Phrase> items;
  @override
  State<_Phrases> createState() => _PhrasesState();
}

class _PhrasesState extends State<_Phrases> {
  Map<String, WordProgress> progress = {};
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    try {
      final data = await WordStore.load();
      if (mounted) setState(() => progress = data);
    } catch (error) {
      debugPrint('Phrase progress: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final topics = {for (final p in items) p.topic};
    Widget section(String? topic) {
      final deck = items
          .where((p) => topic == null || p.topic == topic)
          .map((p) => p.toCard())
          .toList();
      final title = topic ?? 'Все фразы';
      final learned = deck
          .where((w) => progress[w.reference]?.status == ProgressStatus.learned)
          .length;
      final studying = deck
          .where(
            (w) => [
              ProgressStatus.learning,
              ProgressStatus.review,
            ].contains(progress[w.reference]?.status),
          )
          .length;
      return Card(
        child: ListTile(
          contentPadding: Spacing.inset,
          leading: Icon(
            topic == null ? Icons.layers_rounded : Icons.format_quote_rounded,
            color: context.palette.success,
          ),
          title: Text(title),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${deck.map((w) => w.level).toSet().join(' / ')} · Выучено $learned/${deck.length}',
              ),
              if (studying > 0) Text('В изучении · $studying'),
              Spacing.small,
              SmoothProgress(value: learned / deck.length),
            ],
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => RoundSetup(
                  mode: PracticeMode.phrases,
                  topic: Topic('phrases', title, '💬'),
                  personalWords: deck,
                ),
              ),
            );
            if (mounted) await refresh();
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Фразы')),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: Spacing.inset,
            children: [
              section(null),
              Spacing.large,
              Text('По темам', style: Theme.of(context).textTheme.titleLarge),
              for (final topic in topics) ...[Spacing.small, section(topic)],
            ],
          ),
        ),
      ),
    );
  }
}
