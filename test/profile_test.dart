import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/activity_calendar.dart';
import 'package:word_cards/game_store.dart';
import 'package:word_cards/learning_progress.dart';
import 'package:word_cards/main.dart' hide main;
import 'package:word_cards/repository.dart';
import 'package:word_cards/settings_service.dart';
import 'package:word_cards/training.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repository.load);
  late SharedPreferencesAsync prefs;
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => [],
    );
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    prefs = SharedPreferencesAsync();
    await settings.load();
  });

  test('84 дня активности, две стороны слова, точность с границей в 7 дней', () async {
    final date = DateTime(2026, 12, 31, 12);
    final today = calendarDay(date);
    DateTime ago(int n) => DateTime(2026, 12, 31 - n, 12);
    final base = const WordStats()
        .record(true, automatic: false, time: ago(84))
        .record(true, automatic: false, time: ago(83))
        .record(true, automatic: false, time: ago(7))
        .record(true, automatic: false, time: ago(6))
        .record(true, automatic: false, time: date);
    final reversed = const WordStats()
        .record(false, automatic: false, time: date)
        .record(true, automatic: true, time: date);
    final other = const WordStats().record(false, automatic: false, time: date);
    await prefs.setString(
      statsKey,
      jsonEncode({'en-ru:base:tea': base, 'ru-en:base:tea': reversed, 'en-ru:base:cat': other}),
    );
    final store = ProgressStore(clock: () => date);
    await store.complete('u1', 1);
    await store.complete('u1', 2);
    final stats = await ProfileStats.load(now: date);
    expect(stats.activity, {today - 83: 1, today - 7: 1, today - 6: 1, today: 2});
    expect(stats.learned, 0);
    expect(stats.learning, 2);
    expect(stats.lessons, 1);
    expect(stats.xp, (await store.load()).totalXp);
    expect(stats.accuracy, 60);
  });

  test('Старое посещение сохраняется, ответы без даты не влияют на точность', () async {
    final old = WordStats(correct: 20, lastPracticed: DateTime(2026, 12, 31));
    final now = DateTime(2027, 1, 1);
    await prefs.setString(statsKey, jsonEncode({'en-ru:base:tea': old}));
    expect((await ProfileStats.load(now: now)).accuracy, 0);
    await prefs.setString(
      statsKey,
      jsonEncode({'en-ru:base:tea': old.record(false, automatic: false, time: now)}),
    );
    final profile = await ProfileStats.load(now: now);
    expect(profile.activity.length, 2);
    expect(profile.accuracy, 0);
    expect(profile.xp, 20);
  });

  test('Все настройки восстанавливаются новым экземпляром сервиса', () async {
    await settings.update(
      fromEnglish: false,
      count: 15,
      sound: false,
      vibration: false,
      autoSpeak: true,
      theme: ThemeMode.system,
    );
    final loaded = SettingsService();
    await loaded.load();
    expect(loaded.fromEnglish, isFalse);
    expect(loaded.count, 15);
    expect(loaded.sound, isFalse);
    expect(loaded.vibration, isFalse);
    expect(loaded.autoSpeak, isTrue);
    expect(loaded.theme, ThemeMode.system);
  });

  Future<void> start(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 720);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await settings.update(goal: 'Для себя', target: 10);
    await t.pumpWidget(const WordCardsApp());
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final item = find.text(label);
    if (item.evaluate().isEmpty) await t.scrollUntilVisible(item, 180);
    await t.ensureVisible(item);
    await t.pumpAndSettle();
    await t.tap(item);
    await t.pumpAndSettle();
  }

  Future<void> go(WidgetTester t, int index) async {
    await t.tap(find.byType(NavigationDestination).at(index));
    await t.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester t) async {
    await go(t, 4);
    await t.tap(find.byTooltip('Настройки'));
    await t.pumpAndSettle();
  }

  testWidgets('Навигация сохраняет поиск и прокрутку словаря, профиль обновляется', (t) async {
    await prefs.setString(
      dictionaryKey,
      jsonEncode([for (int i = 0; i < 30; i++) DictionaryEntry('$i', 'word$i', 'слово', '')]),
    );
    await start(t);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.text('Обучение'), findsNothing);
    expect(find.text('Практика'), findsOneWidget);
    await go(t, 3);
    await t.enterText(find.byType(TextField), 'word');
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, -500));
    await t.pumpAndSettle();
    final list = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable));
    final offset = t.state<ScrollableState>(list).position.pixels;
    expect(offset, greaterThan(0));
    await go(t, 4);
    expect(find.text('0 XP'), findsOneWidget);
    expect(find.byType(ActivityCalendar), findsOneWidget);
    expect(
      find.descendant(of: find.byType(ActivityCalendar), matching: find.byType(Tooltip)),
      findsNWidgets(84),
    );
    await go(t, 3);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'word');
    expect(t.state<ScrollableState>(list).position.pixels, offset);
    await prefs.setString(statsKey, jsonEncode({'en-ru:base:cat': const WordStats(correct: 4)}));
    await go(t, 4);
    expect(find.text('4 XP'), findsOneWidget);
  });

  testWidgets('Общая настройка раунда из практики и главной, тема сразу меняется', (t) async {
    await start(t);
    await openSettings(t);
    await tap(t, 'Русский → Английский');
    await tap(t, '10');
    await tap(t, 'Светлая');
    expect(Theme.of(t.element(find.byType(SettingsScreen))).brightness, Brightness.light);
    await t.pageBack();
    await t.pumpAndSettle();
    await go(t, 0);
    await tap(t, 'Практика');
    await tap(t, 'A2');
    await tap(t, 'По темам');
    await tap(t, 'Семья');
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '10')).selected, isTrue);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'По уровням');
    expect(t.widget<SegmentedButton<String>>(find.byType(SegmentedButton<String>)).selected, {
      'A1',
      'A2',
    });
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'Учить');
    await tap(t, 'Начать');
    final round = t.widget<WordCards>(find.byType(WordCards));
    expect(round.fromEnglish, isFalse);
    expect(round.count, 10);
  });

  testWidgets('Сброс только после второго подтверждения, словарь и настройки остаются', (t) async {
    await settings.update(count: 50);
    await prefs.setString(dictionaryKey, '[]');
    await prefs.setString(personalTopicsKey, '[]');
    await prefs.setString(statsKey, jsonEncode({'en-ru:base:cat': const WordStats(correct: 4)}));
    await ProgressStore().complete('first', 3);
    await GameStore().saveQuick(20);
    await start(t);
    await openSettings(t);
    await tap(t, 'Сбросить прогресс');
    await tap(t, 'Продолжить');
    await tap(t, 'Отмена');
    expect((await readStats()).length, 1);
    await tap(t, 'Сбросить прогресс');
    await tap(t, 'Продолжить');
    await tap(t, 'Удалить прогресс');
    expect(find.text('0 XP'), findsOneWidget);
    expect(await readStats(), isEmpty);
    expect((await ProgressStore().load()).stars, isEmpty);
    expect((await GameStore().records()).score, isNull);
    expect(await prefs.getString(dictionaryKey), '[]');
    expect(await prefs.getString(personalTopicsKey), '[]');
    await settings.load();
    expect(settings.count, 50);
  });

  testWidgets('Новая попытка обновляет календарь и XP без перезапуска', (t) async {
    await start(t);
    await go(t, 4);
    await go(t, 0);
    await tap(t, 'Учить');
    await tap(t, 'Начать');
    final deck = t.widget<WordCards>(find.byType(WordCards)).deck;
    final card = deck.firstWhere((w) => find.text(w.en.first).evaluate().isNotEmpty);
    await t.enterText(find.byType(TextField), card.ru.first);
    await tap(t, 'Проверить');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await go(t, 4);
    expect(find.text('1 XP'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(t.widget<ActivityCalendar>(find.byType(ActivityCalendar)).activity.values.single, 1);
    t.view.physicalSize = const Size(1024, 720);
    await t.pumpAndSettle();
    expect(find.text('Слов за день'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(ActivityCalendar), matching: find.byType(Tooltip)),
      findsNWidgets(84),
    );
  });

  testWidgets('Автопроизношение один раз на карточку, отключение звука блокирует речь', (t) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('flutter_tts');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await settings.update(autoSpeak: true);
    await start(t);
    await tap(t, 'Учить');
    await tap(t, 'Начать');
    await tap(t, 'Не знаю');
    await tap(t, 'Дальше');
    expect(calls.where((call) => call.method == 'speak'), hasLength(2));
    await t.pageBack();
    await t.pumpAndSettle();
    await settings.update(sound: false);
    await t.pumpAndSettle();
    await tap(t, 'Начать');
    expect(calls.where((call) => call.method == 'speak'), hasLength(2));
    expect(find.byTooltip('Озвучить слово'), findsNothing);
  });
}
