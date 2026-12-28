part of 'main.dart';

class PhrasalScreen extends StatefulWidget {
  const PhrasalScreen(this.verbs, {super.key});
  final List<PhrasalVerb> verbs;
  @override
  State<PhrasalScreen> createState() => _PhrasalScreenState();
}

class _PhrasalScreenState extends State<PhrasalScreen> {
  String? level, base;
  VerbMode mode = VerbMode.translate;
  bool forward = settings.fromEnglish;
  int requested = settings.count;
  Map<String, WordProgress> progress = {};
  final groups = <String, List<PhrasalVerb>>{};
  @override
  void initState() {
    super.initState();
    for (final v in widget.verbs) {
      groups.putIfAbsent(v.base, () => []).add(v);
    }
    refresh();
  }

  Future<void> refresh() async {
    try {
      final current = await WordStore.load();
      if (mounted) setState(() => progress = current);
    } catch (e) {
      debugPrint('Phrasal progress: $e');
    }
  }

  Future<void> selectGroup() async {
    String query = '';
    final verbs = groups.keys.toList()
      ..sort((a, b) {
        final size = groups[b]!.length.compareTo(groups[a]!.length);
        return size != 0 ? size : a.compareTo(b);
      });
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: FractionallySizedBox(
          heightFactor: .85,
          child: StatefulBuilder(
            builder: (context, update) {
              final visible = verbs.where((v) => v.startsWith(query)).toList();
              return Column(
                children: [
                  Padding(
                    padding: Spacing.inset,
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'Найти глагол',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) => update(() => query = normalize(value)),
                    ),
                  ),
                  Expanded(
                    child: visible.isEmpty
                        ? const Center(child: Text('Глагол не найден'))
                        : ListView.builder(
                            itemCount: visible.length,
                            itemBuilder: (context, i) {
                              final name = visible[i];
                              final group = groups[name]!;
                              return ListTile(
                                selected: name == base,
                                title: Text(name),
                                subtitle: Text(group.take(4).map((v) => v.en).join(' · ')),
                                trailing: Text('${group.length}'),
                                onTap: () => Navigator.pop(context, name),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        base = selected;
        level = null;
      });
    }
  }

  // Other valid verbs with the same Russian prompt are accepted even if
  // the current group or level excludes them.
  late final translations = TranslationIndex(
    widget.verbs.map((v) => PhrasalCard(v, VerbMode.translate)),
  );

  Future<void> start(List<PhrasalVerb> verbs, int count) async {
    final deck = [for (final v in verbs) PhrasalCard(v, mode)];
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => WordCards(
          title: base == null ? mode.label : '$base · ${mode.label}',
          deck: deck,
          count: count,
          personal: false,
          translations: translations,
          fromEnglish: mode != VerbMode.translate || forward,
        ),
      ),
    );
    if (mounted) await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pool = base == null ? widget.verbs : groups[base]!;
    final deck = pool.where((v) => level == null || v.level == level).toList();
    final available = pool.map((v) => v.level).toSet();
    final total = deck.length;
    final choices = SettingsService.counts.where((n) => n <= total).toList();
    if (!choices.contains(total)) choices.add(total);
    final count = choices.contains(requested) ? requested : choices.last;
    final score = TopicProgress(deck.map((v) => progress[v.id]?.status ?? ProgressStatus.fresh));
    return Scaffold(
      appBar: AppBar(title: const Text('Фразовые глаголы')),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: Spacing.inset,
            children: [
              Text('Выбор глаголов', style: text.titleMedium),
              Spacing.small,
              Card(
                child: ListTile(
                  onTap: selectGroup,
                  leading: Icon(Icons.account_tree_outlined, color: context.palette.primary),
                  title: Text(base == null ? 'По глаголу' : 'Группа · $base'),
                  subtitle: Text(
                    base == null
                        ? 'get, take, look и другие'
                        : pool.take(4).map((e) => e.en).join(' · '),
                  ),
                  trailing: base == null
                      ? const Icon(Icons.expand_more)
                      : IconButton(
                          tooltip: 'Все глаголы',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            base = null;
                            level = null;
                          }),
                        ),
                ),
              ),
              Spacing.small,
              Wrap(
                spacing: Spacing.sm,
                children: [
                  for (final l in [null, ...available])
                    ChoiceChip(
                      label: Text(l ?? 'Все'),
                      selected: level == l,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => level = l),
                    ),
                ],
              ),
              Spacing.small,
              Text(
                'Выучено ${score.learned} из $total · Прогресс ${score.label}',
                style: text.bodySmall,
              ),
              Spacing.small,
              SmoothProgress(value: score.fraction),
              Spacing.large,
              Text('Упражнение', style: text.titleMedium),
              Spacing.small,
              for (final m in VerbMode.values) ...[
                Card(
                  color: mode == m ? Theme.of(context).colorScheme.primaryContainer : null,
                  child: ListTile(
                    onTap: () => setState(() => mode = m),
                    leading: Icon(
                      mode == m ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: mode == m ? Theme.of(context).colorScheme.onPrimaryContainer : null,
                    ),
                    title: Text(m.label),
                    textColor: mode == m ? Theme.of(context).colorScheme.onPrimaryContainer : null,
                    subtitle: Text(switch (m) {
                      VerbMode.translate => 'Введи перевод выражения',
                      VerbMode.particle => 'Выбери пропущенную частицу',
                      VerbMode.context => 'Найди значение по примеру',
                    }),
                  ),
                ),
                Spacing.small,
              ],
              if (mode == VerbMode.translate)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => forward = !forward),
                    icon: const Icon(Icons.swap_horiz_rounded),
                    label: Text(forward ? 'Английский → Русский' : 'Русский → Английский'),
                  ),
                ),
              Spacing.medium,
              Text('Глаголов за раунд', style: text.titleMedium),
              Spacing.small,
              Wrap(
                spacing: Spacing.sm,
                children: [
                  for (final n in choices)
                    ChoiceChip(
                      label: Text(n == total ? 'Все ($n)' : '$n'),
                      selected: n == count,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => requested = n),
                    ),
                ],
              ),
              if (base != null) ...[
                Spacing.large,
                Text('В этой группе · $total', style: text.titleMedium),
                Spacing.small,
                for (final v in deck)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(v.en),
                    subtitle: Text('${v.level} · ${v.meanings.map((m) => m.ru.first).join(' · ')}'),
                    trailing: SpeechButton(v.en),
                  ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: PageWidth(
          child: Padding(
            padding: Spacing.inset,
            child: ChunkyButton(
              onPressed: count == 0 ? null : () => start(deck, count),
              child: Text('Начать · $count'),
            ),
          ),
        ),
      ),
    );
  }
}

class _VerbTask extends StatelessWidget {
  const _VerbTask({
    super.key,
    required this.task,
    required this.selected,
    required this.result,
    required this.onSelect,
  });
  final VerbQuestion task;
  final String selected;
  final AnswerResult? result;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final particle = task.mode == VerbMode.particle;
    final revealed = result != null;
    final parts = task.meaning.gap.split('___');
    final value = revealed ? task.answer : selected;
    final right = result?.accepted == true;
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: revealed ? (right ? palette.successSurface : palette.errorSurface) : null,
          child: Padding(
            padding: Spacing.inset,
            child: Column(
              children: [
                Text(
                  particle ? 'Вставь частицу' : 'Что означает глагол в этом предложении?',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                Spacing.medium,
                if (!particle) ...[
                  Text(
                    task.meaning.example.en,
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  Spacing.small,
                  Text(task.head, style: theme.textTheme.titleMedium?.copyWith(color: c.primary)),
                ] else ...[
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: parts.first),
                        TextSpan(
                          text: value.isEmpty ? '___' : value,
                          style: TextStyle(color: revealed ? palette.success : c.primary),
                        ),
                        TextSpan(text: parts.last),
                      ],
                    ),
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  Spacing.small,
                  Text(task.meaning.example.ru, textAlign: TextAlign.center),
                ],
                if (revealed && !right && selected.isNotEmpty) ...[
                  Spacing.small,
                  Text('Твой ответ: $selected', style: TextStyle(color: palette.error)),
                ],
              ],
            ),
          ),
        ),
        if (!revealed) ...[
          Spacing.medium,
          if (particle)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                for (final option in task.options)
                  ChoiceChip(
                    label: Text(option),
                    showCheckmark: false,
                    selected: option == selected,
                    onSelected: (on) => onSelect(on ? option : ''),
                  ),
              ],
            )
          else
            for (final option in task.options) ...[
              if (selected == option)
                FilledButton(
                  onPressed: () => onSelect(''),
                  child: Text(option, textAlign: TextAlign.center),
                )
              else
                OutlinedButton(
                  onPressed: () => onSelect(option),
                  child: Text(option, textAlign: TextAlign.center),
                ),
              Spacing.small,
            ],
          Spacing.medium,
        ] else
          Spacing.small,
      ],
    );
  }
}
