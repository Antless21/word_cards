import 'dart:convert';
import 'dart:math';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/dialogue_screen.dart';
import 'package:word_cards/lesson_controller.dart';
import 'package:word_cards/lesson_screen.dart';
import 'package:word_cards/main.dart';
import 'package:word_cards/practice_content.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/theme.dart';
import 'package:word_cards/training.dart';
import 'package:word_cards/word_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Dialogue cafe;
  late List<TrapChoice> traps;
  late List<Phrase> phrases;
  setUpAll(() async {
    await repository.load();
    cafe = (await practiceContent.dialogues()).singleWhere((d) => d.id == 'cafe');
    traps = await practiceContent.traps(random: Random(1));
    phrases = await practiceContent.phrases();
  });
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => call.method == 'getVoices'
          ? [
              {'locale': 'en-GB'},
            ]
          : 1,
    );
  });
  test('Ловушки без повторов и особый разбор ложного друга', () async {
    final all = await practiceContent.falseFriends();
    expect(all.length, 30);
    expect(traps.map((e) => e.trap).toSet(), hasLength(10));
    final lesson = Lesson(
      id: 'practice',
      title: 'Тест',
      unit: 'test',
      introWords: [],
      exercises: traps,
    );
    expect(Lesson.fromJson(lesson.toJson()).toJson(), lesson.toJson());
    final controller = LessonController(lesson, repeatMistakes: false);
    for (final task in traps) {
      final friend = all.singleWhere((f) => f.word == task.trap);
      final feedback = controller.submit(task.trap);
      expect(feedback.correct, isFalse);
      expect(feedback.explanation, contains(friend.tip));
      expect(feedback.explanation, contains(friend.realMeaning));
      expect(feedback.explanation, contains(friend.example.en));
      expect(task.options.toSet(), hasLength(3));
      controller.next();
    }
    expect(controller.finished, isTrue);
    expect(controller.errors, 10);
    controller.dispose();
  });
  test('Словарь сохраняет обе реплики, старую заметку и один экземпляр слова', () async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString(
      dictionaryKey,
      jsonEncode([const DictionaryEntry('user', 'Tea', 'чай', 'моя заметка')]),
    );
    final line = cafe.lines[1];
    final results = await Future.wait([
      saveDialogueWord(line, 'tea'),
      saveDialogueWord(line, 'tea'),
    ]);
    expect(results, [true, false]);
    final saved = (await readDictionary(prefs)).single;
    expect(saved.id, 'user');
    expect(saved.note, 'моя заметка\n\n${line.en}\n${line.ru}');
  });
  test('Мягкая проверка фразы в обе стороны и сохранение статуса', () async {
    final item = phrases.singleWhere((p) => p.en == 'make a decision');
    expect(item.topic, 'Устойчивые выражения');
    final w = item.toCard();
    for (final english in [true, false]) {
      final round = TrainingRound([w], {}, count: 1, fromEnglish: english);
      expect(round.submit(english ? '  ПРИНЯТЬ   решение ' : 'make a decisin'), isTrue);
      expect(round.correct, isTrue);
      await WordStore.record(w, round.correct);
    }
    expect((await WordStore.load())[item.toCard().id]!.correct, 2);
  });

  Future<void> start(WidgetTester t) async {
    t.view.physicalSize = const Size(360, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(theme: AppTheme.dark, home: const PracticeScreen()));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label);
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('Плитка ловушек открывает десять заданий и итог', (t) async {
    await start(t);
    await tap(t, 'Ловушки');
    final tasks = t
        .widget<LessonScreen>(find.byType(LessonScreen))
        .lesson
        .exercises
        .cast<TrapChoice>();
    for (final (i, e) in tasks.indexed) {
      await tap(t, i == 0 ? e.trap : e.answer);
      await tap(t, 'Проверить');
      if (i == 0) expect(find.text(e.detail), findsOneWidget);
      await tap(t, 'Дальше');
    }
    expect(find.text('Верно 9 из 10'), findsOneWidget);
  });
  testWidgets('Выбор уровня пересчитывает доступные размеры раунда фраз', (t) async {
    await start(t);
    await tap(t, 'Фразы');
    await tap(t, 'Все фразы');
    await tap(t, '50');
    await tap(t, 'A2');
    final chips = t.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    expect(chips.map((c) => (c.label as Text).data), ['10', '15', 'Все (25)']);
    expect(chips.last.selected, isTrue);
    expect(find.text('В раунде 25 фраз'), findsOneWidget);
    await tap(t, 'Начать');
    final screen = t.widget<WordCards>(find.byType(WordCards));
    expect(screen.count, 25);
    expect(screen.deck, hasLength(25));
    expect(screen.deck.every((w) => w.level == 'A2'), isTrue);
  });
  testWidgets('Фразы открывают общие карточки и записывают статистику', (t) async {
    await start(t);
    await tap(t, 'Фразы');
    await tap(t, 'Устойчивые выражения');
    await tap(t, 'Начать');
    final screen = t.widget<WordCards>(find.byType(WordCards));
    final expected = phrases.where((p) => p.topic == 'Устойчивые выражения');
    expect(screen.deck.map((w) => w.id), unorderedEquals(expected.map((p) => p.toCard().id)));
    expect(screen.deck.map((w) => w.en.first), contains('get rid of'));
    await tap(t, 'Не знаю');
    expect(find.text('Примеры'), findsOneWidget);
    expect((await SharedPreferencesAsync().getString(statsKey)), contains('base:phrase:'));
  });
  testWidgets('Кафе, озвучка, долгий тап, добавление из чата и три вопроса', (t) async {
    await start(t);
    await tap(t, 'Диалоги');
    await tap(t, 'В кафе');
    final line = cafe.lines.first;
    expect(find.text(cafe.lines[1].en), findsNothing);
    expect(find.byTooltip('Озвучить пример'), findsOneWidget);
    final paragraph = t.renderObject<RenderParagraph>(find.text(line.en));
    final startAt = line.en.indexOf('morning');
    final rect = paragraph
        .getBoxesForSelection(TextSelection(baseOffset: startAt, extentOffset: startAt + 7))
        .first
        .toRect();
    final point = paragraph.localToGlobal(rect.center);
    await t.longPressAt(point);
    await t.pumpAndSettle();
    expect(find.text(line.ru), findsOneWidget);
    await t.tapAt(point);
    await t.pumpAndSettle();
    final entry = (await readDictionary(SharedPreferencesAsync())).single;
    expect(entry.word, 'morning');
    expect(entry.note, contains(line.en));
    for (var i = 1; i < cafe.lines.length; i++) {
      await tap(t, 'Следующая реплика');
    }
    await tap(t, 'К вопросам');
    for (final q in cafe.questions) {
      await tap(t, q.answer);
      await tap(t, 'Проверить');
      await tap(t, 'Дальше');
    }
    expect(find.text('Верно 3 из 3'), findsOneWidget);
  });
}
