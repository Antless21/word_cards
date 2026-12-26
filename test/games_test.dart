import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/game_store.dart';
import 'package:word_cards/games.dart';
import 'package:word_cards/main.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/theme.dart';
import 'package:word_cards/training.dart';

const word = Word(en: ['tea'], ru: ['чай']);
const basics = [
  word,
  Word(en: ['egg'], ru: ['яйцо']),
  Word(en: ['red'], ru: ['красный']),
  Word(en: ['milk'], ru: ['молоко']),
  Word(en: ['sky'], ru: ['небо']),
  Word(en: ['road'], ru: ['дорога']),
];

Future<void> show(WidgetTester t, Widget home, {Size size = const Size(360, 720)}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(theme: AppTheme.dark, home: home));
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String name) async {
  final target = find.text(name);
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(target, 180);
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> saveWord(String en, String ru) => SharedPreferencesAsync().setString(
  dictionaryKey,
  jsonEncode([DictionaryEntry('1', en, ru, '')]),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repository.load);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('Из главного меню доступны четыре игры. Подсказки для нового пользователя', (
    t,
  ) async {
    await show(t, const MainMenu(), size: const Size(320, 568));
    await tap(t, 'Игры');
    expect(find.text('Найди пары'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Аудио-раунд'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Аудио-раунд'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Быстрый раунд'),
      -180,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, 'Быстрый раунд');
    expect(find.text('Сначала выучи слово'), findsOneWidget);
    await tap(t, 'К играм');
    await tap(t, 'Угадай слово');
    await tap(t, 'Открыть словарь');
    expect(find.text('Добавить'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'К играм');
  });

  testWidgets('3 ошибки завершают раунд, рекорд хранится после повтора, истечение таймера', (
    t,
  ) async {
    await show(
      t,
      QuickGame(store: GameStore(), words: Future.value(const GameWords([word], basics))),
      size: const Size(320, 568),
    );
    expect(find.text('03:00'), findsOneWidget);
    t.view.physicalSize = const Size(800, 720);
    await t.pump();
    expect(
      t.getTopRight(find.byIcon(Icons.favorite_rounded).last).dx,
      (800 + Spacing.pageWidth) / 2 - Spacing.md,
    );
    t.view.physicalSize = const Size(320, 568);
    await t.pump();
    await t.tap(find.text('чай'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('10'), findsOneWidget);
    for (int i = 0; i < 3; i++) {
      final wrong = basics
          .skip(1)
          .map((w) => w.ru.first)
          .firstWhere((s) => find.text(s).evaluate().isNotEmpty);
      final target = find.text(wrong);
      await t.ensureVisible(target);
      await t.tap(target);
      await t.pump(const Duration(seconds: 1));
    }
    await t.pumpAndSettle();
    expect(find.text('Жизни закончились'), findsOneWidget);
    expect(find.text('Лучший результат: 10'), findsOneWidget);
    await tap(t, 'Сыграть ещё');
    expect(find.text('0'), findsOneWidget);
    await t.pump(const Duration(minutes: 3));
    await t.pumpAndSettle();
    expect(find.text('Время вышло'), findsOneWidget);
    expect((await GameStore().records()).score, 10);
  });

  testWidgets('Найди пары скрывает все карты с первого кадра до первого касания', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MemoryGame(store: GameStore(), words: Future.value(const GameWords([], basics))),
      ),
    );
    // Pump only to the first frame with the board. An animation must not hide a leak.
    if (find.byKey(const ValueKey('memory-0')).evaluate().isEmpty) await t.pump();
    for (final elapsed in [Duration.zero, Motion.normal, const Duration(seconds: 2)]) {
      if (elapsed != Duration.zero) await t.pump(elapsed);
      expect(find.byIcon(Icons.auto_awesome_rounded), findsNWidgets(12));
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('Открой первую карту, чтобы запустить таймер.'), findsOneWidget);
      for (final w in basics) {
        expect(find.text(w.en.first), findsNothing);
        expect(find.text(w.ru.first), findsNothing);
      }
    }
    await t.tap(find.byKey(const ValueKey('memory-0')));
    await t.pump();
    await t.pump(Motion.normal);
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNWidgets(11));
    expect(find.text('Найди английское слово и его перевод.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Сетка 4 на 3 скрывает слова, считает ходы и записывает оба рекорда', (t) async {
    await show(
      t,
      MemoryGame(store: GameStore(), words: Future.value(const GameWords([], basics))),
      size: const Size(320, 568),
    );
    Finder card(int i) => find.byKey(ValueKey('memory-$i'));
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNWidgets(12));
    expect(t.getTopLeft(card(0)).dy, t.getTopLeft(card(3)).dy);
    expect(t.getTopLeft(card(4)).dy, greaterThan(t.getTopLeft(card(3)).dy));
    expect(t.getTopLeft(card(8)).dy, greaterThan(t.getTopLeft(card(7)).dy));
    expect(t.getBottomRight(card(11)).dy, lessThan(568));
    expect(find.text('tea'), findsNothing);
    final seen = <String, int>{};
    for (int i = 0; i < 12; i++) {
      await t.tap(card(i));
      await t.pump();
      await t.pump(const Duration(milliseconds: 260));
      final text = t.widget<Text>(find.descendant(of: card(i), matching: find.byType(Text)));
      seen[text.data!] = i;
      if (i.isOdd) {
        await t.pump(const Duration(seconds: 1));
        await t.pump(const Duration(milliseconds: 260));
      }
    }
    for (final w in basics) {
      final i = seen[w.en.first]!;
      if (i ~/ 2 == seen[w.ru.first]! ~/ 2) continue;
      await t.tap(card(i));
      await t.pump();
      await t.tap(card(seen[w.ru.first]!));
      await t.pump();
    }
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Все пары найдены!'), findsOneWidget);
    final best = await GameStore().records();
    expect(best.moves, inInclusiveRange(6, 12));
    expect(best.milliseconds, isNotNull);
    await tap(t, 'Сыграть ещё');
    expect(find.text('Ходы: 0'), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNWidgets(12));
  });

  testWidgets('При уменьшенном движении буквы получают результат без переворота', (t) async {
    await saveWord('tea', 'чай');
    t.binding.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await show(t, GamesScreen(dictionaryBuilder: (_) => const DictionaryPage()));
    await tap(t, 'Угадай слово');
    for (final key in ['C', 'A', 'T']) {
      await t.tap(find.byKey(ValueKey('key-$key')));
      await t.pump();
    }
    await t.tap(find.text('Проверить'));
    await t.pump();
    await t.pump();
    final line = find.byKey(const ValueKey('guess-0'));
    expect(line, findsOneWidget);
    expect(find.descendant(of: line, matching: find.byType(Transform)), findsNothing);
    await t.pumpAndSettle();
  });

  testWidgets('Ввод с экрана, удаление, восстановление, физическая клавиатура и Enter', (t) async {
    await saveWord('tea', 'чай');
    await show(
      t,
      GamesScreen(dictionaryBuilder: (_) => const DictionaryPage()),
      size: const Size(320, 568),
    );
    await tap(t, 'Угадай слово');
    expect(find.text('Попытка 1/6'), findsOneWidget);
    expect(t.getBottomRight(find.text('Проверить')).dy, lessThan(568));
    for (final key in ['C', 'B', '⌫', 'A', 'T']) {
      await t.tap(find.byKey(ValueKey('key-$key')));
      await t.pump();
    }
    await t.tap(find.text('Проверить'));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 110));
    final turns = find.descendant(
      of: find.byKey(const ValueKey('guess-0')),
      matching: find.byType(Transform),
    );
    expect(turns, findsNWidgets(3));
    expect(t.widget<Transform>(turns.first).transform.entry(1, 1), lessThan(.95));
    expect(t.widget<Transform>(turns.last).transform.entry(1, 1), 1);
    await t.pumpAndSettle();
    expect(find.text('Попытка 2/6'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'Угадай слово');
    expect(find.text('Попытка 2/6'), findsOneWidget);
    expect(turns, findsNothing);
    for (final key in [
      LogicalKeyboardKey.keyT,
      LogicalKeyboardKey.keyE,
      LogicalKeyboardKey.keyA,
      LogicalKeyboardKey.enter,
    ]) {
      await t.sendKeyEvent(key);
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.text('Слово угадано!'), findsOneWidget);
    expect(find.text('tea — чай'), findsOneWidget);
    await tap(t, 'К играм');
    expect(find.text('Угадано  ·  2/6'), findsOneWidget);
    await tap(t, 'Угадай слово');
    expect(find.text('Проверить'), findsNothing);
    await tap(t, 'К играм');
  });

  testWidgets('В полночь открытая игра обновляет задание, даже после победы', (t) async {
    var now = DateTime(2026, 1, 1, 23, 59, 57);
    final store = GameStore(clock: () => now);
    await saveWord('tea', 'чай');
    final puzzle = (await store.today(create: true))!;
    await store.savePuzzle(puzzle.submit('tea'));
    await show(t, DailyGame(store: store, dictionaryBuilder: (_) => const DictionaryPage()));
    expect(find.text('Слово угадано!'), findsOneWidget);
    await saveWord('coffee', 'кофе');
    now = DateTime(2026, 1, 2);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect((await store.today())!.target, 'COFFEE');
    expect(find.text('Попытка 1/6'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Плоская кнопка при нажатии сохраняет положение текста и границы', (t) async {
    await show(
      t,
      Scaffold(
        body: ChunkyButton(onPressed: () {}, child: const Text('Играть')),
      ),
    );
    final label = find.text('Играть');
    final start = t.getCenter(label);
    final bounds = t.getRect(find.byType(ChunkyButton));
    final gesture = await t.startGesture(start);
    await t.pump(const Duration(milliseconds: 150));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.getCenter(label), start);
    expect(t.getRect(find.byType(ChunkyButton)), bounds);
    await gesture.up();
    await t.pumpAndSettle();
    expect(t.getCenter(label), start);
  });
}
