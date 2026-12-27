import 'package:word_cards/repository.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:word_cards/main.dart';
import 'package:word_cards/theme.dart';
import 'package:word_cards/training.dart';

const word = Word(
  en: ['bread'],
  ru: ['хлеб', 'хлебушек'],
  ipa: '/bred/',
  examples: [
    Example(en: 'Fresh bread.', ru: 'Свежий хлеб.'),
    Example(en: 'Bread is good.', ru: 'Хлеб вкусный.'),
    Example(en: 'Try the bread.', ru: 'Попробуй хлеб.'),
    Example(en: 'More bread.', ru: 'Ещё хлеб.'),
  ],
);

Future<void> showCards(
  WidgetTester tester, {
  Word? card = word,
  bool reverse = false,
  bool setup = false,
}) async {
  tester.view.physicalSize = const Size(360, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: card == null
          ? const RoundSetup(mode: PracticeMode.levels)
          : RoundSetup(mode: PracticeMode.dictionary, personalWords: [card]),
    ),
  );
  await tester.pumpAndSettle();
  if (reverse) {
    await tester.tap(find.byTooltip('Сменить направление'));
    await tester.pumpAndSettle();
  }
  if (!setup) await tapText(tester, 'Начать');
}

Future<void> tapText(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void expectSizes(WidgetTester tester, List<String> sizes, String selected) {
  final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
  expect(chips.map((chip) => (chip.label as Text).data), sizes);
  expect(chips.where((chip) => chip.selected).map((chip) => (chip.label as Text).data), [selected]);
}

Future<void> showTopic(WidgetTester tester, Topic topic, List<Word> words) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: RoundSetup(mode: PracticeMode.topics, topic: topic, personalWords: words),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repository.load);
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => [],
    );
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  test('для всех встроенных слов есть транскрипция, пропуск и выделения', () {
    expect(repository.words(), hasLength(2102));
    for (final item in repository.words()) {
      expect(item.ipa, isNotEmpty);
      expect(item.ipaUS, isNotEmpty, reason: item.id);
      expect(sentenceHint(item, fromEnglish: true), contains('____'), reason: item.id);
      expect(sentenceHint(item), isNotNull, reason: item.en.first);
      for (final example in item.examples) {
        expect(
          exampleParts(example.en, item.en).any((part) => part.highlight),
          isTrue,
          reason: example.en,
        );
      }
    }
  });

  for (final (id, reverse, input, primary, also) in [
    ('plane_n_aircraft', false, 'плоскость', 'самолёт', 'плоскость'),
    ('shop_n', true, 'store', 'shop', null),
  ]) {
    testWidgets('Показываем основной вариант после ответа «$input»', (t) async {
      await showCards(t, card: repository.wordById(id)!, reverse: reverse);
      expect(find.text(primary), findsNothing);
      expect(find.textContaining('Также:'), findsNothing);
      await t.enterText(find.byType(TextField), input);
      await tapText(t, 'Проверить');
      expect(find.text('Верно! Основной вариант: $primary'), findsOneWidget);
      if (also != null) {
        expect(find.byWidgetPredicate((w) => w is Text && w.data == also), findsOneWidget);
      }
    });
  }

  testWidgets('До ответа есть только часть речи, раскрытие и повтор работают', (t) async {
    await showCards(t, card: repository.wordById('home_n')!);
    expect(find.text('сущ.'), findsOneWidget);
    expect(find.textContaining('Место, где'), findsNothing);
    expect(find.textContaining('dwelling'), findsNothing);
    await t.enterText(find.byType(TextField), 'домой');
    await tapText(t, 'Проверить');
    expect(find.textContaining('Другая часть речи'), findsOneWidget);
    expect(find.text('Ещё значения'), findsNothing);
    await t.enterText(find.byType(TextField), 'дом');
    await tapText(t, 'Проверить');
    expect(find.text('Верно!'), findsOneWidget);
    expect(find.textContaining('dwelling'), findsOneWidget);
    expect(find.text('домашний'), findsNothing);
    await tapText(t, 'Ещё значения');
    expect(find.text('домашний'), findsOneWidget);
    await tapText(t, 'Свернуть');
    expect(find.text('домашний'), findsNothing);
  });

  testWidgets('Русский вопрос показывает только переводы одного значения', (t) async {
    await showCards(t, card: repository.wordById('help_v')!, reverse: true);
    expect(find.text('помочь, помогать'), findsOneWidget);
    expect(find.textContaining('помощь'), findsNothing);
    expect(find.textContaining('assist'), findsNothing);
    await t.enterText(find.byType(TextField), 'assist');
    await tapText(t, 'Проверить');
    expect(find.text('Верно! Основной вариант: help'), findsOneWidget);
    expect(find.text('помощь'), findsOneWidget);
  });

  testWidgets('Пояснение значения доступно только в разборе', (t) async {
    final water = repository.wordById('water_n')!;
    await showCards(t, card: water);
    final hint = water.senses.first.hint;
    expect(hint, isNotEmpty);
    expect(find.text(hint), findsNothing);
    expect(find.text('сущ.'), findsOneWidget);
    await tapText(t, 'Не знаю');
    expect(find.text(hint), findsOneWidget);
    expect(find.text('поливать, полить'), findsOneWidget);
  });

  testWidgets('Длинный русский вопрос ограничен тремя переводами одного значения', (t) async {
    final card = repository.words().firstWhere((w) => w.en.first == 'think');
    await showCards(t, card: card, reverse: true);
    expect(find.text('думать, считать, подумать'), findsOneWidget);
    expect(find.textContaining('полагать'), findsNothing);
    expect(find.textContaining('think'), findsNothing);
    await tapText(t, 'Не знаю');
    expect(find.text('think'), findsOneWidget);
    expect(find.textContaining('полагать'), findsOneWidget);
  });

  testWidgets('до ответа нет разбора, после двух подсказок виден разбор опечатки', (tester) async {
    await showCards(tester, reverse: true);
    expect(find.text('Примеры'), findsNothing);
    expect(find.text('/bred/'), findsNothing);
    expect(find.byTooltip('Озвучить слово'), findsNothing);
    expect(find.text('bread'), findsNothing);
    await tapText(tester, 'Подсказка');
    expect(find.text('b _ _ _ _  ·  5 букв'), findsOneWidget);
    expect(find.text('Fresh ____.'), findsNothing);
    await tapText(tester, 'Подсказка');
    expect(find.text('Fresh ____.'), findsOneWidget);
    expect(find.text('Свежий хлеб.'), findsNothing);
    expect(find.text('Подсказка'), findsNothing);
    await tester.enterText(find.byType(TextField), 'brad');
    await tapText(tester, 'Проверить');
    expect(find.text('Почти! Правильно: bread'), findsOneWidget);
    expect(find.text('/bred/'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(find.text('/bred/'), findsOneWidget);
    expect(find.text('Также: хлебушек'), findsOneWidget);
    expect(find.text('Верно 1 из 1'), findsOneWidget);
    expect(find.textContaining('Приоритет'), findsNothing);
    expect(find.text('Примеры'), findsOneWidget);
    final example = tester.widget<Text>(find.text('Fresh bread.'));
    final spans = (example.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.singleWhere((s) => s.text == 'bread').style!.fontWeight, FontWeight.bold);
    expect(find.text('Свежий хлеб.'), findsOneWidget);
    expect(find.text('Попробуй хлеб.'), findsOneWidget);
    expect(find.text('Ещё хлеб.'), findsNothing);
    expect(find.byTooltip('Озвучить слово'), findsNothing);
    final stored = await SharedPreferencesAsync().getString('word_cards.stats.v1');
    expect(decodeStats(stored).values.single.lastHints, 2);
    await tapText(tester, 'Показать результат');
    expect(find.text('1 из 1'), findsOneWidget);
  });

  testWidgets('Английское слово вместо перевода можно исправить без записи попытки', (t) async {
    await showCards(t);
    final field = find.byType(TextField);
    await t.enterText(field, '  BREAD  ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(find.text('Нужен русский перевод'), findsOneWidget);
    expect(find.text('Примеры'), findsNothing);
    expect(find.text('хлеб'), findsNothing);
    expect(t.widget<TextField>(field).controller!.text, isEmpty);
    expect(t.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    expect(await SharedPreferencesAsync().getString(statsKey), isNull);
    expect(t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0);
    await t.enterText(field, 'хлебушек');
    await t.pumpAndSettle();
    expect(find.text('Нужен русский перевод'), findsNothing);
    await tapText(t, 'Проверить');
    expect(find.text('Верно 1 из 1'), findsOneWidget);
    expect(find.text('Учу'), findsOneWidget);
    final saved = (await readStats()).values.single;
    expect(saved.errors, 0);
    expect(saved.priority, 1);
    expect(saved.correct, 1);
    await tapText(t, 'Показать результат');
    expect(find.text('1 из 1'), findsOneWidget);
  });

  testWidgets('Пояснение доступно только после ответа, своя заметка заменяет встроенную', (
    t,
  ) async {
    final action = repository.wordById('do_verb')!;
    expect(action.note, contains('вспомогательным глаголом'));
    expect(const DictionaryEntry('1', 'do', 'делать', '').toCard().note, action.note);
    expect(const DictionaryEntry('1', 'do', 'делать', 'Моя заметка').toCard().note, 'Моя заметка');
    await showCards(t, card: action);
    expect(find.text(action.ipa!), findsNothing);
    expect(find.text(action.note!), findsNothing);
    await tapText(t, 'Не знаю');
    expect(find.text(action.ipa!), findsOneWidget);
    expect(find.text(action.note!), findsOneWidget);
  });

  testWidgets('Панель остаётся над безопасным краем при прокрутке и меняет цвет', (t) async {
    t.view.physicalSize = const Size(360, 540);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(t.view.resetPadding);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final second = Word(en: ['loaf'], ru: ['хлеб'], examples: word.examples);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: WordCards(
          title: 'Раунд',
          personal: true,
          deck: [word, second],
          count: 2,
          fromEnglish: true,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'хлеб');
    await tapText(t, 'Проверить');
    final scaffold = find.byType(Scaffold);
    Color color() => (t.widget<Scaffold>(scaffold).bottomNavigationBar! as ColoredBox).color;
    expect(color().g, greaterThan(color().r));
    final next = find.text('Дальше');
    final pos = t.getCenter(next);
    expect(pos.dy, lessThan(540 - 24));
    expect(next.hitTestable(), findsOneWidget);
    final example = find.text('Попробуй хлеб.');
    expect(t.getCenter(example).dy, greaterThan(pos.dy));
    await t.ensureVisible(example);
    await t.pumpAndSettle();
    expect(t.getCenter(example).dy, lessThan(pos.dy));
    expect(t.getCenter(next), pos);
    await t.tap(next);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'сок');
    await tapText(t, 'Проверить');
    expect(color().r, greaterThan(color().g));
    expect(find.text('К повторению').hitTestable(), findsOneWidget);
  });

  testWidgets('ошибка, повтор и правильный ответ без примеров', (tester) async {
    await showCards(
      tester,
      card: const Word(en: ['shore'], ru: ['берег']),
    );
    await tapText(tester, 'Подсказка');
    expect(find.text('Подсказка'), findsNothing);
    await tester.enterText(find.byType(TextField), 'пляж');
    await tapText(tester, 'Проверить');
    expect(find.text('Неверно'), findsOneWidget);
    expect(find.text('берег'), findsOneWidget);
    expect(find.text('Примеры'), findsNothing);
    await tapText(tester, 'К повторению');
    expect(find.text('Повторение ошибок'), findsOneWidget);
    expect(find.text('берег'), findsNothing);
    expect(find.text('пляж'), findsNothing);
    expect(find.text('Подсказка'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    await tester.enterText(find.byType(TextField), 'БЕРЕГ');
    await tapText(tester, 'Проверить');
    expect(find.text('Верно!'), findsOneWidget);
    expect(find.text('берег'), findsOneWidget);
    await tapText(tester, 'Показать результат');
    expect(find.text('Исправлено при повторении — 1 из 1'), findsOneWidget);
  });

  testWidgets('«Не знаю» раскрывает все значения, кнопка передаёт английское слово для озвучки', (
    tester,
  ) async {
    final log = <MethodCall>[];
    const channel = MethodChannel('flutter_tts');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      log.add(call);
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await showCards(tester);
    expect(find.byTooltip('Озвучить слово'), findsNothing);
    await tapText(tester, 'Не знаю');
    await tester.tap(find.byTooltip('Озвучить слово'));
    await tester.pumpAndSettle();
    expect(find.text('Без ответа'), findsWidgets);
    expect(
      tester.getTopLeft(find.text('хлеб')).dy,
      lessThan(tester.getTopLeft(find.text('Также: хлебушек')).dy),
    );
    expect(find.text('Учу'), findsOneWidget);
    expect(find.text('Верно 0 из 1'), findsOneWidget);
    expect(find.text('Примеры'), findsOneWidget);
    expect(log.singleWhere((c) => c.method == 'setLanguage').arguments, 'en-GB');
    expect(log.singleWhere((c) => c.method == 'speak').arguments.toString(), contains('bread'));
    expect(find.text('К повторению'), findsOneWidget);
  });

  testWidgets('добавление из разбора сохраняет старые заметки и не создаёт дубликатов', (
    tester,
  ) async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString(
      dictionaryKey,
      jsonEncode([
        {'word': 'custom', 'translation': 'особый', 'note': 'моя заметка'},
      ]),
    );
    await showCards(tester, card: null);
    expect(find.text('В мой словарь'), findsNothing);
    await tapText(tester, 'Не знаю');
    await tapText(tester, 'В мой словарь');
    expect(find.text('В словаре'), findsOneWidget);
    final saved = await readDictionary(prefs);
    expect(saved, hasLength(2));
    expect(saved.last.note, 'моя заметка');
    expect(saved.first.toCard().examples, isNotEmpty);
    expect(saved.first.toCard().ipa, isNotNull);
    await tapText(tester, 'Дальше');
    expect(find.text('Примеры'), findsNothing);
    expect(
      tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value,
      1 / 30,
    );
    expect(saved.first.containsWord(saved.first.toCard()), isTrue);
    expect((await readDictionary(prefs)), hasLength(2));
  });
  test('Загрузка один раз, пересечение тем и разные значения', () async {
    final calls = <String>[];
    final repo = WordRepository(
      reader: (path) {
        calls.add(path);
        return rootBundle.loadString(path);
      },
    );
    await Future.wait([repo.load(), repo.load()]);
    await repo.load();
    expect(calls, hasLength(4));
    expect(calls.toSet(), hasLength(4));
    expect(repo.topics(), hasLength(30));
    expect(levels.map((l) => repo.words(level: l).length), [800, 1002, 300]);
    final water = repo.wordById('water_n')!;
    for (final t in ['food_drinks', 'nature']) {
      expect(repo.words(level: 'A1', topic: t), contains(water));
      expect(repo.words(level: 'A2', topic: t), isNot(contains(water)));
    }
    expect(water.statsKey(true), 'en-ru:base:water');
    expect(repo.words().where((w) => w.legacyKey != null), hasLength(60));
    final a = repo.wordById('plane_n_aircraft')!;
    final b = repo.wordById('plane_n_surface')!;
    expect(a.statsKey(false), isNot(b.statsKey(false)));
    expect(repo.matching('plane', ['самолет']), a);
    expect(repo.matching('plane', ['плоскость']), b);
  });
  testWidgets('Можно выбрать два уровня, все и один', (tester) async {
    await showCards(tester, card: null, setup: true);
    Set<String> selected() =>
        tester.widget<SegmentedButton<String>>(find.byType(SegmentedButton<String>)).selected;
    expect(selected(), {'A1'});
    for (final pair in [
      ('A2', {'A1', 'A2'}),
      ('Все', {'Все'}),
      ('B1', {'B1'}),
    ]) {
      await tapText(tester, pair.$1);
      expect(selected(), pair.$2);
    }
  });
  testWidgets('Тема из 10 слов показывает только 10 без дублирующего чипа «Все»', (tester) async {
    final food = repository.topics().firstWhere((topic) => topic.id == 'food_drinks');
    final fruit = food.subtopics.firstWhere((topic) => topic.id == 'fruit');
    final words = repository.words(topic: food.id).where((w) => w.subtopics.contains(fruit.id));
    await showTopic(tester, fruit, words.toList());
    expectSizes(tester, ['10'], '10');
    expect(find.text('В раунде 10 слов'), findsOneWidget);
    await tapText(tester, 'A1');
    expectSizes(tester, ['Все (8)'], 'Все (8)');
    await tapText(tester, 'Начать');
    final round = tester.widget<WordCards>(find.byType(WordCards));
    expect(round.count, 8);
    expect(round.deck, words.where((w) => w.level == 'A1'));
  });

  testWidgets('В теме из 24 слов доступны 10, 15 и все 24', (tester) async {
    final nature = repository.topics().firstWhere((topic) => topic.id == 'nature');
    await showTopic(tester, nature, repository.words(topic: nature.id, level: 'A1'));
    const sizes = ['10', '15', 'Все (24)'];
    expectSizes(tester, sizes, 'Все (24)');
    expect(find.text('В раунде 24 слова'), findsOneWidget);
    await tapText(tester, '15');
    expectSizes(tester, sizes, '15');
    expect(find.text('В раунде 15 слов'), findsOneWidget);
    await tapText(tester, 'Начать');
    expect(tester.widget<WordCards>(find.byType(WordCards)).count, 15);
  });

  testWidgets('Тема из 124 слов пересчитывает размеры и сохраняет допустимый выбор', (
    tester,
  ) async {
    final food = repository.topics().firstWhere((topic) => topic.id == 'food_drinks');
    await showTopic(tester, food, repository.words(topic: food.id));
    const fixed = ['10', '15', '30', '50'];
    expectSizes(tester, [...fixed, 'Все (124)'], '30');
    await tapText(tester, 'Все (124)');
    expect(find.text('В раунде 124 слова'), findsOneWidget);
    await tapText(tester, 'A1');
    expectSizes(tester, [...fixed, 'Все (62)'], 'Все (62)');
    await tapText(tester, '50');
    await tapText(tester, 'B1');
    expectSizes(tester, [...fixed, 'Все (66)'], '50');
    await tapText(tester, 'A1');
    expectSizes(tester, ['Все (4)'], 'Все (4)');
    expect(find.text('В раунде 4 слова'), findsOneWidget);
    await tapText(tester, 'Все');
    expectSizes(tester, [...fixed, 'Все (124)'], 'Все (124)');
    await tapText(tester, 'Начать');
    expect(tester.widget<WordCards>(find.byType(WordCards)).count, 124);
  });

  testWidgets('В «Моих словах» можно запустить раунд даже с одним словом', (tester) async {
    await showCards(tester, setup: true);
    expectSizes(tester, ['Все (1)'], 'Все (1)');
    expect(find.text('В раунде 1 слово'), findsOneWidget);
    expect(find.textContaining('До цели осталось'), findsNothing);
    await tapText(tester, 'Начать');
    expect(tester.widget<WordCards>(find.byType(WordCards)).count, 1);
  });

  testWidgets('Своя тема с личным и встроенным словом, ограничение количества', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await SharedPreferencesAsync().setString(
      dictionaryKey,
      jsonEncode([const DictionaryEntry('mine', 'testword', 'пример', '')]),
    );
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const TopicGrid()));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Новая тема');
    await tester.enterText(find.byType(TextField).first, 'В поездку');
    await tap('❤️');
    await tap('testword');
    await tester.enterText(find.byType(TextField).last, 'вода');
    await tester.pumpAndSettle();
    await tap('water');
    await tap('Сохранить тему');
    final saved = (await readCustomTopics()).single;
    expect(saved.icon, '❤️');
    expect(saved.members, {'personal:mine', 'water_n'});
    expect(find.text('Еда и напитки'), findsOneWidget);
    await tap('В поездку');
    expectSizes(tester, ['Все (2)'], 'Все (2)');
    expect(find.text('В раунде 2 слова'), findsOneWidget);
    await tap('A1');
    expectSizes(tester, ['Все (1)'], 'Все (1)');
    await tap('A2');
    await tap('A1');
    expect(find.textContaining('На выбранных уровнях нет слов'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(
      tester.widget<ChunkyButton>(find.widgetWithText(ChunkyButton, 'Начать')).onPressed,
      isNull,
    );
    await tap('Все');
    expectSizes(tester, ['Все (2)'], 'Все (2)');
  });
  testWidgets('Тёмная тема, дневная цель, выбор количества и переход из меню', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final recent = WordStats(correct: 1, lastPracticed: DateTime.now().toUtc());
    await SharedPreferencesAsync().setString(
      statsKey,
      jsonEncode({
        'en-ru:base:water': recent,
        'ru-en:base:water': recent,
        'ru-en:base:bread': const WordStats(correct: 2),
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.dark,
        home: const MainMenu(),
      ),
    );
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.text('Учить'))).brightness, Brightness.dark);
    expect(find.text('29 слов на сегодня'), findsOneWidget);
    await tapText(tester, 'Учить');
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('До цели осталось 29 слов'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(5));
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '29')).selected, isTrue);
    for (final n in ['10', '30', '50', '15']) {
      await tapText(tester, n);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, n)).selected, isTrue);
    }
    await tapText(tester, 'Начать');
    expect(find.byType(SegmentedButton<String>), findsNothing);
    expect(find.byTooltip('Сменить направление'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('water'), findsNothing);
    expect(tester.widget<WordCards>(find.byType(WordCards)).count, 15);
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
  });

  testWidgets('При открытой клавиатуре видны карточка, ввод и проверка, Enter отправляет ответ', (
    tester,
  ) async {
    await showCards(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('bread')).dy, greaterThan(0));
    expect(tester.getBottomLeft(find.text('Проверить')).dy, lessThan(400));
    await tester.enterText(find.byType(TextField), 'хлеб');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Верно!'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 1);
  });

  testWidgets('Две колонки и выученное слово в обеих темах без двойного подсчёта', (tester) async {
    const learned = WordStats(correct: 1);
    await SharedPreferencesAsync().setString(
      statsKey,
      jsonEncode({
        'en-ru:base:water': learned,
        'ru-en:base:water': learned,
        'en-ru:base:bread': const WordStats(errors: 1),
      }),
    );
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const TopicGrid()));
    await tester.pumpAndSettle();
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect((grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount).crossAxisCount, 2);
    expect(find.text('0/124'), findsOneWidget);
    expect(find.text('👫'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Природа'), 300);
    expect(find.text('0/60'), findsOneWidget);
    await tapText(tester, 'Природа');
    expect(find.text('Начать'), findsOneWidget);
  });
}
