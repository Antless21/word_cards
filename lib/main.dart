import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'about_repository.dart';
import 'quest_service.dart';
import 'motivation.dart';
import 'onboarding.dart';
import 'reminders.dart';
import 'effects.dart';
import 'activity_calendar.dart';
import 'word_store.dart';
import 'progress_engine.dart';
import 'course_path.dart';
import 'course.dart' show Lesson;
import 'lesson_screen.dart';
import 'practice_content.dart';
import 'phrasal.dart';
import 'dialogue_screen.dart';
import 'settings_service.dart';
import 'tts_service.dart';
import 'dictionary.dart';
import 'lookup.dart';
import 'games.dart';
import 'learning_progress.dart';
import 'repository.dart';
import 'theme.dart';
import 'training.dart';
import 'word_details.dart';
import 'sources.dart';
import 'backup.dart';
import 'support.dart';

import 'package:file_picker/file_picker.dart';

export 'dictionary.dart';
export 'learning_progress.dart' show statsKey, readStats;

part 'home.dart';
part 'navigation.dart';
part 'practice_tiles.dart';
part 'phrasal_screen.dart';
part 'profile.dart';
part 'settings_screen.dart';
part 'about_screen.dart';
part 'backup_actions.dart';
part 'round_setup.dart';
part 'word_face.dart';
part 'lookup_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await UserBackup.recover();
  await settings.load();
  tts.refresh();
  runApp(WordCardsApp(startup: repository.load().then((_) => initializeMotivation())));
}

class WordCardsApp extends StatelessWidget {
  const WordCardsApp({super.key, this.startup});
  final Future<void>? startup;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => MaterialApp(
      title: kIsWeb ? 'Словотрек — английские слова по карточкам онлайн' : 'Английские карточки',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: settings.theme,
      builder: (context, child) {
        final page = kIsWeb ? PageWidth.appBuilder(context, child) : child!;
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(disableAnimations: media.disableAnimations || !settings.animations),
          child: page,
        );
      },
      home: FutureBuilder<void>(
        future: startup ?? (repository.isLoaded ? null : repository.load()),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: main,
                  child: const Text('Ошибка загрузки базы. Повторить'),
                ),
              ),
            );
          }
          if (!repository.isLoaded ||
              (startup != null && snapshot.connectionState != ConnectionState.done)) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (!settings.onboarded) return const Onboarding();
          return const MotivationHost(child: MainMenu());
        },
      ),
    ),
  );
}

enum PracticeMode { levels, topics, dictionary, phrases }

enum StatsStatus { loading, ready, saving, readError, writeError }

class DictionaryPage extends StatefulWidget {
  const DictionaryPage({super.key, this.active = true});
  final bool active;

  @override
  State<DictionaryPage> createState() => _DictionaryPageState();
}

class _DictionaryPageState extends State<DictionaryPage> {
  @override
  void didUpdateWidget(DictionaryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) load();
  }

  bool browse = false;
  final search = TextEditingController();
  late final preferences = SharedPreferencesAsync();
  List<DictionaryEntry> entries = [];
  Map<String, WordProgress> wordStates = {};
  String order = 'Сначала новые';
  ProgressStatus statusOf(DictionaryEntry entry) {
    final card = entry.toCard();
    final known = repository.matching(card.en.first, card.ru);
    return (wordStates[card.reference] ?? wordStates[known?.id])?.status ?? ProgressStatus.fresh;
  }

  bool loading = true;
  bool loadFailed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final restored = await readDictionary(preferences);
      final states = await WordStore.load();
      if (!mounted) return;
      setState(() {
        entries = restored;
        wordStates = states;
        loading = false;
        loadFailed = false;
      });
    } catch (error) {
      debugPrint('Dictionary read failed: ${error.runtimeType}');
      if (!mounted) return;
      setState(() {
        loading = false;
        loadFailed = true;
      });
    }
  }

  Future<void> restoreEntry(DictionaryEntry entry, int index) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final current = await readDictionary(preferences);
      if (current.any((item) => item.id == entry.id)) return;
      current.insert(min(index, current.length), entry);
      await preferences.setString(dictionaryKey, jsonEncode(current));
      if (mounted) setState(() => entries = current);
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Не удалось восстановить слово'),
          action: SnackBarAction(label: 'Повторить', onPressed: () => restoreEntry(entry, index)),
        ),
      );
    }
  }

  void changeEntry({int? index, bool deleting = false}) {
    FocusScope.of(context).unfocus();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EntryDialog(
        entry: index == null ? null : entries[index],
        deleting: deleting,
        onSubmit: (entry) async {
          final updated = entries.toList();
          DictionaryEntry? removed;
          if (index == null) {
            updated.insert(0, entry!);
          } else if (entry == null) {
            removed = updated.removeAt(index);
          } else {
            updated[index] = entry;
          }
          await preferences.setString(dictionaryKey, jsonEncode(updated));
          if (!mounted) return;
          setState(() {
            entries = updated;
            if (index == null || entries.isEmpty) search.clear();
          });
          if (removed case final deleted?) {
            ScaffoldMessenger.of(context)
              ..removeCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text('Слово «${deleted.word}» удалено'),
                  action: SnackBarAction(
                    label: 'Отменить',
                    onPressed: () => restoreEntry(deleted, index!),
                  ),
                ),
              );
          }
        },
      ),
    );
  }

  Future<void> practice() async {
    FocusScope.of(context).unfocus();
    final cards = entries.map((entry) => entry.toCard()).toList();
    if (cards.any((card) => card.en.isEmpty || card.ru.isEmpty)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Проверьте пустые варианты в словаре.')));
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RoundSetup(mode: PracticeMode.dictionary, personalWords: cards),
      ),
    );
    if (mounted) await load();
  }

  @override
  void dispose() {
    tts.stop();
    search.dispose();
    super.dispose();
  }

  Widget buildEntry(int index) {
    final entry = entries[index];
    final translations = entry.displayTranslations;
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Row(
        children: [
          Expanded(child: Text(entry.word, style: theme.textTheme.titleMedium)),
          SpeechButton(alternatives(entry.word).first),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(translations.firstOrNull ?? entry.translation),
          if (translations.length > 1)
            Text('Также: ${translations.skip(1).join(', ')}', style: theme.textTheme.bodyMedium),
          Text(
            statusOf(entry).label,
            style: theme.textTheme.labelMedium?.copyWith(color: context.palette.primary),
          ),
          if (entry.note.isNotEmpty) Text(entry.note, style: theme.textTheme.bodySmall),
        ],
      ),
      onTap: () => changeEntry(index: index),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Изменить',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => changeEntry(index: index),
          ),
          IconButton(
            tooltip: 'Удалить',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => changeEntry(index: index, deleting: true),
          ),
        ],
      ),
    );
  }

  Widget buildDictionary() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (loadFailed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Не удалось загрузить словарь.'),
            TextButton(
              onPressed: () {
                setState(() => loading = true);
                load();
              },
              child: const Text('Попробовать снова'),
            ),
          ],
        ),
      );
    }

    final query = normalize(search.text);
    final visible = [
      for (int index = 0; index < entries.length; index++)
        if (query.isEmpty || entries[index].matches(query)) index,
    ];
    if (order != 'Сначала новые') {
      visible.sort((a, b) {
        final left = entries[a], right = entries[b];
        final result = switch (order) {
          'По статусу' => statusOf(left).index.compareTo(statusOf(right).index),
          'По переводу' => normalize(left.translation).compareTo(normalize(right.translation)),
          _ => normalize(left.word).compareTo(normalize(right.word)),
        };
        return result == 0 ? a.compareTo(b) : result;
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          children: [
            ChunkyButton(
              onPressed: () => changeEntry(),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add),
                  SizedBox(width: Spacing.sm),
                  Text('Добавить'),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: entries.isEmpty ? null : practice,
              icon: const Icon(Icons.replay),
              label: const Text('Повторить'),
            ),
          ],
        ),
        if (entries.isEmpty)
          const Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusIcon(Icons.menu_book_outlined),
                    Text(
                      'Словарь пока пуст.\nДобавьте слово и перевод, чтобы начать повторение.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          )
        else ...[
          const SizedBox(height: Spacing.md),
          TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Поиск по словарю',
              prefixIcon: const Icon(Icons.search),

              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Очистить поиск',
                      onPressed: () => setState(search.clear),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<String>(
              tooltip: 'Сортировка',
              initialValue: order,
              onSelected: (s) => setState(() => order = s),
              itemBuilder: (_) => [
                for (final s in ['Сначала новые', 'По алфавиту', 'По переводу', 'По статусу'])
                  PopupMenuItem(value: s, child: Text(s)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sort, size: 20),
                    const SizedBox(width: 8),
                    Flexible(child: Text(order)),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? const Center(child: Text('Ничего не найдено'))
                : ListView.separated(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, position) => buildEntry(visible[position]),
                  ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Словарь'),
      actions: [
        TextButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const TopicGrid(manage: true)),
          ),
          icon: const Icon(Icons.folder_outlined),
          label: const Text('Мои темы'),
        ),
      ],
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Spacing.md, Spacing.md, Spacing.md, 0),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Мои слова')),
                  ButtonSegment(value: true, label: Text('Поиск слов')),
                ],
                selected: {browse},
                onSelectionChanged: (v) {
                  FocusScope.of(context).unfocus();
                  setState(() => browse = v.single);
                },
              ),
            ),
            Spacing.small,
            Expanded(child: browse ? _LookupSearch(onSaved: load) : buildDictionary()),
          ],
        ),
      ),
    ),
  );
}

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({required this.entry, required this.deleting, required this.onSubmit});

  final DictionaryEntry? entry;
  final bool deleting;
  final Future<void> Function(DictionaryEntry?) onSubmit;

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  final form = GlobalKey<FormState>();
  late String word;
  late String translation;
  late String note;
  bool saving = false;
  bool failed = false;

  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    form.currentState!.save();
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      final id = widget.entry?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
      await widget.onSubmit(
        widget.deleting
            ? null
            : DictionaryEntry(
                id,
                word,
                translation,
                note,
                pos: widget.entry?.word == word && widget.entry?.translation == translation
                    ? widget.entry?.pos
                    : null,
                updatedAt: DateTime.now().toUtc().toIso8601String(),
              ),
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      debugPrint('Dictionary write failed: ${error.runtimeType}');
      if (!mounted) return;
      setState(() {
        saving = false;
        failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final title = entry == null ? 'Новое слово' : 'Изменить слово';
    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: Spacing.md, vertical: Spacing.lg),
        title: Text(widget.deleting ? 'Удалить слово?' : title),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.deleting)
                Text('${entry!.word} — ${entry.translation}')
              else ...[
                Spacing.small,
                TextFormField(
                  initialValue: entry?.word,
                  enabled: !saving,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Слово на английском'),
                  validator: (value) => alternatives(value!).isEmpty ? 'Введите слово' : null,
                  onSaved: (value) => word = value!.trim(),
                ),
                Spacing.medium,
                TextFormField(
                  initialValue: entry?.translation,
                  enabled: !saving,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Перевод на русский'),
                  validator: (value) => alternatives(value!).isEmpty ? 'Введите перевод' : null,
                  onSaved: (value) => translation = value!.trim(),
                ),
                Spacing.small,
                Text(
                  'Несколько переводов разделяй точкой с запятой. Например, отель; гостиница.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Spacing.medium,
                TextFormField(
                  initialValue: entry?.note,
                  enabled: !saving,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(labelText: 'Заметка (необязательно)'),
                  onSaved: (value) => note = value?.trim() ?? '',
                ),
              ],
              if (failed)
                Text(
                  'Не удалось сохранить изменения. Попробуйте ещё раз.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          ChunkyButton(
            onPressed: saving ? null : submit,
            error: widget.deleting,
            child: Text(widget.deleting ? 'Удалить' : 'Сохранить'),
          ),
        ],
      ),
    );
  }
}

class TopicGrid extends StatefulWidget {
  const TopicGrid({super.key, this.manage = false, this.embedded = false, this.parent});
  final bool manage, embedded;
  final Topic? parent;
  @override
  State<TopicGrid> createState() => _TopicGridState();
}

class _TopicGridState extends State<TopicGrid> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  // The grid stays alive while a round is played on the levels tab.
  TabController? _tabs;
  bool _onTopics = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = widget.embedded ? DefaultTabController.maybeOf(context) : null;
    if (_tabs == tabs) return;
    _tabs?.removeListener(_tabChanged);
    _tabs = tabs;
    _onTopics = tabs?.index == 1;
    tabs?.addListener(_tabChanged);
  }

  void _tabChanged() {
    final selected = _tabs?.index == 1;
    if (selected && !_onTopics) load();
    _onTopics = selected;
  }

  @override
  void dispose() {
    _tabs?.removeListener(_tabChanged);
    super.dispose();
  }

  List<Topic> custom = [];
  Map<String, WordProgress> stats = {};
  List<Word> personal = [];
  bool loading = true;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final topics = await readCustomTopics();
      final progress = await WordStore.load();
      final entries = await readDictionary(SharedPreferencesAsync());
      if (!mounted) return;
      setState(() {
        custom = topics;
        stats = progress;
        personal = [for (final entry in entries) entry.toCard()]
          ..removeWhere((w) => w.en.isEmpty || w.ru.isEmpty);
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  Future<void> edit([Topic? topic]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TopicEditor(original: topic, existing: custom, personal: personal),
      ),
    );
    if (saved == true) await load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final topics =
        widget.parent?.subtopics ??
        [
          ...custom,
          if (!widget.manage) ...prioritizeTopics(repository.topics(), (t) => t.id, settings.goal),
        ];
    final lookup = {
      for (final word in [...repository.words(), ...personal]) word.reference: word,
    };
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: widget.embedded
            ? null
            : Text(widget.parent?.name ?? (widget.manage ? 'Мои темы' : 'Темы')),
        actions: [
          if (widget.parent == null)
            TextButton.icon(
              onPressed: loading || failed ? null : () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('Новая тема'),
            ),
        ],
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : failed
            ? Center(
                child: TextButton(
                  onPressed: load,
                  child: const Text('Не удалось загрузить темы. Повторить'),
                ),
              )
            : topics.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(Spacing.lg),
                  child: Text(
                    'Создай тему и добавь в неё слова из базы или своего словаря.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : PageWidth(
                child: GridView.builder(
                  padding: const EdgeInsets.all(Spacing.md),
                  itemCount: topics.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisExtent:
                        184 + max(0.0, MediaQuery.textScalerOf(context).scale(16) - 16) * 5,
                    mainAxisSpacing: Spacing.md,
                    crossAxisSpacing: Spacing.md,
                  ),
                  itemBuilder: (context, i) {
                    final t = topics[i];
                    final cards = t.custom
                        ? t.members.map((id) => lookup[id]).whereType<Word>().toList()
                        : widget.parent != null
                        ? repository
                              .words(topic: widget.parent!.id)
                              .where((w) => w.subtopics.contains(t.id))
                              .toList()
                        : repository
                              .words(topic: t.id)
                              .where(
                                (w) =>
                                    t.subtopics.isEmpty ||
                                    t.subtopics.any((s) => w.subtopics.contains(s.id)),
                              )
                              .toList();
                    final progress = TopicProgress(
                      cards.map((word) => stats[word.reference]?.status ?? ProgressStatus.fresh),
                    );
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        onTap: () async {
                          if (widget.manage || cards.isEmpty) {
                            await edit(t);
                            return;
                          }
                          await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => t.subtopics.isNotEmpty
                                  ? TopicGrid(parent: t)
                                  : RoundSetup(
                                      mode: PracticeMode.topics,
                                      topic: t,
                                      personalWords: cards,
                                    ),
                            ),
                          );
                          if (mounted) await load();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(Spacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).brightness == Brightness.dark
                                          ? context.palette.textPrimary
                                          : context.palette.surfaceHigh,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: SizedBox.square(
                                      dimension: 44,
                                      child: Center(
                                        child: Text(
                                          t.icon,
                                          style: const TextStyle(fontSize: 26, height: 1.15),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (t.custom && !widget.manage)
                                    IconButton(
                                      tooltip: 'Изменить тему',
                                      icon: const Icon(Icons.edit_outlined, size: 19),
                                      onPressed: () => edit(t),
                                    ),
                                ],
                              ),
                              const Spacer(),
                              Text(
                                t.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Spacing.small,
                              _TopicMeter(progress),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class _TopicMeter extends StatelessWidget {
  const _TopicMeter(this.progress);

  final TopicProgress progress;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  progress.label,
                  semanticsLabel: 'Прогресс темы ${progress.label}',
                  style: text.labelLarge,
                ),
              ),
            ),
            const SizedBox(width: Spacing.sm),
            Flexible(
              flex: 2,
              child: Tooltip(
                message: 'Выучено слов',
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle_outline, size: 15),
                      const SizedBox(width: 4),
                      Text(
                        '${progress.learned}/${progress.total}',
                        semanticsLabel: 'Выучено ${progress.learned} из ${progress.total}',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        Spacing.small,
        SmoothProgress(value: progress.fraction),
      ],
    );
  }
}

class TopicEditor extends StatefulWidget {
  const TopicEditor({super.key, this.original, required this.existing, required this.personal});
  final Topic? original;
  final List<Topic> existing;
  final List<Word> personal;
  @override
  State<TopicEditor> createState() => _TopicEditorState();
}

class _TopicEditorState extends State<TopicEditor> {
  late String name = widget.original?.name ?? '';
  late String icon = widget.original?.icon ?? '⭐';
  late final selected = {...?widget.original?.members};
  late final all = [...widget.personal, ...repository.words()];
  String query = '';
  String? error;
  bool saving = false;
  bool personalOnly = false;
  bool pickedOnly = false;
  @override
  void initState() {
    super.initState();
    selected.retainAll(all.map((w) => w.reference).toSet());
  }

  Future<void> save() async {
    if (saving) return;
    if (name.trim().isEmpty) {
      setState(() => error = 'Введи название');
      return;
    }
    if ([
      ...widget.existing,
      ...repository.topics(),
    ].any((t) => t.id != widget.original?.id && normalize(t.name) == normalize(name))) {
      setState(() => error = 'Такая тема уже есть');
      return;
    }
    setState(() => saving = true);
    try {
      final topic = Topic(
        widget.original?.id ?? 'custom_${DateTime.now().microsecondsSinceEpoch}',
        name.trim(),
        icon,
        members: selected,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
      final updated = [topic, ...widget.existing.where((t) => t.id != topic.id)];
      await SharedPreferencesAsync().setString(personalTopicsKey, jsonEncode(updated));
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Не удалось сохранить тему';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = all
        .where(
          (w) =>
              (!personalOnly || w.personalId != null) &&
              (!pickedOnly || selected.contains(w.reference)) &&
              (query.isEmpty || [...w.en, ...w.ru].any((s) => normalize(s).contains(query))),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.original == null ? 'Новая тема' : 'Изменить тему')),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Spacing.md, Spacing.sm, Spacing.md, 0),
                child: Column(
                  children: [
                    TextFormField(
                      initialValue: name,
                      onChanged: (s) => name = s,
                      maxLength: 36,
                      decoration: InputDecoration(labelText: 'Название темы', errorText: error),
                    ),
                    SizedBox(
                      height: 52,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final symbol in [
                            '⭐',
                            '❤️',
                            '💼',
                            '🏡',
                            '📚',
                            '🎨',
                            '🎧',
                            '🌍',
                            '☕',
                            '🚀',
                            '🐾',
                            '🌿',
                            '✈️',
                            '🎯',
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: Spacing.sm),
                              child: ChoiceChip(
                                showCheckmark: false,
                                selected: icon == symbol,
                                label: Text(symbol, style: const TextStyle(fontSize: 21)),
                                onSelected: (_) => setState(() => icon = symbol),
                              ),
                            ),
                        ],
                      ),
                    ),
                    TextField(
                      onChanged: (value) => setState(() => query = normalize(value)),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Поиск слов и переводов',
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilterChip(
                          label: const Text('Мои слова'),
                          selected: personalOnly,
                          onSelected: (v) => setState(() => personalOnly = v),
                        ),
                        FilterChip(
                          label: Text('Выбрано: ${selected.length}'),
                          selected: pickedOnly,
                          onSelected: (v) => setState(() => pickedOnly = v),
                        ),
                      ],
                    ),
                    if (visible.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(Spacing.md),
                        child: Text('Нет подходящих слов'),
                      ),
                  ],
                ),
              ),
            ),
            SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (_, i) {
                final w = visible[i];
                return CheckboxListTile(
                  value: selected.contains(w.reference),
                  title: Text(w.en.first),
                  subtitle: Text(
                    '${w.ru.join(", ")} · ${w.personalId == null ? w.level : "Мои слова"}',
                  ),
                  onChanged: saving
                      ? null
                      : (checked) => setState(() {
                          if (checked == true) {
                            selected.add(w.reference);
                          } else {
                            selected.remove(w.reference);
                          }
                        }),
                );
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.md),
          child: ChunkyButton(onPressed: saving ? null : save, child: const Text('Сохранить тему')),
        ),
      ),
    );
  }
}

class WordCards extends StatefulWidget {
  const WordCards({
    super.key,
    required this.title,
    required this.personal,
    required this.deck,
    required this.count,
    required this.fromEnglish,
    this.translations,
  });
  final TranslationIndex? translations;
  final String title;
  final bool personal, fromEnglish;
  final List<Word> deck;
  final int count;
  @override
  State<WordCards> createState() => _WordCardsState();
}

class _WordCardsState extends State<WordCards> {
  final focus = FocusNode();
  int serial = 0;
  final input = AnswerController();
  final scroll = ScrollController();

  final learning = ProgressStore();
  List<DictionaryEntry> savedWords = [];
  bool adding = false;
  late final preferences = SharedPreferencesAsync();
  late TrainingRound round;
  StatsStatus status = StatsStatus.loading;
  bool get personal => widget.personal;
  List<Word> get deck => widget.deck;

  @override
  void initState() {
    super.initState();
    loadProgress();
  }

  Future<void> loadProgress() async {
    try {
      final stats = decodeStats(await preferences.getString(statsKey));
      if (!personal) {
        try {
          savedWords = await readDictionary(preferences);
        } catch (error) {
          // A dictionary error must not prevent ordinary practice.
          debugPrint('Dictionary read failed: ${error.runtimeType}');
        }
      }
      if (!mounted) return;
      setState(() {
        round = TrainingRound(
          deck,
          stats,
          count: widget.count,
          fromEnglish: widget.fromEnglish,
          translations: widget.translations ?? repository.translations,
        );
        status = StatsStatus.ready;
      });
      pronounceQuestion();
    } catch (error) {
      debugPrint('Progress read failed: ${error.runtimeType}');
      if (mounted) setState(() => status = StatsStatus.readError);
    }
  }

  Future<void> saveProgress() async {
    setState(() => status = StatsStatus.saving);
    try {
      // Capture historical dates before replacing a word’s last practice time.
      feedback ??= await WordStore.record(
        round.word,
        round.correct!,
        !round.reviewing && round.index == 0,
        !round.reviewing && round.index + 1 == round.total
            ? 100 * round.firstCorrect ~/ round.total
            : null,
      );
      await learning.recordPractice();
      await preferences.setString(statsKey, jsonEncode(round.stats));
      if (settings.reminders) reminders.sync(todayOnly: true);
      if (mounted) setState(() => status = StatsStatus.ready);
    } catch (error) {
      debugPrint('Progress write failed: ${error.runtimeType}');
      if (mounted) setState(() => status = StatsStatus.writeError);
    }
  }

  ProgressStatus? priorStatus;
  WordProgress? feedback;
  Future<ExtraAnswers>? pending;
  bool checking = false;
  VerbQuestion? question;
  void pronounceQuestion() {
    feedback = null;
    priorStatus = null;
    final card = serial;
    pending = null;
    question = !round.finished && round.word is PhrasalCard
        ? (round.word as PhrasalCard).question(round.currentStats.correct)
        : null;
    if (!round.finished && round.word.hasArticle) {
      pending = lookup
          .forCard((word: round.word, sense: round.target, fromEnglish: round.fromEnglish))
          .catchError((Object error) {
            debugPrint('Dictionary unavailable: ${error.runtimeType}');
            return const ExtraAnswers();
          });
    }
    if (!round.finished) {
      WordStore.record(round.word).then((p) {
        if (mounted && serial == card) priorStatus = p.status;
      });
      if (round.fromEnglish && question == null) tts.autoSpeak(round.word.en.first);
    }
  }

  void startRound() {
    round = TrainingRound(
      deck,
      round.stats,
      count: widget.count,
      fromEnglish: widget.fromEnglish,
      translations: widget.translations ?? repository.translations,
    );
    serial++;
    input.clear();
    pronounceQuestion();
  }

  Future<void> checkAnswer({bool dontKnow = false}) async {
    if (checking || status != StatsStatus.ready || round.state != CardState.question) return;
    final answer = input.text;
    if (!dontKnow && answer.trim().isEmpty) return;
    var extra = const ExtraAnswers();
    if (pending case final future?) {
      setState(() => checking = true);
      extra = await future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => const ExtraAnswers(),
      );
      if (!mounted) return;
      setState(() => checking = false);
    }
    if (!round.submit(answer, dontKnow: dontKnow, extra: extra, choiceSolution: question?.answer)) {
      if (round.state == CardState.question) {
        if (round.retryMessage != null) setState(input.clear);
        focus.requestFocus();
      }
      return;
    }
    if (!round.fromEnglish || question != null) tts.autoSpeak(round.word.en.first);
    effects.answer(round.correct == true);
    if (!dontKnow && settings.vibration) {
      if (round.correct == true) {
        HapticFeedback.lightImpact();
      } else {
        HapticFeedback.mediumImpact();
      }
    }
    FocusScope.of(context).unfocus();
    if (dontKnow) {
      input.clear();
    } else {
      input.text = input.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    }
    if (scroll.hasClients) scroll.jumpTo(0);
    saveProgress();
  }

  void nextCard() {
    if (status != StatsStatus.ready || adding) return;
    tts.stop();
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      round.advance();
      serial++;
      input.clear();
    });
    pronounceQuestion();
    if (!round.finished && question == null) {
      // On web the previous card's read-only input is still mounted until paint.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && round.state == CardState.question) focus.requestFocus();
      });
    }
  }

  Future<void> addToDictionary(Word word) async {
    if (adding || personal || round.state != CardState.revealed) return;
    setState(() => adding = true);
    try {
      // Read before writing so a stale list cannot overwrite a note or an edit.
      final entries = await readDictionary(preferences);
      if (!entries.any((entry) => entry.containsWord(word))) {
        final id = DateTime.now().microsecondsSinceEpoch.toString();
        entries.insert(
          0,
          DictionaryEntry(
            id,
            word.en.join('; '),
            distinctTranslations([...round.target.ru, ...repository.translations.russian(word)])
                .take(5)
                .join('; '),
            word.note ?? '',
            updatedAt: DateTime.now().toUtc().toIso8601String(),
          ),
        );
        await preferences.setString(dictionaryKey, jsonEncode(entries));
      }
      if (mounted) setState(() => savedWords = entries);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось добавить слово. Попробуй ещё раз.')),
        );
      }
    } finally {
      if (mounted) setState(() => adding = false);
    }
  }

  @override
  void dispose() {
    tts.stop();
    focus.dispose();
    scroll.dispose();
    input.dispose();
    super.dispose();
  }

  Widget buildResults(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasMistakes = round.mistakes.isNotEmpty;
    final size = round.words.length;
    final restartLabel = size == deck.length ? 'Пройти весь набор' : 'Новая тренировка ($size)';
    void restart() => setState(() => startRound());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Spacing.md),
        Text('Тренировка завершена', style: textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: Spacing.md),
        StatusIcon(
          round.firstErrors == 0 ? Icons.emoji_events_outlined : Icons.fact_check_outlined,
          color: round.firstErrors == 0 ? context.palette.accent : context.palette.primary,
        ),
        Text(
          '${round.firstCorrect} из $size',
          style: textTheme.displaySmall,
          textAlign: TextAlign.center,
        ),
        const Text('Верно с первого раза', textAlign: TextAlign.center),
        if (round.firstErrors > 0) ...[
          const SizedBox(height: Spacing.md),
          Text(
            'Исправлено при повторении — ${round.corrected} из ${round.firstErrors}',
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: Spacing.lg),
        if (hasMistakes) ...[
          ChunkyButton(
            onPressed: () {
              setState(() => round.repeatMistakes());
              pronounceQuestion();
            },
            child: Text('Повторить ошибки (${round.mistakes.length})'),
          ),
          Spacing.medium,
          OutlinedButton(onPressed: restart, child: Text(restartLabel)),
        ] else
          ChunkyButton(onPressed: restart, child: Text(restartLabel)),
      ],
    );
  }

  Widget buildCard(BuildContext context) {
    final word = round.word;
    final revealed = round.state == CardState.revealed;
    final compact =
        MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom < 540;
    final result = round.result;
    final theme = Theme.of(context);
    input.comparison = result != null && !result.dontKnow && result.match.kind != AnswerKind.exact
        ? result.match.solution
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (question case final task?)
          _VerbTask(
            key: ValueKey(serial),
            task: task,
            result: result,
            selected: input.text,
            onSelect: (value) => setState(() => input.text = value),
          )
        else ...[
          AnimatedSwitcher(
            duration: Motion.time(context),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: _slide,
            child: _WordFace(
              key: ValueKey(serial),
              word: word,
              fromEnglish: round.fromEnglish,
              result: result,
              target: round.target,
              compact: compact,
            ),
          ),
          if (!revealed && round.hintsUsed > 0) ...[
            const SizedBox(height: Spacing.md),
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: Spacing.corners,
              ),
              child: Padding(
                padding: const EdgeInsets.all(Spacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(letterHint(round.expected.first), style: theme.textTheme.titleMedium),
                    if (round.hintsUsed == 2) ...[
                      const SizedBox(height: Spacing.sm),
                      Text(round.contextHint!, style: theme.textTheme.bodyLarge),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: Spacing.md),
          TextField(
            key: ValueKey(serial),
            controller: input,
            focusNode: focus,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onEditingComplete: () {},
            scrollPadding: const EdgeInsets.only(bottom: 88),
            readOnly: revealed || checking,
            onChanged: (_) {
              if (round.retryMessage != null) {
                setState(() => round.needsRussian = round.retryMeaning = false);
              }
            },
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Твой перевод',
              helperText: round.retryMessage,
              helperMaxLines: 4,
              helperStyle: theme.textTheme.bodyMedium?.copyWith(color: context.palette.warning),
              hintText: result?.dontKnow == true ? 'Без ответа' : null,
              floatingLabelBehavior: revealed
                  ? FloatingLabelBehavior.always
                  : FloatingLabelBehavior.auto,
            ),
            onSubmitted: (_) => checkAnswer(),
          ),
          const SizedBox(height: Spacing.md),
        ],
        if (checking) const LinearProgressIndicator(),
        if (result != null)
          AnswerReview(
            task: question,
            result: result,
            stats: round.currentStats,
            progress: feedback,
            statusChanged:
                priorStatus != null && feedback != null && priorStatus != feedback?.status,
            onAdd:
                word.personalId != null ||
                    personal ||
                    savedWords.any((entry) => entry.containsWord(word))
                ? null
                : () => addToDictionary(word),
          )
        else
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => checkAnswer(dontKnow: true),
                  child: const Text('Не знаю'),
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: ChunkyButton(
                  onPressed: question != null && input.text.isEmpty ? null : () => checkAnswer(),
                  child: const Text('Проверить'),
                ),
              ),
            ],
          ),
        if (question == null && !revealed && round.canHint)
          Center(
            child: TextButton.icon(
              onPressed: () => setState(round.useHint),
              icon: const Icon(Icons.lightbulb_outline, size: 20),
              label: const Text('Подсказка'),
            ),
          ),
        if (question == null && !revealed && !round.reviewing && !compact)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.md),
            child: Text(
              'С подсказкой слово будет встречаться чаще.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget buildPractice(BuildContext context) {
    if (status == StatsStatus.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (status == StatsStatus.readError || status == StatsStatus.writeError) {
      final reading = status == StatsStatus.readError;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(reading ? 'Не удалось загрузить статистику.' : 'Не удалось сохранить ответ.'),
            TextButton(
              onPressed: () {
                if (reading) {
                  setState(() => status = StatsStatus.loading);
                  loadProgress();
                } else {
                  saveProgress();
                }
              },
              child: const Text('Попробовать снова'),
            ),
          ],
        ),
      );
    }
    return PageWidth(
      child: SingleChildScrollView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(Spacing.md, Spacing.md, Spacing.md, Spacing.lg),
        child: round.finished ? buildResults(context) : buildCard(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final saving = status == StatsStatus.saving || adding || checking;
    final revealed =
        (status == StatsStatus.ready || status == StatsStatus.saving) &&
        round.state == CardState.revealed;
    return PopScope(
      canPop: !saving,
      child: AbsorbPointer(
        absorbing: saving,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              (status == StatsStatus.ready || status == StatsStatus.saving) && round.reviewing
                  ? 'Повторение ошибок'
                  : widget.title,
              overflow: TextOverflow.ellipsis,
            ),
            bottom: (status == StatsStatus.ready || status == StatsStatus.saving)
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(6),
                    child: PageWidth(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
                        child: SmoothProgress(
                          semanticsLabel: 'Прогресс раунда',
                          value: round.finished
                              ? 1
                              : (round.index + (revealed ? 1 : 0)) / round.total,
                        ),
                      ),
                    ),
                  )
                : null,
          ),
          body: SafeArea(child: buildPractice(context)),
          bottomNavigationBar: revealed
              ? ColoredBox(
                  color: round.result!.accepted
                      ? context.palette.successSurface
                      : context.palette.errorSurface,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.md,
                        Spacing.sm,
                        Spacing.md,
                        Spacing.md,
                      ),
                      child: PageWidth(
                        child: SizedBox(
                          width: double.infinity,
                          child: ChunkyButton(
                            onPressed: nextCard,
                            error: !round.result!.accepted,
                            child: Text(
                              round.index + 1 < round.total
                                  ? 'Дальше'
                                  : !round.reviewing && round.mistakes.isNotEmpty
                                  ? 'К повторению'
                                  : 'Показать результат',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

class AnswerController extends TextEditingController {
  String? comparison;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final other = comparison;
    if (other == null) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final highlight = TextStyle(
      fontWeight: FontWeight.bold,
      color: Theme.of(context).colorScheme.error,
      decoration: TextDecoration.underline,
    );
    return TextSpan(style: style, children: styledParts(differenceParts(text, other), highlight));
  }
}

class AnswerReview extends StatelessWidget {
  final VerbQuestion? task;
  const AnswerReview({
    this.task,
    super.key,
    required this.result,
    required this.stats,
    this.progress,
    this.statusChanged = false,
    required this.onAdd,
  });

  final AnswerResult result;
  final WordStats stats;
  final WordProgress? progress;
  final bool statusChanged;

  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final word = result.prompt.word;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final colors = theme.colorScheme;
    final (label, icon, color) = switch (result.match.kind) {
      AnswerKind.exact => (
        result.alternative ? 'Верно! Основной вариант: ${result.mainAnswer}' : 'Верно!',
        Icons.check_circle_outline,
        context.palette.success,
      ),
      AnswerKind.almost => (
        'Почти! Правильно: ${result.match.solution}',
        Icons.spellcheck,
        context.palette.warning,
      ),
      AnswerKind.wrong => (
        result.dontKnow ? 'Без ответа' : 'Неверно',
        Icons.info_outline,
        colors.error,
      ),
    };

    final translations = repository.translations.russian(word);
    Widget meanings(List<String> terms, bool target) {
      final style = target ? text.titleLarge : text.bodyLarge;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final term in terms)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (terms.length > 1)
                  Text('•  ', style: style?.copyWith(color: colors.onSurfaceVariant)),
                Expanded(
                  child:
                      target &&
                          !result.dontKnow &&
                          result.match.kind != AnswerKind.exact &&
                          term == result.match.solution
                      ? Text.rich(
                          TextSpan(
                            children: styledParts(
                              differenceParts(term, result.input),
                              TextStyle(
                                fontWeight: FontWeight.bold,
                                color: context.palette.success,
                              ),
                            ),
                          ),
                          style: style,
                        )
                      : Text(term, style: style),
                ),
              ],
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(Spacing.md),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: Spacing.corners,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PopIn(Icon(icon, size: 22, color: color), play: result.accepted),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Text(label, style: text.titleMedium?.copyWith(color: color)),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              if (word is PhrasalCard) ...[
                if (task != null || !result.prompt.fromEnglish)
                  Row(
                    children: [
                      Expanded(child: Text(word.verb.en, style: text.titleLarge)),
                      if (task != null) SpeechButton(word.verb.en),
                    ],
                  ),
                for (final m in task == null ? word.verb.meanings : [task!.meaning]) ...[
                  Spacing.small,
                  Text(m.ru.join(', '), style: text.titleMedium),
                  ExampleBlock(word: word, example: m.example),
                ],
              ] else if (word.hasArticle) ...[
                if (!result.prompt.fromEnglish) meanings([word.en.first], true),
                _SenseReview(key: ObjectKey(result), result: result),
              ] else ...[
                if (result.prompt.fromEnglish) meanings([translations.first], true),
                if (!result.prompt.fromEnglish || word.en.length > 1)
                  meanings(word.en, !result.prompt.fromEnglish),
                if (translations.length > 1)
                  Text('Также: ${translations.skip(1).join(', ')}', style: text.bodyLarge),
              ],
              if (word.note case final note? when note.isNotEmpty) ...[
                Spacing.small,
                Text(note, style: text.bodySmall),
              ],
              Spacing.small,
              Wrap(
                spacing: Spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    label: FlashStatus(
                      (progress?.status ?? ProgressStatus.learning).label,
                      changed: statusChanged,
                    ),
                    labelStyle: text.labelMedium?.copyWith(color: colors.onSecondaryContainer),
                    backgroundColor: colors.secondaryContainer,
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  Text(
                    'Верно ${progress?.correct ?? stats.correct} из ${progress == null ? stats.attempts : progress!.correct + progress!.mistakes}',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onAdd,
            icon: Icon(onAdd == null ? Icons.bookmark_added_outlined : Icons.bookmark_add_outlined),
            label: Text(onAdd == null ? 'В словаре' : 'В мой словарь'),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: ReportButton(word.en.first, {
            'wordId': word.reference,
            if (task case final exercise?) ...{
              'mode': exercise.mode.name,
              'sentence': exercise.meaning.example.en,
              'solution': exercise.answer,
            },
            'en': word.en,
            'ru': word.ru,
            'fromEnglish': result.prompt.fromEnglish,
            if (word.hasArticle) ...{
              'pos': result.prompt.sense.pos,
              'targetRu': result.prompt.sense.ru,
            },
          }),
        ),
        if (word is! PhrasalCard && !word.hasArticle && word.examples.isNotEmpty) ...[
          const SizedBox(height: Spacing.sm),
          Text('Примеры', style: text.titleMedium),
          for (final example in word.examples.take(3)) ...[
            const SizedBox(height: Spacing.md),
            ExampleBlock(word: word, example: example),
          ],
        ],
      ],
    );
  }
}
