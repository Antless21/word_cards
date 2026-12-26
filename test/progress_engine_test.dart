import 'package:flutter/services.dart';

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/main.dart' show MainMenu, PracticeScreen, TopicGrid, WordCards;
import 'package:word_cards/course.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/lesson_controller.dart';
import 'package:word_cards/lesson_screen.dart';
import 'package:word_cards/lesson_plan.dart';
import 'package:word_cards/progress_engine.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/word_store.dart';
import 'package:word_cards/learning_progress.dart';
import 'package:word_cards/training.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Course course;
  setUpAll(() async {
    await repository.load();
    course = await CourseRepository().load();
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => [],
    );
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });
  const start = WordProgress('a');
  final now = DateTime.utc(2027);
  final shown = ProgressEngine.show(start, now);
  WordProgress answer(WordProgress p, int days, [bool right = true]) =>
      ProgressEngine.answer(p, right, now.add(Duration(days: days)));
  final first = answer(shown, 0);
  final second = answer(first, 1);
  final mastered = answer(second, 22);
  test('Вес каждого статуса в теме и возврат в изучение после ошибки', () {
    for (final (word, label) in [
      (start, '0%'),
      (shown, '25%'),
      (first, '25%'),
      (second, '60%'),
      (mastered, '100%'),
      (answer(mastered, 25, false), '25%'),
    ]) {
      expect(TopicProgress([word.status]).label, label);
    }
    final mixed = TopicProgress(ProgressStatus.values);
    expect(mixed.fraction, closeTo(0.4625, 0.00001));
    expect(mixed.learned, 1);
    expect(mixed.total, 4);
  });
  test('Пустая тема и округление на границах прогресса', () {
    expect(TopicProgress([]).fraction, 0);
    expect(TopicProgress([shown.status, ...List.filled(123, start.status)]).label, '<1%');
    expect(TopicProgress([second.status, ...List.filled(123, mastered.status)]).label, '>99%');
  });
  test('initial', () => expect(start.status, ProgressStatus.fresh));
  test('shown', () => expect(shown.status, ProgressStatus.learning));
  test('first', () => expect(first.correctStreak, 1));
  test('two', () => expect(second.status, ProgressStatus.review));
  test('early', () => expect(answer(second, 21).status, ProgressStatus.review));
  test('21 days', () => expect(mastered.status, ProgressStatus.learned));
  test('late', () => expect(answer(second, 50).status, ProgressStatus.learned));
  test(
    'show does not reset interval',
    () => expect(ProgressEngine.show(second, now), same(second)),
  );
  test('error resets streak', () => expect(answer(second, 2, false).correctStreak, 0));
  test(
    'learned can lapse',
    () => expect(answer(mastered, 25, false).status, ProgressStatus.learning),
  );
  test(
    'recent window',
    () => expect(answer(first, 0, false).recent(now.add(const Duration(days: 30))), 0),
  );
  test('next due', () => expect(second.nextReviewAt, now.add(const Duration(days: 22))));
  test(
    'history round trip',
    () =>
        expect(WordProgress.fromJson(jsonDecode(jsonEncode(mastered))).toJson(), mastered.toJson()),
  );
  test('migration preserves both directions once', () async {
    final prefs = SharedPreferencesAsync();
    final raw = jsonEncode({
      'en-ru:base:water': const WordStats(correct: 4, errors: 2),
      'ru-en:base:water': const WordStats(correct: 2),
    });
    await prefs.setString(statsKey, raw);
    await WordStore.load();
    final w = (await WordStore.load())['water_n']!;
    expect((w.correct, w.mistakes, w.correctStreak), (6, 2, 0));
    expect(await prefs.getString(statsKey), raw);
  });
  test('due only, no effect on stars', () {
    final l = course.units.first.lessons;
    expect(mixReviews(l[1], [l.first], {}, now), same(l[1]));
    final plan = mixReviews(
      l[1],
      [l.first],
      {for (final id in l.first.introWords) id: WordProgress(id, nextReviewAt: now)},
      now,
      random: Random(1),
    );
    expect(plan.reviews.length, 4);
    final c = LessonController(plan);
    while (!c.finished) {
      final e = c.current!;
      c.submit(e == plan.reviews.first ? '' : e.answer);
      c.next();
    }
    expect(c.stars(), 3);
    expect(c.reviewXp, 3);
  });
  test('tests are unique and never repeat errors', () {
    for (final unit in course.units) {
      final plan = buildExam(unit.lessons.last, unit.lessons);
      expect(plan.exercises.map(prompt).toSet().length, 12);
      final c = LessonController(plan);
      for (int i = 0; i < 12; i++) {
        c.submit(i < 2 ? '' : c.current!.answer);
        c.next();
      }
      expect(c.finished, isTrue);
      expect(c.percent, 83);
    }
  });
  testWidgets('No solutions during exam, failure never unlocks the next unit', (t) async {
    final unit = course.units.first;
    final exam = buildExam(unit.lessons.last, unit.lessons);
    await t.pumpWidget(MaterialApp(home: LessonScreen(lesson: exam)));
    for (int i = 0; i < 12; i++) {
      expect(find.textContaining('Правильный ответ'), findsNothing);
      await t.tap(find.text('Не знаю'));
      await t.pumpAndSettle();
    }
    expect(find.text('0%'), findsOneWidget);
    expect(find.textContaining('Стоит повторить'), findsOneWidget);
    expect((await ProgressStore().load()).unlocked(exam.id), isFalse);
    await t.tap(find.text('Повторить'));
    await t.pumpAndSettle();
    expect(find.text('Не знаю'), findsOneWidget);
  });

  testWidgets('Проходной балл сохраняется и открывает следующий раздел', (t) async {
    final unit = course.units.singleWhere((unit) => unit.id == 'family');
    final exam = buildExam(unit.lessons.last, unit.lessons);
    await t.pumpWidget(MaterialApp(home: LessonScreen(lesson: exam)));
    for (final e in exam.exercises) {
      if (e is ClozeTyped) {
        await t.enterText(find.byType(TextField), e.answer);
      } else {
        final choice = find.text(e.answer.toString());
        await t.ensureVisible(choice);
        await t.tap(choice);
      }
      await t.pumpAndSettle();
      await t.tap(find.text('Проверить'));
      await t.pumpAndSettle();
    }
    expect(find.text('100%'), findsOneWidget);
    expect((await ProgressStore().load()).unlocked(exam.id), isTrue);
  });
  testWidgets('Слабые слова ограничены двадцатью, запускается тренировка', (t) async {
    final cards = repository.words().take(22).toList();
    await Future.wait([for (final w in cards) WordStore.record(w, false)]);
    await WordStore.record(cards.last, false);
    final weak = await WordStore.weak();
    expect(weak.length, 20);
    expect(weak.first.$1, cards.last);
    await t.pumpWidget(const MaterialApp(home: MainMenu()));
    await t.pumpAndSettle();
    await t.tap(find.text('Слабые слова'));
    await t.pumpAndSettle();
    await t.tap(find.text('Тренировать'));
    await t.pumpAndSettle();
    expect(t.widget<WordCards>(find.byType(WordCards)).count, 20);
  });
  void checkTopic(WidgetTester t, String name, double expected, String label) {
    final tile = find.ancestor(of: find.text(name), matching: find.byType(Card)).first;
    final bar = find.descendant(of: tile, matching: find.byType(LinearProgressIndicator));
    expect(t.widget<LinearProgressIndicator>(bar).value, closeTo(expected, 0.00001));
    expect(find.descendant(of: tile, matching: find.text(label)), findsOneWidget);
  }

  testWidgets('При возврате из вкладки уровней сетка обновляет прогресс', (t) async {
    await t.pumpWidget(const MaterialApp(home: PracticeScreen()));
    await t.pumpAndSettle();
    Future<void> switchTab(String label) async {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await switchTab('По темам');
    checkTopic(t, 'Еда и напитки', 0, '0%');
    await switchTab('По уровням');
    await WordStore.record(repository.wordById('water_n')!, true);
    await switchTab('По темам');
    checkTopic(t, 'Еда и напитки', 0.25 / 124, '<1%');
  });

  testWidgets('Темы и подтемы учитывают все статусы и отдельно считают выученные слова', (t) async {
    final fruit = repository
        .words(topic: 'food_drinks')
        .where((w) => w.subtopics.contains('fruit'))
        .toList();
    final data = {
      fruit[0].id: WordProgress(fruit[0].id, status: ProgressStatus.learned),
      fruit[1].id: WordProgress(fruit[1].id, status: ProgressStatus.review),
      fruit[2].id: WordProgress(fruit[2].id, status: ProgressStatus.learning),
    };
    await SharedPreferencesAsync().setString(wordProgressKey, jsonEncode(data));
    await t.pumpWidget(const MaterialApp(home: TopicGrid()));
    await t.pumpAndSettle();
    expect(find.text('1/124'), findsOneWidget);
    checkTopic(t, 'Еда и напитки', 1.85 / 124, '1%');
    await t.tap(find.text('Еда и напитки'));
    await t.pumpAndSettle();
    expect(find.text('1/${fruit.length}'), findsOneWidget);
    checkTopic(t, 'Фрукты', 1.85 / fruit.length, '19%');
    await t.tap(find.text('Фрукты'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Начать'));
    await t.tap(find.text('Начать'));
    await t.pumpAndSettle();
    expect(t.widget<WordCards>(find.byType(WordCards)).deck, fruit);
  });
}
