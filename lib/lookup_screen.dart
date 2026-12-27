part of 'main.dart';

class _LookupSearch extends StatefulWidget {
  const _LookupSearch({required this.onSaved});
  final Future<void> Function() onSaved;
  @override
  State<_LookupSearch> createState() => _LookupSearchState();
}

class _LookupSearchState extends State<_LookupSearch> {
  final search = TextEditingController();
  Future<List<SearchHit>>? results;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void find(String text) => setState(() {
    results = text.trim().isEmpty ? null : lookup.search(text);
  });

  Future<void> open(SearchHit hit) async {
    FocusScope.of(context).unfocus();
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _ArticlePage(hit: hit)),
    );
    if (mounted && changed == true) await widget.onSaved();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextField(
        controller: search,
        onChanged: find,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Слово или перевод',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: results == null
              ? null
              : IconButton(
                  tooltip: 'Очистить поиск',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    search.clear();
                    find('');
                  },
                ),
        ),
      ),
      Expanded(
        child: results == null
            ? ListView(
                children: [
                  Spacing.medium,
                  Text('20 000 слов', style: Theme.of(context).textTheme.titleLarge),
                  Spacing.small,
                  const Text('Введи начало слова по-английски или по-русски.'),
                  Spacing.medium,
                  Wrap(
                    spacing: Spacing.sm,
                    children: [
                      for (final term in ['home', 'work', 'light', 'right'])
                        ActionChip(
                          label: Text(term),
                          onPressed: () {
                            search.text = term;
                            find(term);
                          },
                        ),
                    ],
                  ),
                ],
              )
            : FutureBuilder<List<SearchHit>>(
                future: results,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: () => find(search.text),
                        child: const Text('Повторить поиск'),
                      ),
                    );
                  }
                  final hits = snapshot.requireData;
                  if (hits.isEmpty) return const Center(child: Text('Ничего не найдено'));
                  return ListView.builder(
                    key: ValueKey(search.text),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: hits.length,
                    itemBuilder: (context, i) {
                      final hit = hits[i];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(hit.en),
                        subtitle: Text(hit.ru),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => open(hit),
                      );
                    },
                  );
                },
              ),
      ),
    ],
  );
}

class _ArticlePage extends StatefulWidget {
  const _ArticlePage({required this.hit});
  final SearchHit hit;
  @override
  State<_ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends State<_ArticlePage> {
  String get en => widget.hit.en;
  late Future<List<Sense>> article = load();
  bool expanded = false, saving = false;
  Future<List<Sense>> load() async {
    if (!repository.isLoaded) await repository.load();
    final senses = combinedSenses(
      repository.translations.courseArticle(en),
      await lookup.article(en),
    );
    final first = senses.indexWhere(
      (s) => s.ru.any((t) => normalize(t) == normalize(widget.hit.ru)),
    );
    if (first > 0) senses.insert(0, senses.removeAt(first));
    return senses;
  }

  Future<void> save(Sense sense) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final prefs = SharedPreferencesAsync();
      final entries = await readDictionary(prefs);
      if (entries.any(
        (e) =>
            normalize(e.word) == normalize(en) &&
            (e.pos == null || e.pos == sense.pos) &&
            alternatives(e.translation).any((t) => sense.ru.map(normalize).contains(normalize(t))),
      )) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Это значение уже в моих словах')));
        }
        return;
      }
      final now = DateTime.now().toUtc();
      entries.insert(
        0,
        DictionaryEntry(
          now.microsecondsSinceEpoch.toString(),
          en,
          sense.ru.join('; '),
          '',
          pos: sense.pos,
          updatedAt: now.toIso8601String(),
        ),
      );
      await prefs.setString(dictionaryKey, jsonEncode(entries));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('«$en» добавлено в мои слова')));
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Не удалось сохранить слово')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(en), actions: [SpeechButton(en)]),
    body: SafeArea(
      child: PageWidth(
        child: FutureBuilder<List<Sense>>(
          future: article,
          builder: (context, snapshot) {
            if (snapshot.hasError || snapshot.data?.isEmpty == true) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(() => article = load()),
                  child: const Text('Загрузить ещё раз'),
                ),
              );
            }
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final all = snapshot.requireData;
            final groups = <String, List<Sense>>{};
            for (final s in all.take(expanded ? all.length : 3)) {
              groups.putIfAbsent(s.pos, () => []).add(s);
            }
            final text = Theme.of(context).textTheme;
            return ListView(
              padding: Spacing.inset,
              children: [
                for (final group in groups.values) ...[
                  Text(
                    group.first.label,
                    style: text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.primary),
                  ),
                  for (final s in group)
                    Card(
                      child: Padding(
                        padding: Spacing.inset,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(s.ru.join(', '), style: text.titleLarge),
                            if (s.enSynonyms.isNotEmpty) ...[
                              Spacing.small,
                              Text('Синонимы: ${s.enSynonyms.join(', ')}'),
                            ],
                            if (s.example case final example?) ...[
                              Spacing.small,
                              Text(example.en),
                              Text(example.ru, style: text.bodySmall),
                            ],
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: saving ? null : () => save(s),
                                icon: const Icon(Icons.bookmark_add_outlined),
                                label: const Text('В мои слова'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Spacing.small,
                ],
                if (all.length > 3)
                  OutlinedButton(
                    onPressed: () => setState(() => expanded = !expanded),
                    child: Text(expanded ? 'Свернуть' : 'Ещё значения'),
                  ),
                SourceLink(
                  'Викисловарь · История статьи',
                  'https://en.wiktionary.org/w/index.php?title=${Uri.encodeComponent(en.replaceAll(' ', '_'))}&action=history',
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
