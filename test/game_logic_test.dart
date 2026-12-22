import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/dictionary.dart';
import 'package:word_cards/game_logic.dart';
import 'package:word_cards/game_store.dart';
import 'package:word_cards/learning_progress.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/training.dart';

const vocab = [
  Word(en: ['tea'], ru: ['чай']),
  Word(en: ['red'], ru: ['красный']),
  Word(en: ['milk'], ru: ['молоко']),
  Word(en: ['egg'], ru: ['яйцо']),
  Word(en: ['sky'], ru: ['небо']),
  Word(en: ['road'], ru: ['дорога']),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repository.load);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  test('В вопросы входят завершённые уроки и верные ответы, включая личные и обратные', () async {
    final prefs = SharedPreferencesAsync();
    final known = repository.words().last;
    const personal = DictionaryEntry('my', 'raccoon', 'енот', '');
    await prefs.setString(dictionaryKey, jsonEncode([personal]));
    await prefs.setString(
      statsKey,
      jsonEncode({
        known.statsKey(false): const WordStats(correct: 1),
        personal.toCard().statsKey(true): const WordStats(correct: 1),
        repository.words()[10].statsKey(true): const WordStats(errors: 1),
      }),
    );
    expect(
      (await GameWords.load()).learned.map((e) => e.en.first),
      unorderedEquals([known.en.first, 'raccoon']),
    );
    await ProgressStore().complete('u1_l1', 1);
    expect(
      (await GameWords.load()).learned.map((e) => e.en.first),
      containsAll(['water', 'coffee', 'glass', 'milk', 'bread']),
    );
  });

  test('Варианты не дублируют значения, вопрос только из пройденных слов', () {
    const bank = Word(en: ['bank'], ru: ['банк', 'берег']);
    final game = QuickRound(
      [bank],
      [
        const Word(en: ['bank'], ru: ['отмель']),
        const Word(en: ['shore'], ru: ['Берег']),
        ...vocab,
      ],
      random: Random(1),
    );
    expect(game.prompt, bank);
    expect(game.options.toSet(), hasLength(4));
    expect(game.options, contains('банк'));
    expect(game.options, isNot(contains('Берег')));
    expect(game.options, isNot(contains('отмель')));
    expect(game.answer('банк', Duration.zero), isTrue);
    expect(game.answer('банк', Duration.zero), isFalse);
    expect(game.score, 10);
  });

  test('Нет повтора на стыке циклов, ×2 после трёх, предел ×5, ошибка сбрасывает серию', () {
    final game = QuickRound(vocab, [], random: Random(3));
    for (int i = 0; i < 18; i++) {
      final prompt = game.prompt;
      game.answer(prompt.ru.first, Duration.zero);
      game.next();
      expect(game.prompt, isNot(prompt));
      if (i == 2) expect(game.multiplier, 2);
      if (i == 3) expect(game.score, 50);
    }
    expect(game.multiplier, 5);
    expect(game.score, 600);
    game.answer(game.options.firstWhere((s) => s != game.prompt.ru.first), Duration.zero);
    expect(game.lives, 2);
    expect(game.multiplier, 1);
    expect(game.streak, 0);
  });

  test('Три ошибки или три минуты останавливают приём ответов', () {
    final game = QuickRound(vocab, []);
    const time = Duration(seconds: 180);
    expect(game.finished(const Duration(milliseconds: 179999)), isFalse);
    expect(game.finished(time), isTrue);
    expect(game.answer(game.prompt.ru.first, time), isFalse);
    for (int i = 0; i < 3; i++) {
      game.answer(game.options.firstWhere((s) => s != game.prompt.ru.first), Duration.zero);
      game.next();
    }
    expect(game.finished(Duration.zero), isTrue);
    expect(game.answer(game.prompt.ru.first, Duration.zero), isFalse);
    expect(game.score, 0);
  });

  test('В колоде 6 уникальных пар. Нельзя открыть ту же карту дважды или третью при промахе', () {
    final game = MemoryBoard([vocab.first, vocab.first], vocab, random: Random(7));
    expect(game.cards.map((e) => e.text).toSet(), hasLength(12));
    expect(game.flip(0), isTrue);
    expect(game.flip(0), isFalse);
    expect(game.moves, 0);
    final other = game.cards.indexWhere((e) => e.pair != game.cards.first.pair);
    game.flip(other);
    expect(game.mismatch, isTrue);
    expect(game.flip(5), isFalse);
    game.conceal();
    expect(game.visible(0), isFalse);
    expect(game.visible(other), isFalse);
    for (int pair = 0; pair < 6; pair++) {
      final a = game.cards.indexWhere((e) => e.pair == pair);
      final b = game.cards.lastIndexWhere((e) => e.pair == pair);
      game.flip(a);
      game.flip(b);
      expect(game.found(a), isTrue);
      expect(game.flip(a), isFalse);
    }
    expect(game.complete, isTrue);
    expect(game.moves, 7);
  });

  test('Рекорды ходов и времени независимы, худший результат не затирает лучший', () async {
    final store = GameStore();
    await store.saveQuick(70);
    await store.saveQuick(20);
    await store.savePairs(9, 20400);
    await store.savePairs(8, 34000);
    await store.savePairs(10, 18760);
    final best = await GameStore().records();
    expect(best.score, 70);
    expect(best.moves, 8);
    expect(best.milliseconds, 18760);
  });

  test(
    'Цвета повторных букв учитывают сначала точные совпадения и не теряют лучший цвет клавиши',
    () {
      const miss = LetterMark.absent;
      const yes = LetterMark.exact;
      const near = LetterMark.misplaced;
      expect(gradeLetters('APPLE', 'ALLEY'), [yes, near, miss, near, miss]);
      expect(gradeLetters('SHEEP', 'EEEEE'), [miss, miss, yes, yes, miss]);
      final game = DailyPuzzle(1, 'SHEEP', 'овца').submit('eeeee').submit('eagle');
      expect(game.keyboard['E'], yes);
      expect(game.keyboard['G'], miss);
    },
  );

  test('Короткий ответ не тратит попытку. После шестой попытки и победы ввод закрыт', () {
    final game = DailyPuzzle(15, 'EGG', 'яйцо');
    expect(game.submit('eg'), same(game));
    expect(game.submit('ёёё'), same(game));
    final won = game.submit('egg');
    expect(won.won, isTrue);
    expect(won.submit('leg'), same(won));
    var lost = game;
    for (int i = 0; i < 6; i++) {
      lost = lost.submit('leg');
    }
    expect(lost.done, isTrue);
    expect(lost.won, isFalse);
    expect(lost.submit('egg'), same(lost));
  });

  test('Пустой словарь и фразы не подменяют слово дня встроенным словом', () async {
    expect(await GameStore().today(create: true), isNull);
    expect(
      DailyPuzzle.choose(20, const [
        Word(en: ['ice cream', 'example-2'], ru: ['пример']),
      ]),
      isNull,
    );
    expect(DailyPuzzle.choose(20, vocab)!.target, DailyPuzzle.choose(20, vocab.reversed)!.target);
    expect(DailyPuzzle.choose(20, vocab)!.target, isNot(DailyPuzzle.choose(21, vocab)!.target));
  });

  test('Слово и попытки переживают перезапуск и изменение словаря до местной полуночи', () async {
    var now = DateTime(2026, 12, 31, 23, 59);
    final prefs = SharedPreferencesAsync();
    await prefs.setString(
      dictionaryKey,
      jsonEncode([const DictionaryEntry('1', 'tea', 'чай', '')]),
    );
    final store = GameStore(clock: () => now);
    final puzzle = (await store.today(create: true))!;
    await store.savePuzzle(puzzle.submit('cat'));
    await prefs.setString(
      dictionaryKey,
      jsonEncode([const DictionaryEntry('2', 'sky', 'небо', '')]),
    );
    final restored = await GameStore(clock: () => now).today(create: true);
    expect(restored!.target, 'TEA');
    expect(restored.guesses, ['CAT']);
    now = DateTime(2027, 1, 1);
    final next = await store.today(create: true);
    expect(next!.target, 'SKY');
    expect(next.guesses, isEmpty);
    await store.savePuzzle(restored);
    expect((await store.today())!.target, 'SKY');
  });
}
