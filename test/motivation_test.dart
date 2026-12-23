import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/learning_progress.dart';
import 'package:word_cards/main.dart' hide main;

import 'package:word_cards/onboarding.dart';
import 'package:word_cards/progress_engine.dart';
import 'package:word_cards/quest_service.dart';
import 'package:word_cards/reminders.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/settings_service.dart';
import 'package:word_cards/theme.dart';
import 'package:word_cards/training.dart';
import 'package:word_cards/word_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late List<Json> bank;
  late List<Achievement> rules;
  late Course course;
  QuestService make() => QuestService(clock: () => now);
  setUpAll(() async {
    await repository.load();
    course = await CourseRepository().load();
    bank = (jsonDecode(await rootBundle.loadString('assets/placement.json')) as List).cast<Json>();
    rules = (jsonDecode(await rootBundle.loadString('assets/achievements.json')) as List)
        .cast<Json>()
        .map(Achievement.fromJson)
        .toList();
  });
  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    now = DateTime(2026, 1, 3, 23, 59);
    await settings.load();
  });
  test('Квесты переживают перезапуск, за три награды бонус даётся один раз', () async {
    final q = make();
    await q.initialize(achievements: rules);
    final initial = q.today.map((e) => e.id).toSet();
    expect(initial.length, 3);
    await Future.wait([q.answer(true, word: 'one', start: true), q.answer(true, word: 'one')]);
    final again = make();
    await again.initialize(achievements: rules);
    expect(again.today.map((e) => e.id).toSet(), initial);
    expect(again.earned, contains('first'));
    await again.game();
    await again.lesson();
    for (var i = 0; i < 4; i++) {
      await again.answer(true, word: 'w$i', accuracy: 90);
    }
    expect(again.complete, isTrue);
    final reward = again.today.fold<int>(25, (sum, q) => sum + q.rewardXp);
    expect(again.xp, reward);
    await again.game();
    await again.lesson();
    expect(again.xp, reward);
    now = DateTime(2026, 1, 4);
    await again.rollover();
    expect(again.today.every((q) => !initial.contains(q.id) && q.progress == 0), isTrue);
    expect(again.xp, reward);
  });
  test('Первое событие после полуночи относится к новому дню', () async {
    final q = make();
    await q.initialize();
    final old = q.day;
    now = now.add(const Duration(minutes: 2));
    await q.lesson();
    expect(q.day, old + 1);
    expect(q.week().sessions, 1);
  });
  test('Сравнение недель, уникальные выученные слова, один воскресный показ', () async {
    final q = make();
    await q.initialize();
    now = DateTime(2025, 12, 28);
    await q.game();
    now = DateTime(2026, 1, 3);
    await q.answer(true, word: 'x', start: true, learned: true);
    await q.answer(false);
    await q.answer(true, word: 'x', learned: true);
    expect(await q.claimSunday(), isFalse);
    now = DateTime(2026, 1, 4);
    await q.rollover();
    expect(q.week().learned, 1);
    expect(q.week().accuracy, 67);
    expect(q.week().best, 5);
    expect(q.week(-1).sessions, 1);
    expect(await q.claimSunday(), isTrue);
    final again = make();
    await again.initialize();
    expect(await again.claimSunday(), isFalse);
  });
  test('В пустую неделю нет показа', () async {
    now = DateTime(2026, 1, 4);
    final q = make();
    await q.initialize();
    expect(await q.claimSunday(), isFalse);
  });
  test('Заморозки за 7 и 14 дней, предел 2, защита пропуска и обрыв', () {
    final days = List.generate(21, (i) => i);
    expect(streakState(days.take(6), 5).freezes, 0);
    expect(streakState(days.take(7), 6).freezes, 1);
    expect(streakState(days.take(14), 13).freezes, 2);
    expect(streakState(days, 20).freezes, 2);
    expect(streakState([...days, 22], 22), (streak: 22, freezes: 1));
    expect(streakState(days, 23), (streak: 21, freezes: 0));
    expect(streakState(days, 24).streak, 0);
  });
  group('Короткий тест уровня', () {
    Placement run(String path) {
      final exam = Placement(bank, random: Random(5));
      final prompts = <String>{};
      for (final step in path.split('')) {
        expect(exam.done, isFalse);
        expect(prompts.add(exam.current['prompt']), isTrue);
        exam.submit(switch (step) {
          '+' => exam.current['answer'],
          '?' => null,
          _ => 'ошибка',
        });
      }
      expect(exam.index, path.length);
      return exam;
    }

    test('два верных открывают следующий уровень', () {
      expect(run('++').current['level'], 'A2');
      expect(run('++++').current['level'], 'B1');
    });
    test('при 1:1 в обоих порядках остаёмся на том же уровне', () {
      for (final path in ['+-', '-+']) {
        expect(run(path).current['level'], 'A1');
      }
    });
    for (final (path, result) in [
      ('--', 'A1'),
      ('??', 'A1'),
      ('+-?', 'A1'),
      ('++-+-', 'A1'),
      ('+-+++--', 'A2'),
      ('++++--', 'A2'),
      ('++++-+?', 'A2'),
      ('++++++', 'B1'),
      ('?++-+++-+', 'B1'),
    ]) {
      test('$path → $result', () {
        final exam = run(path);
        expect(exam.done, isTrue);
        expect(exam.level, result);
        exam.submit(null);
        expect(exam.index, path.length);
      });
    }
    test('разные выборки без повторов и без изменения банка', () {
      List<String> prompts(int seed) {
        final exam = Placement(bank, random: Random(seed));
        final prompts = <String>[];
        while (!exam.done) {
          prompts.add(exam.current['prompt']);
          exam.submit(exam.index % 3 == 1 ? null : exam.current['answer']);
        }
        expect(prompts.toSet(), hasLength(9));
        return prompts;
      }

      final before = jsonEncode(bank);
      expect(prompts(1), isNot(equals(prompts(2))));
      expect(jsonEncode(bank), before);
    });
  });
  testWidgets('«Не знаю» отвечает, пропуск сохраняет прежний уровень без зачёта уроков', (t) async {
    await settings.update(level: 'B1');
    await t.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Onboarding()));
    Future<void> tap(String label) async {
      final item = find.text(label);
      await t.ensureVisible(item);
      await t.tap(item);
      await t.pumpAndSettle();
    }

    for (var i = 0; i < 3; i++) {
      await tap('Дальше');
    }
    await tap('Пройти тест уровня');
    await t.runAsync(() => rootBundle.loadString('assets/placement.json'));
    await t.pumpAndSettle();
    expect(find.text('Вопрос 1 · A1'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tap('Не знаю');
    expect(find.text('Вопрос 2 · A1'), findsOneWidget);
    expect(find.text('Уровень можно изменить позже'), findsOneWidget);
    await tap('Пропустить тест');
    expect(settings.onboarded, isTrue);
    expect(settings.level, 'B1');
    expect((await ProgressStore().load()).stars, isEmpty);
    expect(await WordStore.load(), isEmpty);
  });
  test('А2 зачтён без лишних XP, звёзды и ошибки сохранены', () async {
    final store = ProgressStore();
    await store.complete('u1_l1', 2);
    final word = repository.words(level: 'A1').first;
    await WordStore.record(word, false);
    await applyLevel('A2');
    final p = await store.load();
    expect(p.totalXp, 20);
    expect(p.stars['u1_l1'], 2);
    expect(p.stars['food_drinks_test'], 0);
    expect(p.unlocked(course.units[3].lessons.last.id), isTrue);
    expect(p.unlocked(course.units.last.lessons.first.id), isFalse);
    final words = await WordStore.load();
    expect(words.values.where((w) => w.status == ProgressStatus.review), hasLength(800));
    expect(words[word.id]!.mistakes, 1);
  });
  test('Цель отменяет напоминание, два направления считаются один раз', () {
    final item = const WordStats().record(true, automatic: false, time: now);
    expect(remainingToday({'en-ru:a': item, 'ru-en:a': item}, now, 2), 1);
    expect(remainingToday({'en-ru:a': item}, now, 1), 0);
    expect(remainingToday({'en-ru:a': item}, now.add(const Duration(days: 1)), 1), 1);
    expect(reminderText(5), 'Сегодня 5 слов на повторение');
  });
  testWidgets('Онбординг, перезапуск, квесты и награды', (t) async {
    await quests.initialize(achievements: rules);
    t.view.physicalSize = const Size(360, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    Future<void> tap(String label) async {
      final f = find.text(label);
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(const WordCardsApp());
    await tap('Дальше');
    await tap('Работа');
    await tap('Дальше');
    await tap('5 слов');
    await tap('Дальше');
    await tap('Начать с нуля');
    expect(find.text('5 слов на сегодня'), findsOneWidget);
    await settings.load();
    await t.pumpAndSettle();
    expect(settings.goal, 'Работа');
    expect(find.byType(Onboarding), findsNothing);
    await tap('Квесты дня');
    expect(find.text('Квесты'), findsOneWidget);
    await quests.lesson();
    await quests.game();
    for (int i = 0; i < 5; i++) {
      await quests.answer(true, word: 'q$i', accuracy: 100);
    }
    await t.pumpAndSettle();
    expect(find.text('Получено'), findsNWidgets(3));
    expect((await ProgressStore().load()).totalXp, quests.xp);
    await t.pumpWidget(const SizedBox());
  });
}
