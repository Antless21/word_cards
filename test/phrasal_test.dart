import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/main.dart';
import 'package:word_cards/phrasal.dart';
import 'package:word_cards/practice_content.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/theme.dart';
import 'package:word_cards/training.dart';
import 'package:word_cards/word_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<PhrasalVerb> verbs;
  PhrasalVerb verb(String name) => verbs.singleWhere((v) => v.en == name);
  setUpAll(() async {
    await repository.load();
    verbs = await practiceContent.phrasalVerbs();
  });
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => [],
    );
  });

  test('500 уникальных выражений, уровни, примеры и варианты всех заданий', () {
    expect(verbs, hasLength(500));
    expect(verbs.map((v) => normalize(v.en)).toSet(), hasLength(500));
    expect(verbs.map((v) => v.id).toSet(), hasLength(500));
    expect(verbs.map((v) => v.level).toSet(), {'A1', 'A2', 'B1', 'B2'});
    final random = Random(22);
    for (final v in verbs) {
      expect(v.frequency, greaterThan(0));
      expect(v.meanings, isNotEmpty);
      if (!v.id.startsWith('pv:')) expect(repository.wordById(v.id)!.en.first, v.en);
      for (final (i, m) in v.meanings.indexed) {
        expect('___'.allMatches(m.gap), hasLength(1));
        expect(m.gap.toLowerCase(), contains('${v.base} '));
        expect(m.example.ru.trim(), isNotEmpty);
        expect(m.ru, isNotEmpty);
        expect(m.ru.map(normalize).toSet(), hasLength(m.ru.length));
        expect(m.ru.toSet().intersection(m.distractors.toSet()), isEmpty, reason: v.en);
        for (final mode in [VerbMode.particle, VerbMode.context]) {
          final task = PhrasalCard(v, mode).question(i, random: random)!;
          expect(task.options.toSet(), hasLength(mode == VerbMode.particle ? 4 : 3));
          expect(task.options.where((a) => a == task.answer), hasLength(1));
          if (mode == VerbMode.particle) {
            expect(m.gap.replaceFirst('___', task.answer), m.example.en);
          }
        }
      }
    }
  });

  test('Перевод допускает оба значения и синонимы, но не подмену частицы', () {
    final cards = verbs.map((v) => PhrasalCard(v, VerbMode.translate)).toList();
    final index = TranslationIndex(cards);
    final take = PhrasalCard(verb('take off'), VerbMode.translate);
    for (final value in ['ВЗЛЕТЕТЬ', 'снимать']) {
      expect(index.compare(take, true, value).kind, AnswerKind.exact);
    }
    expect(
      index.compare(PhrasalCard(verb('give up'), VerbMode.translate), false, 'give in').kind,
      AnswerKind.wrong,
    );
    expect(
      index.compare(PhrasalCard(verb('come back'), VerbMode.translate), false, '  GO   back ').kind,
      AnswerKind.exact,
    );
  });

  test('Разные значения по очереди, ошибка повторяется с прежним контекстом', () {
    final word = PhrasalCard(verb('take off'), VerbMode.context);
    final round = TrainingRound([word], {}, count: 1);
    expect(word.question(0)!.meaning.example.en, contains('shoes'));
    expect(word.question(1)!.meaning.example.en, contains('Planes'));
    round.submit('взлетать', choiceSolution: word.question(0)!.answer);
    expect(round.correct, false);
    round.advance();
    expect(round.reviewing, true);
    final again = word.question(round.currentStats.correct)!;
    expect(again.answer, 'снимать');
    round.submit(again.answer, choiceSolution: again.answer);
    expect(round.correct, true);
    expect(round.firstErrors, 1);
    expect(round.currentStats.correct, 1);
  });

  Future<void> tap(WidgetTester t, String label) async {
    final found = find.text(label).last;
    if (found.hitTestable().evaluate().isEmpty) await t.ensureVisible(found);
    await t.tap(found);
    await t.pumpAndSettle();
  }

  Future<void> showTask(WidgetTester t, VerbMode mode) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: WordCards(
          title: 'Тест',
          personal: false,
          fromEnglish: true,
          deck: [PhrasalCard(verb('take off'), mode)],
          count: 1,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Из Практики можно отобрать get и запустить раунд по уровню', (t) async {
    t.view.physicalSize = const Size(320, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(theme: AppTheme.light, home: const PracticeScreen()));
    await t.pumpAndSettle();
    await tap(t, 'Фразовые глаголы');
    expect(find.textContaining('из 500'), findsOneWidget);
    await tap(t, 'B2');
    expect(find.textContaining('из 140'), findsOneWidget);
    await tap(t, 'По глаголу');
    await t.enterText(find.byType(TextField), 'get');
    await t.pumpAndSettle();
    await tap(t, 'get');
    await tap(t, 'A1');
    await tap(t, 'Вставь частицу');
    final n = verbs.where((v) => v.base == 'get' && v.level == 'A1').length;
    await tap(t, 'Начать · $n');
    final page = t.widget<WordCards>(find.byType(WordCards));
    expect(page.deck, hasLength(n));
    expect(page.deck.every((w) => w.en.first.startsWith('get ') && w.level == 'A1'), true);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    expect(t.takeException(), isNull);
  });

  testWidgets('Частица, проверка, результат и общий прогресс', (t) async {
    await showTask(t, VerbMode.particle);
    expect(find.text('take off'), findsNothing);
    expect(find.text('Сними обувь.'), findsOneWidget);
    await tap(t, 'off');
    expect(find.text('Take off your shoes.', findRichText: true), findsOneWidget);
    await tap(t, 'Проверить');
    expect(find.text('Верно!'), findsOneWidget);
    expect((await WordStore.load())[verb('take off').id]!.correct, 1);
    await tap(t, 'Показать результат');
    expect(find.text('1 из 1'), findsOneWidget);
  });

  testWidgets('Контекст скрывает перевод до ответа и возвращает ошибку', (t) async {
    await showTask(t, VerbMode.context);
    expect(find.text('Сними обувь.'), findsNothing);
    await tap(t, 'взлетать');
    await tap(t, 'Проверить');
    expect(find.text('Неверно'), findsOneWidget);
    expect(find.text('Сними обувь.'), findsOneWidget);
    await tap(t, 'К повторению');
    await tap(t, 'снимать');
    await tap(t, 'Проверить');
    expect(find.text('Верно!'), findsOneWidget);
    final progress = (await WordStore.load())[verb('take off').id]!;
    expect(progress.correct, 1);
    expect(progress.mistakes, 1);
    expect((await WordStore.weak()).any((w) => w.$1.id == verb('take off').id), true);
  });

  testWidgets('Перевод на карточке принимает второе значение', (t) async {
    await showTask(t, VerbMode.translate);
    await t.enterText(find.byType(TextField), 'взлететь');
    await tap(t, 'Проверить');
    expect(find.text('Верно! Основной вариант: снимать'), findsOneWidget);
    expect(find.text('Самолёты взлетают с этой полосы.'), findsOneWidget);
  });

  testWidgets('Другое значение при повторном входе и прежний прогресс', (t) async {
    final take = PhrasalCard(verb('take off'), VerbMode.translate);
    await WordStore.record(take, true);
    final prefs = await readStats();
    prefs[take.statsKey(true)] = const WordStats(correct: 1);
    await SharedPreferencesAsync().setString(statsKey, jsonEncode(prefs));
    await showTask(t, VerbMode.context);
    expect(find.text('Planes take off from this runway.'), findsOneWidget);
    await tap(t, 'взлетать');
    await tap(t, 'Проверить');
    expect(find.text('Верно!'), findsOneWidget);
    expect((await WordStore.load())[take.id]!.correct, 2);
  });

  testWidgets('Перевод с русского на английский и повторение после «Не знаю»', (t) async {
    final deck = [PhrasalCard(verb('give up'), VerbMode.translate)];
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: WordCards(title: 'Тест', personal: false, fromEnglish: false, deck: deck, count: 1),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('сдаваться'), findsOneWidget);
    expect(find.text('give up'), findsNothing);
    await tap(t, 'Не знаю');
    expect(find.text('give up'), findsOneWidget);
    await tap(t, 'К повторению');
    final retry = t.widget<TextField>(find.byType(TextField));
    expect(retry.readOnly, isFalse);
    expect(retry.focusNode!.hasFocus, isTrue);
    expect(retry.controller!.text, isEmpty);
    t.testTextInput.enterText(' GIVE   UP ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(find.text('Верно!'), findsOneWidget);
  });
}
