import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/learning_progress.dart';
import 'package:word_cards/training.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late ProgressStore store;
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    now = DateTime(2026, 12, 31, 23, 58);
    store = ProgressStore(clock: () => now);
  });

  test('Одна звезда открывает следующий урок, при повторе сохраняется рекорд', () async {
    final initial = await store.load();
    expect(initial.unlocked(null), isTrue);
    expect(initial.unlocked('first'), isFalse);
    await store.complete('first', 1);
    expect((await store.load()).unlocked('first'), isTrue);
    await store.complete('first', 3);
    final repeat = await store.complete('first', 2);
    expect(repeat.earned, 20);
    expect(repeat.stars, 2);
    final loaded = await ProgressStore(clock: () => now).load();
    expect(loaded.stars, {'first': 3});
    expect(loaded.totalXp, 60);
    expect(loaded.streak, 1);
    expect(loaded.unlocked('second'), isFalse);
  });

  test(
    'XP карточек и уроков суммируются без двойного начисления, серия проходит через Новый год',
    () async {
      final old = {
        'en-ru:base:water': WordStats(correct: 8, lastPracticed: now.toUtc()),
        'ru-en:base:water': const WordStats(correct: 2, errors: 3),
      };
      await SharedPreferencesAsync().setString(statsKey, jsonEncode(old));
      now = DateTime(2027, 1, 1, 0, 1);
      final award = await store.complete('lesson', 3);
      expect(award.progress.streak, 2);
      expect(award.bonus, 2);
      expect(award.earned, 32);
      expect(award.progress.totalXp, 42);
      expect((await store.load()).totalXp, 42);
      expect((await store.load()).cardXp, 10);
      final raw = await SharedPreferencesAsync().getString(statsKey);
      expect(decodeStats(raw).values.first.correct, 8);
    },
  );

  test('Вчерашняя серия видна до конца дня, после перерыва начинается заново', () async {
    expect((await store.load()).streak, 0);
    await store.recordPractice();
    await store.recordPractice();
    now = DateTime(2027, 1, 1, 23, 59);
    expect((await store.load()).streak, 1);
    await store.recordPractice();
    expect((await store.load()).streak, 2);
    now = DateTime(2027, 1, 3);
    expect((await store.load()).streak, 0);
    final result = await store.complete('lesson', 1);
    expect(result.bonus, 0);
    expect(result.progress.streak, 1);
  });

  test('Бонус ограничен десятью XP, повтор в тот же день не продлевает серию', () async {
    for (int i = 1; i <= 9; i++) {
      now = DateTime(2027, 1, i);
      await store.complete('lesson', 2);
    }
    final result = await store.complete('lesson', 1);
    expect(result.progress.streak, 9);
    expect(result.earned, 20);
    expect(result.bonus, 10);
  });

  test('Невалидный результат не сохраняется', () async {
    await expectLater(store.complete('test', 0), throwsRangeError);
    await expectLater(store.complete('test', 4), throwsRangeError);
    expect((await store.load()).stars, isEmpty);
  });
}
