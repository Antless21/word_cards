import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/lesson_controller.dart';
import 'package:word_cards/lesson_plan.dart';
import 'package:word_cards/lesson_screen.dart';
import 'package:word_cards/game_logic.dart';
import 'package:word_cards/game_store.dart';
import 'package:word_cards/games.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/settings_service.dart';
import 'package:word_cards/tts_service.dart';
import 'package:word_cards/word_details.dart';
import 'package:word_cards/word_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');
  final calls = <MethodCall>[];
  late Lesson first;
  var voices = <String>[];
  bool fail = false;
  setUpAll(() async {
    await repository.load();
    first = (await CourseRepository().load()).units.first.lessons.first;
  });
  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    voices = ['en-GB', 'en-US'];
    fail = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (c) async {
        calls.add(c);
        if (c.method == 'getVoices') {
          return [
            for (final code in voices) {'locale': code},
          ];
        }
        if (c.method == 'isLanguageAvailable') return voices.contains(c.arguments);
        if (c.method == 'speak' && fail) throw PlatformException(code: 'missing');
        return 1;
      },
    );
    await settings.load();
    await tts.refresh();
    calls.clear();
  });
  test('Выбор акцента и скорости сохраняется, второй голос заменяет отсутствующий', () async {
    await settings.update(accent: 'en-US', slow: true);
    final stored = SettingsService();
    await stored.load();
    expect(stored.accent, 'en-US');
    expect(stored.slow, isTrue);
    await tts.speak('coffee');
    expect(calls.firstWhere((c) => c.method == 'setLanguage').arguments, 'en-US');
    expect(calls.firstWhere((c) => c.method == 'setSpeechRate').arguments, lessThan(.5));
    voices = ['en-GB'];
    await tts.refresh();
    expect(tts.accent, 'en-GB');
    await settings.update(sound: false);
    expect(tts.available, isFalse);
    await tts.speak('quiet');
    expect(calls.where((c) => c.method == 'speak'), hasLength(1));
  });
  test('Урок без голоса сохраняет все обычные задания', () async {
    voices = ['ru-RU'];
    await tts.refresh();
    expect(tts.available, isFalse);
    expect(withListening(first, tts.available).exercises, first.exercises);
    final plan = withListening(first, true);
    expect(plan.exercises.whereType<Listening>(), hasLength(2));
    final c = LessonController(plan);
    while (c.current is! Listening) {
      c.submit(c.current!.answer);
      c.next();
    }
    c.skipUnavailableAudio();
    expect(c.queue.whereType<Listening>(), isEmpty);
    expect(c.errors, 0);
    expect(c.total, first.exercises.length);
    c.dispose();
  });
  testWidgets('Ошибка движка скрывает кнопку без сообщения об ошибке', (t) async {
    fail = true;
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: SpeechButton('I like tea.', example: true))),
    );
    await t.tap(find.byTooltip('Озвучить пример'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Озвучить пример'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('Выбор, повтор, медленное чтение и диктант с опечаткой', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: LessonScreen(
          lesson: Lesson(
            id: 'audio',
            title: 'Тест',
            unit: 'a',
            introWords: [],
            exercises: first.listening,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await tap('Послушать ещё раз');
    await tap('Медленно');
    expect(calls.where((c) => c.method == 'speak'), hasLength(3));
    expect(calls.lastWhere((c) => c.method == 'setSpeechRate').arguments, lessThan(.5));
    await tap('вода');
    await tap('Проверить');
    await tap('Дальше');
    expect(find.text('coffee'), findsNothing);
    await t.enterText(find.byType(TextField), 'cofee');
    await t.pumpAndSettle();
    await tap('Проверить');
    expect(find.text('Почти! Ответ засчитан'), findsOneWidget);
  });
  test('Учитываются даже слова с первой ошибкой, рекорд независим от быстрого раунда', () async {
    for (final id in first.introWords) {
      await WordStore.record(repository.wordById(id)!, false);
    }
    final pool = await GameWords.load(audio: true);
    expect(pool.learned, hasLength(5));
    final round = QuickRound(pool.learned, [], audio: true);
    for (var i = 0; i < 4; i++) {
      expect(round.options.toSet(), hasLength(4));
      expect(round.answer(round.prompt.en.first, Duration.zero), isTrue);
      round.next();
    }
    expect(round.score, 50);
    round.answer(round.options.firstWhere((e) => e != round.solution), Duration.zero);
    expect(round.multiplier, 1);
    round.next();
    expect(round.answer(round.solution, const Duration(seconds: 60)), isFalse);
    final store = GameStore();
    await store.saveAudio(50);
    await store.saveAudio(10);
    expect((await store.records()).audio, 50);
    expect((await store.records()).score, isNull);
    await settings.resetProgress();
    expect((await store.records()).audio, isNull);
  });
  testWidgets('Аудио-раунд заканчивается через минуту и запускается заново', (t) async {
    final words = first.introWords.map((id) => repository.wordById(id)!).toList();
    await t.pumpWidget(
      MaterialApp(
        home: QuickGame(audio: true, store: GameStore(), words: Future.value(GameWords(words, []))),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('01:00'), findsOneWidget);
    expect(calls.where((c) => c.method == 'speak'), hasLength(1));
    await t.pump(const Duration(seconds: 60));
    await t.pumpAndSettle();
    expect(find.text('Лучший результат: 0'), findsOneWidget);
    await t.tap(find.text('Ещё раз'));
    await t.pumpAndSettle();
    expect(find.text('01:00'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
