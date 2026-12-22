part of 'main.dart';

class RoundSetup extends StatefulWidget {
  const RoundSetup({
    super.key,
    required this.mode,
    this.topic,
    this.personalWords = const [],
    this.initialCount,
    this.daily = false,
    this.embedded = false,
    this.practiced = const {},
  });
  final PracticeMode mode;
  final Topic? topic;
  final List<Word> personalWords;
  final int? initialCount;
  final bool daily, embedded;
  final Set<String> practiced;
  @override
  State<RoundSetup> createState() => _RoundSetupState();
}

class _RoundSetupState extends State<RoundSetup> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool get personal => widget.mode == PracticeMode.dictionary;
  bool get phrases => widget.mode == PracticeMode.phrases;
  bool get byTopic => widget.mode == PracticeMode.topics || phrases;
  late bool fromEnglish = settings.fromEnglish;
  late List<Word> pool;
  late List<String> availableLevels;
  late Set<String> selectedLevels;
  late List<Word> deck;
  late List<int> choices;
  late int count;
  int get initial => min(widget.initialCount ?? settings.count, settings.count);
  bool get all => selectedLevels.length == availableLevels.length;

  @override
  void initState() {
    super.initState();
    _loadPool();
  }

  @override
  void didUpdateWidget(RoundSetup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode != oldWidget.mode ||
        widget.personalWords != oldWidget.personalWords ||
        widget.daily != oldWidget.daily ||
        widget.initialCount != oldWidget.initialCount) {
      _loadPool();
    }
  }

  void _loadPool() {
    pool = personal || byTopic ? widget.personalWords : repository.words();
    availableLevels = phrases ? pool.map((w) => w.level).toSet().toList() : levels;
    count = initial;
    _selectLevels(byTopic ? availableLevels.toSet() : {settings.level});
  }

  void _selectLevels(Set<String> selection) {
    selectedLevels = selection;
    deck = personal || all ? pool : pool.where((w) => selection.contains(w.level)).toList();
    final total = deck.length;
    choices = <int>{
      for (final n in SettingsService.counts)
        if (n <= total) n,
      // «На сегодня» предлагает остаток цели вместо всего словаря уровня.
      if (widget.daily && initial > 0 && initial <= total) initial else if (total > 0) total,
    }.toList()..sort();
    if (!choices.contains(count)) count = choices.lastOrNull ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final text = theme.textTheme;
    final title =
        widget.topic?.name ??
        (personal
            ? 'Мои слова'
            : widget.daily
            ? 'На сегодня'
            : 'Уровни');
    Future<void> start() async {
      final count = this.count;
      final fresh = widget.daily
          ? deck
                .where(
                  (w) => !widget.practiced.contains(w.statsKey(true).split(':').skip(1).join(':')),
                )
                .toList()
          : deck;
      var chosen = fresh.length >= count ? fresh : deck;
      if (widget.daily && widget.practiced.isEmpty) {
        final goals = goalTopics(settings.goal).take(2);
        final relevant = chosen.where((w) => w.topics.any(goals.contains)).toList();
        if (relevant.length >= count) chosen = relevant;
      }
      if (widget.daily && settings.level != 'A1' && count > 1) {
        final progress = await WordStore.load();
        if (!context.mounted) return;
        final due = repository
            .words()
            .where(
              (w) =>
                  !selectedLevels.contains(w.level) &&
                  progress[w.id]?.nextReviewAt?.isAfter(DateTime.now()) == false,
            )
            .take(min(4, count ~/ 2))
            .toList();
        if (due.isNotEmpty) {
          chosen = [...due, ...(chosen.toList()..shuffle()).take(count - due.length)];
        }
      }
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => WordCards(
            title: title,
            personal: personal,
            deck: chosen,
            count: count,
            fromEnglish: fromEnglish,
          ),
        ),
      );
    }

    Widget label(String value) => Text(value, style: text.titleMedium);
    return Scaffold(
      appBar: widget.embedded ? null : AppBar(title: Text(title, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: const EdgeInsets.all(Spacing.lg),
            children: [
              Text(
                'Настройка раунда',
                style: text.headlineSmall!.copyWith(fontWeight: FontWeight.w700),
              ),
              Spacing.large,
              if (!personal && availableLevels.length > 1) ...[
                label('Уровень'),
                Spacing.small,
                SegmentedButton<String>(
                  multiSelectionEnabled: true,
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Spacing.sm)),
                  ),
                  segments: [
                    for (final name in [...availableLevels, 'Все'])
                      ButtonSegment(value: name, label: Text(name)),
                  ],
                  selected: all ? {'Все'} : selectedLevels,
                  onSelectionChanged: (next) {
                    final selection = next.contains('Все') && !all
                        ? availableLevels.toSet()
                        : (next.toSet()..remove('Все'));
                    if (selection.isNotEmpty) setState(() => _selectLevels(selection));
                  },
                ),
                Spacing.small,
                Text(
                  widget.topic?.custom == true && pool.any((w) => w.personalId != null)
                      ? 'Личные слова без уровня входят в «Все».'
                      : 'Можно выбрать несколько уровней.',
                  style: text.bodySmall,
                ),
                Spacing.large,
              ],
              if (choices.isNotEmpty) ...[
                label(phrases ? 'Фраз за раунд' : 'Слов за раунд'),
                Spacing.small,
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    for (final n in choices)
                      ChoiceChip(
                        label: Text(
                          n == deck.length && !SettingsService.counts.contains(n)
                              ? 'Все ($n)'
                              : '$n',
                        ),
                        showCheckmark: false,
                        selected: count == n,
                        selectedColor: c.primary,
                        labelStyle: text.labelLarge?.copyWith(
                          color: count == n ? c.onPrimary : c.onSurface,
                        ),
                        onSelected: (_) => setState(() => count = n),
                      ),
                  ],
                ),
                Spacing.small,
                Text('В раунде ${wordCount(count, phrases: phrases)}', style: text.bodyMedium),
                if (widget.daily && count == initial && !SettingsService.counts.contains(count))
                  Text(
                    'До цели осталось ${wordCount(count)}. Можно выбрать другой размер раунда.',
                    style: text.bodySmall,
                  ),
                Spacing.large,
              ],
              label('Направление перевода'),
              Spacing.small,
              Card(
                child: Padding(
                  padding: Spacing.inset,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          fromEnglish ? 'Английский' : 'Русский',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton.filledTonal(
                        tooltip: 'Сменить направление',
                        icon: const Icon(Icons.swap_horiz_rounded),
                        onPressed: () => setState(() => fromEnglish = !fromEnglish),
                      ),
                      Expanded(
                        child: Text(
                          fromEnglish ? 'Русский' : 'Английский',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Spacing.large,
              if (count == 0) ...[
                Text(
                  phrases
                      ? 'На выбранных уровнях нет фраз. Выбери другой уровень или «Все».'
                      : 'На выбранных уровнях нет слов. Выбери другой уровень или «Все».',
                ),
                Spacing.medium,
              ],
              ChunkyButton(onPressed: count == 0 ? null : start, child: const Text('Начать')),
            ],
          ),
        ),
      ),
    );
  }
}
