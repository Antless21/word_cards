import 'dart:convert';
import 'dart:math';

import 'package:test/test.dart';

import 'package:word_cards/training.dart';

void main() {
  const plane = Word(en: ['plane', 'airplane'], ru: ['самолёт']);
  const hotel = Word(en: ['hotel'], ru: ['отель', 'гостиница']);
  const deck = [plane, hotel];

  group('Проверка перевода', () {
    test('игнорирует регистр и пробелы по краям', () {
      expect(isCorrectAnswer('  APPLe  ', ['apple']), isTrue);
    });

    test('нормализует пробелы, табуляцию и переносы внутри фразы', () {
      expect(isCorrectAnswer('Ice \t  cream', [' ice\ncream ']), isTrue);
      expect(compareAnswer('icecream', ['ice cream']).kind, AnswerKind.almost);
    });

    test('считает е, Е, ё и Ё равнозначными в обе стороны', () {
      expect(isCorrectAnswer('самолет', ['САМОЛЁТ']), isTrue);
      expect(isCorrectAnswer('САМОЛЁТ', ['самолет']), isTrue);
    });

    test('принимает любой из переводов и проверяет всю строку', () {
      expect(isCorrectAnswer('ГОСТИНИЦА', hotel.ru), isTrue);
      expect(isCorrectAnswer('AIRPLANE', plane.en), isTrue);
      expect(compareAnswer('отел', hotel.ru).kind, AnswerKind.almost);
      expect(isCorrectAnswer('aple', ['apple']), isTrue);
      expect(isCorrectAnswer('отель; гостиница', hotel.ru), isFalse);
    });

    test('не засчитывает пустые ответы и отсутствующие переводы', () {
      expect(isCorrectAnswer('   ', ['', '  ']), isFalse);
      expect(isCorrectAnswer('', ['apple']), isFalse);
      expect(isCorrectAnswer('apple', []), isFalse);
    });

    test('разбирает варианты из словаря без дублей и пустых частей', () {
      final options = alternatives(' ; самолёт ; САМОЛЕТ;  воздушное   судно; ');
      expect(options, ['самолёт', 'воздушное судно']);
      expect(isCorrectAnswer('воздушное  судно', options), isTrue);
      expect(alternatives(' ;   ;'), isEmpty);
      expect(alternatives('хлеб'), ['хлеб']);
    });
  });

  group('Сравнение с вариантами', () {
    for (final (label, input, variants, kind, solution) in [
      ('полное совпадение', 'beach', ['beach'], AnswerKind.exact, 'beach'),
      ('пробелы и регистр', '  Ice   CREAM ', ['ice cream'], AnswerKind.exact, 'ice cream'),
      ('ё в обоих регистрах', 'САМОЛЕТ', ['самолёт'], AnswerKind.exact, 'самолёт'),
      (
        'поздний точный ответ важнее похожего',
        'colour',
        ['color', 'colour'],
        AnswerKind.exact,
        'colour',
      ),
      ('пропущена буква', 'brad', ['bread'], AnswerKind.almost, 'bread'),
      ('лишняя буква', 'breadd', ['bread'], AnswerKind.almost, 'bread'),
      ('замена буквы', 'беред', ['берег'], AnswerKind.almost, 'берег'),
      ('короткое слово', 'cot', ['cat'], AnswerKind.wrong, 'cat'),
      ('граница в четыре буквы', 'boak', ['book'], AnswerKind.wrong, 'book'),
      ('две ошибки в шести буквах', 'bottxx', ['bottle'], AnswerKind.wrong, 'bottle'),
      ('две ошибки в семи буквах', 'airpxxt', ['airport'], AnswerKind.almost, 'airport'),
      ('перестановка стоит две правки', 'airprot', ['airport'], AnswerKind.almost, 'airport'),
      ('три ошибки', 'airpxyz', ['airport'], AnswerKind.wrong, 'airport'),
      ('ближайший перевод', 'travler', ['traveller', 'traveler'], AnswerKind.almost, 'traveler'),
      ('совсем другое слово', 'пляж', ['берег'], AnswerKind.wrong, 'берег'),
      ('пустой ввод', ' ', ['длинный'], AnswerKind.wrong, 'длинный'),
      ('нет подходящих вариантов', 'word', ['  '], AnswerKind.wrong, ''),
    ]) {
      test(label, () {
        expect(compareAnswer(input, variants), (kind: kind, solution: solution));
      });
    }
    test('выделяет расхождение в обе стороны с исходным регистром', () {
      expect(differenceParts('Берек', 'берег').last, (text: 'к', highlight: true));
      expect(differenceParts('берег', 'Берек').last, (text: 'г', highlight: true));
      expect(differenceParts('самолёт', 'самолет').single.highlight, isFalse);
    });
  });

  group('Два состояния и подсказки', () {
    const bread = Word(
      en: ['bread'],
      ru: ['хлеб'],
      examples: [
        Example(en: 'No matching target here.', ru: 'Другой пример.'),
        Example(en: 'Bread, bread and breadcrumbs.', ru: 'Хлеб, хлеб и крошки.'),
      ],
    );
    test('пропуск закрывает все вхождения, не задевая части слов', () {
      expect(sentenceHint(bread), '____, ____ and breadcrumbs.');
      expect(sentenceHint(plane), isNull);
      final parts = exampleParts('Take a cab or a TAXI.', ['taxi', 'cab']);
      expect(parts.where((p) => p.highlight).map((p) => p.text), ['cab', 'TAXI']);
    });
    test('переключение направления не открывает ответ при наличии другой карточки', () {
      final round = TrainingRound(deck, {}, count: 1);
      final original = round.word;
      round.switchDirection();
      expect(round.word, isNot(original));
      expect(round.total, 1);
      expect(round.fromEnglish, isFalse);
    });

    test('маска строится по языку ответа', () {
      final round = TrainingRound([bread], {}, count: 1);
      expect(letterHint(round.expected.first), 'х _ _ _  ·  4 буквы');
      round.switchDirection();
      expect(letterHint(round.expected.first), 'b _ _ _ _  ·  5 букв');
    });
    test('сохраняет обе подсказки, засчитывает опечатку и повышает приоритет', () {
      final round = TrainingRound([bread], {}, count: 1, fromEnglish: false);
      expect(round.state, CardState.question);
      round.useHint();
      round.switchDirection();
      expect(round.fromEnglish, isFalse);
      round.useHint();
      round.useHint();
      expect(round.hintsUsed, 2);
      expect(round.submit('braad'), isTrue);
      expect(round.state, CardState.revealed);
      expect(round.result!.match.kind, AnswerKind.almost);
      expect(round.canHint, isFalse);
      expect(round.currentStats.priority, 2);
      expect(round.currentStats.correct, 1);
      expect(round.submit('bread'), isFalse);
      final saved = decodeStats(jsonEncode(round.stats)).values.single;
      expect(saved.lastHints, 2);
      expect(saved.hintsUsed, 2);
      round.advance();
      expect(round.attempts.single.hintsUsed, 2);
      expect(round.finished, isTrue);
      expect(round.firstCorrect, 1);
      expect(round.mistakes, isEmpty);
    });
    test('вторая подсказка без примера недоступна, повтор начинается с нуля', () {
      final round = TrainingRound([hotel], {}, count: 1);
      round.useHint();
      expect(round.canHint, isFalse);
      round.useHint();
      round.submit('отель', dontKnow: true);
      expect(round.state, CardState.revealed);
      expect(round.result!.dontKnow, isTrue);
      expect(round.result!.hintsUsed, 1);
      round.advance();
      expect(round.state, CardState.question);
      expect(round.result, isNull);
      expect(round.hintsUsed, 0);
      round.submit('отель');
      expect(round.attempts.last.hintsUsed, 0);
      expect(round.currentStats.hintsUsed, 1);
    });
    test('статистика старого формата загружается без подсказок', () {
      final stats = WordStats.fromJson({'correct': 2, 'errors': 1, 'priority': 2});
      expect(stats.hintsUsed, 0);
      expect(stats.lastHints, 0);
    });
  });

  group('Тренировка', () {
    test('пустой ввод пропускается, повторное нажатие не меняет статистику', () {
      final round = TrainingRound([hotel], {}, count: 1);
      expect(round.submit('  '), isFalse);
      expect(round.stats, isEmpty);
      expect(round.submit('гостиница'), isTrue);
      expect(round.submit('', dontKnow: true), isFalse);
      expect(round.currentStats.correct, 1);
      round.advance();
      expect(round.finished, isTrue);
      expect(round.firstCorrect, 1);
      expect(round.submit('отель'), isFalse);
    });

    test('«Не знаю» показывает варианты и возвращает слово ровно один раз', () {
      final round = TrainingRound([hotel], {}, count: 1);
      round.submit('отель', dontKnow: true);
      expect(round.correct, isFalse);
      expect(round.expected, hotel.ru);
      expect(round.currentStats.errors, 1);
      expect(round.currentStats.priority, 2);
      round.advance();
      expect(round.reviewing, isTrue);
      expect(round.word, hotel);
      expect(round.correct, isNull);
      round.submit('гостиница');
      expect(round.currentStats.priority, 2);
      expect(round.currentStats.correct, 1);
      round.advance();
      expect(round.finished, isTrue);
      expect(round.firstCorrect, 0);
      expect(round.corrected, 1);
      expect(round.mistakes, isEmpty);
    });

    test('повторяет ошибки в исходном направлении после последней карточки', () {
      final round = TrainingRound(deck, {}, count: 2);
      final first = round.word;
      round.submit('ошибка');
      round.advance();
      expect(round.reviewing, isFalse);
      round.switchDirection();
      final second = round.word;
      expect(second, isNot(first));
      round.submit('', dontKnow: true);
      round.advance();
      expect(round.word, first);
      expect(round.fromEnglish, isTrue);
      round.submit(first.ru.last);
      round.advance();
      expect(round.word, second);
      expect(round.fromEnglish, isFalse);
      round.submit('wrong');
      expect(round.currentStats.priority, 2);
      expect(round.currentStats.errors, 2);
      round.advance();
      expect(round.finished, isTrue);
      expect(round.corrected, 1);
      expect(round.mistakes.single.word, second);
      round.repeatMistakes();
      expect(round.total, 1);
      expect(round.word, second);
      round.submit(second.en.first);
      expect(round.currentStats.priority, 1);
      round.advance();
      expect(round.corrected, 2);
      expect(round.firstCorrect, 0);
      expect(round.mistakes, isEmpty);
    });

    test('при повторении не меняет результат первой попытки', () {
      final round = TrainingRound(deck, {}, count: 2);
      round.submit(round.expected.first);
      round.advance();
      round.submit('ошибка');
      round.advance();
      expect(round.total, 1);
      round.submit(round.expected.first);
      round.advance();
      expect(round.firstCorrect, 1);
      expect(round.words.length, 2);
      expect(round.corrected, 1);
    });
  });

  group('Приоритет и статистика', () {
    test('Повтор исходного слова или его варианта оставляет ту же карточку и подсказки', () {
      const phrase = Word(en: ['get up', 'rise'], ru: ['вставать']);
      const saved = WordStats(correct: 2, errors: 1, priority: 2);
      final round = TrainingRound([phrase], {phrase.statsKey(true): saved}, count: 1);
      round.useHint();
      for (final copy in ['  Get   UP ', 'RISE']) {
        expect(round.submit(copy), isFalse);
        expect(round.needsRussian, isTrue);
        expect(round.state, CardState.question);
        expect(round.attempts, isEmpty);
        expect(round.word, phrase);
        expect(round.currentStats, same(saved));
        expect(round.firstErrors, 0);
        expect(round.mistakes, isEmpty);
      }
      expect(round.submit('вставать'), isTrue);
      expect(round.needsRussian, isFalse);
      expect(round.attempts.single.hintsUsed, 1);
      expect(round.currentStats.correct, 3);
      round.advance();
      expect(round.finished, isTrue);
    });

    test('В обратном направлении и для допустимого совпадения английский ответ засчитывается', () {
      final reverse = TrainingRound([plane], {}, count: 1, fromEnglish: false);
      expect(reverse.submit(plane.en.first), isTrue);
      expect(reverse.correct, isTrue);
      const acronym = Word(en: ['Wi-Fi'], ru: ['Wi-Fi', 'вайфай']);
      final round = TrainingRound([acronym], {}, count: 1);
      expect(round.submit('wi-fi'), isTrue);
      expect(round.correct, isTrue);
    });

    test('после смены направления уже пройденные слова не возвращаются', () {
      const car = Word(en: ['car'], ru: ['машина']);
      final round = TrainingRound([plane, hotel, car], {}, count: 2);
      final answered = round.word;
      round.submit(round.expected.first);
      round.advance();
      round.stats[round.word.statsKey(false)] = const WordStats(priority: 5);
      round.switchDirection();
      expect(round.fromEnglish, isFalse);
      expect(round.total, 2);
      expect(round.word, isNot(answered));
      expect(round.expected, round.word.en);
      round.submit(round.expected.first);
      round.advance();
      expect(round.finished, isTrue);
      expect(round.firstCorrect, 2);
      expect(round.reviewing, isFalse);
    });

    test('приоритет остаётся в пределах 1–5', () {
      var stats = const WordStats();
      for (int attempt = 0; attempt < 8; attempt++) {
        stats = stats.record(false, automatic: false);
      }
      expect(stats.priority, 5);
      stats = stats.record(true, automatic: false);
      expect(stats.priority, 4);
      for (int attempt = 0; attempt < 8; attempt++) {
        stats = stats.record(true, automatic: false);
      }
      expect(stats.priority, 1);
    });

    test('статистика хранится по направлениям и переживает JSON-сериализацию', () {
      final round = TrainingRound([plane], {}, count: 1);
      round.submit('ошибка');
      final loaded = decodeStats(jsonEncode(round.stats));
      final reverse = TrainingRound([plane], loaded, count: 1, fromEnglish: false);
      expect(reverse.currentStats.errors, 0);
      reverse.submit('AIRPLANE');
      expect(reverse.currentStats.correct, 1);
      final forward = loaded[plane.statsKey(true)]!;
      expect(forward.errors, 1);
      expect(forward.priority, 2);
      expect(forward.lastPracticed, round.currentStats.lastPracticed);
      expect(forward.lastPracticed, isNotNull);
      expect(decodeStats(null), isEmpty);
    });

    test('записи личного словаря не смешиваются с базовыми словами', () {
      const personal = Word(en: ['hotel'], ru: ['отель'], personalId: '42');
      expect(personal.statsKey(true), isNot(hotel.statsKey(true)));
    });

    test('взвешенная выборка не дублирует карты, учитывает направление', () {
      final stats = {plane.statsKey(true): const WordStats(priority: 5)};
      final random = Random(31);
      int drawsOfPlane(bool forward) {
        int hits = 0;
        for (int draw = 0; draw < 6000; draw++) {
          final sample = drawWords(deck, 2, stats, forward, random: random);
          if (sample.first == plane) hits++;
          if (sample.first == sample.last) fail('Карточка попала в набор дважды');
        }
        return hits;
      }

      expect(drawsOfPlane(true), inInclusiveRange(4700, 5300));
      expect(drawsOfPlane(false), inInclusiveRange(2700, 3300));
      expect(drawWords(deck, 1, stats, true), hasLength(1));
    });
  });
}
