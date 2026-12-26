import 'package:flutter_test/flutter_test.dart';
import 'package:word_cards/dictionary.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/training.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repository.load);

  test('В старом формате ru может быть строкой или списком', () {
    for (final ru in [
      'берег',
      ['берег', 'побережье'],
    ]) {
      final word = Word.fromJson({'id': 'coast_n', 'en': 'coast', 'pos': 'noun', 'ru': ru});
      expect(word.senses.single.primary, isTrue);
      expect(word.pos, 'noun');
      expect(word.ru, ru is String ? [ru] : ru);
    }
  });

  test('Основное значение идёт первым и сохраняет порядок синонимов', () {
    final word = Word.fromJson({
      'id': 'plane_n',
      'en': 'plane',
      'uncertain': true,
      'senses': [
        {
          'pos': 'verb',
          'ru': ['строгать'],
        },
        {
          'pos': 'noun',
          'ru': ['самолёт', 'аэроплан'],
          'primary': true,
        },
      ],
    });
    expect(word.uncertain, isTrue);
    expect(word.pos, 'noun');
    expect(word.ru, ['самолёт', 'аэроплан', 'строгать']);
    expect(word.senses.first.toJson(), {
      'pos': 'noun',
      'ru': ['самолёт', 'аэроплан'],
      'primary': true,
    });
  });

  test('Пустой перевод, ноль или два основных значения недопустимы', () {
    const one = {
      'pos': 'noun',
      'ru': ['слово'],
      'primary': true,
    };
    for (final senses in [
      [one, one],
      [
        {
          'pos': 'noun',
          'ru': ['слово'],
        },
      ],
      [
        {
          'pos': 'noun',
          'ru': [' '],
          'primary': true,
        },
      ],
    ]) {
      expect(
        () => Word.fromJson({'id': 'word_n', 'en': 'word', 'senses': senses}),
        throwsFormatException,
      );
    }
  });

  for (final (id, forward, input, kind, alternate) in [
    ('mother_n', true, ' мама ', AnswerKind.exact, false),
    ('mother_n', true, 'мать', AnswerKind.exact, true),
    ('pal_n', true, 'приятель', AnswerKind.exact, false),
    ('pal_n', true, 'друг', AnswerKind.exact, true),
    ('pal_n', true, 'дружок', AnswerKind.exact, true),
    ('pal_n', true, 'переписка', AnswerKind.wrong, false),
    ('home_n', true, 'дом', AnswerKind.exact, false),
    ('home_n', true, 'ЖИЛЬЕ', AnswerKind.exact, true),
    ('home_n', true, 'родина', AnswerKind.exact, true),
    ('home_adv', true, 'домой', AnswerKind.exact, false),
    ('home_adv', true, 'дома', AnswerKind.exact, true),
    ('home_adj', true, 'домашний', AnswerKind.exact, false),
    ('home_n', true, 'улица', AnswerKind.wrong, false),
    ('father_n', true, 'папа', AnswerKind.exact, true),
    ('daylight_n', true, 'дневной свет', AnswerKind.exact, false),
    ('daylight_n', true, 'бел', AnswerKind.wrong, false),
    ('tablespoon_n', true, 'столовая ложка', AnswerKind.exact, false),
    ('tablespoon_n', true, 'столовая', AnswerKind.wrong, false),
    ('fiction_n', true, 'вымысел', AnswerKind.exact, true),
    ('fiction_n', true, 'фантастика', AnswerKind.wrong, false),
    ('borrow_v', true, 'взять взаймы', AnswerKind.exact, false),
    ('lend_v', true, 'дать взаймы', AnswerKind.exact, false),
    ('home_n', false, 'house', AnswerKind.wrong, false),
    ('house_n', false, 'home', AnswerKind.wrong, false),
    ('plane_n_aircraft', true, ' САМОЛЕТ ', AnswerKind.exact, false),
    ('plane_n_aircraft', true, 'плоскость', AnswerKind.exact, true),
    ('plane_n_surface', true, 'самолёт', AnswerKind.exact, true),
    ('plane_n_surface', false, 'plane', AnswerKind.exact, false),
    ('plane_n_aircraft', false, 'airplane', AnswerKind.exact, true),
    ('plane_n_aircraft', false, 'aeroplane', AnswerKind.exact, true),
    ('light_n', true, 'СВЕТ', AnswerKind.exact, false),
    ('light_n', true, 'освещение', AnswerKind.exact, true),
    ('light_n', false, 'right', AnswerKind.wrong, false),
    ('right_adj', true, 'правильный', AnswerKind.exact, true),
    ('right_adj', true, 'верный', AnswerKind.exact, true),
    ('right_adj', true, 'слева', AnswerKind.wrong, false),
    ('right_adj', false, 'light', AnswerKind.wrong, false),
    ('watch_n', true, '  НАРУЧНЫЕ   часы ', AnswerKind.exact, false),
    ('watch_n', false, 'look', AnswerKind.wrong, false),
    ('look_verb', false, 'watch', AnswerKind.wrong, false),
    ('shop_n', false, '  STORE ', AnswerKind.exact, true),
    ('store_n', false, 'shop', AnswerKind.exact, true),
    ('table_n', true, 'таблица', AnswerKind.exact, true),
    ('table_n', true, 'таблицц', AnswerKind.almost, true),
    ('table_n', true, 'стул', AnswerKind.wrong, false),
    ('table_n', false, 'table', AnswerKind.exact, false),
    ('table_n', false, 'tablee', AnswerKind.almost, false),
  ]) {
    test('$id ${forward ? "en→ru" : "ru→en"} «$input»', () {
      final word = repository.wordById(id)!;
      final round = TrainingRound(
        [word],
        {},
        count: 1,
        fromEnglish: forward,
        translations: repository.translations,
      );
      expect(round.submit(input), isTrue);
      expect(round.result!.match.kind, kind);
      expect(round.result!.alternative, alternate);
      expect(round.firstErrors, kind == AnswerKind.wrong ? 1 : 0);
    });
  }

  test('home_adv продолжает прежнюю статистику и отделён от home_n', () {
    final home = repository.wordById('home_adv')!;
    final stats = {'en-ru:base:home_adv': const WordStats(correct: 4, errors: 2)};
    final round = TrainingRound([home], stats, count: 1, translations: repository.translations);
    expect(home.reference, 'home_adv');
    expect(repository.wordById('home_n')!.statsKey(false), 'ru-en:base:home_n');
    expect(home.statsKey(false), 'ru-en:base:home_adv');
    expect(home.pos, 'adverb');
    expect(round.expected.first, 'домой');
    expect(round.submit('дом'), isFalse);
    expect(round.retryMeaning, isTrue);
    expect(round.attempts, isEmpty);
    expect(round.currentStats.correct, 4);
    expect(round.submit('домой'), isTrue);
    expect(round.result!.mainAnswer, 'домой');
    expect(round.currentStats.correct, 5);
    expect(round.currentStats.errors, 2);
    expect(stats, hasLength(1));
  });

  for (final (id, forward, value) in [
    ('home_n', true, '  ДОМОЙ  '),
    ('home_n', true, 'домашний'),
    ('home_adj', true, 'дом'),
    ('home_adv', false, 'dwelling'),
    ('light_n', true, 'легкий'),
    ('light_n', true, 'светлый'),
    ('light_n', true, 'зажигать'),
    ('right_adj', true, 'право'),
    ('watch_n', true, 'смотреть'),
    ('plane_n_surface', false, 'airplane'),
    ('help_v', false, 'assistance'),
  ]) {
    test('Другое значение «$value» — повтор без ошибки', () {
      final word = repository.wordById(id)!;
      final round = TrainingRound(
        [word],
        {},
        count: 1,
        fromEnglish: forward,
        translations: repository.translations,
      );
      round.useHint();
      expect(round.submit(value), isFalse);
      expect(round.retryMeaning, isTrue);
      expect(round.stats, isEmpty);
      expect(round.attempts, isEmpty);
      expect(round.mistakes, isEmpty);
      expect(round.firstErrors, 0);
      expect(round.state, CardState.question);
      expect(round.submit(round.expected.first), isTrue);
      expect(round.hintsUsed, 1);
      expect(round.currentStats.attempts, 1);
    });
  }

  test('Повтор home_adv сохраняет часть речи', () {
    final home = repository.wordById('home_adv')!;
    final stats = {home.statsKey(true): const WordStats(correct: 1)};
    final round = TrainingRound([home], stats, count: 1, translations: repository.translations);
    expect(round.target.label, 'нареч.');
    expect(round.submit('дом'), isFalse);
    expect(round.submit('', dontKnow: true), isTrue);
    round.advance();
    expect(round.reviewing, isTrue);
    expect(round.target.pos, 'adverb');
    expect(round.submit(' ДОМОЙ '), isTrue);
    expect(round.result!.accepted, isTrue);
    expect(round.firstErrors, 1);
  });

  test('ru→en допускает синоним только выбранного значения', () {
    final home = repository.wordById('home_n')!;
    final stats = <String, WordStats>{};
    TrainingRound make() => TrainingRound([home], stats, fromEnglish: false, count: 1);
    final first = make();
    expect(first.submit('DWELLING'), isTrue);
    expect(first.result!.alternative, isTrue);
    expect(first.result!.mainAnswer, 'home');
    final second = make();
    expect(second.target.ru, ['родина']);
    expect(second.submit('dwelling'), isFalse);
    expect(second.submit('home'), isTrue);
    expect(second.currentStats.errors, 0);
  });

  test('pal употребляется отдельно, home сохраняет три разных ID', () {
    final pal = repository.wordById('pal_n')!;
    expect(pal.note, 'разговорное');
    expect(pal.senses.single.example?.en, 'He is my old pal.');
    expect(pal.examples.any((e) => e.en.toLowerCase().contains('pen pal')), isFalse);
    for (final (id, pos, answer) in [
      ('home_n', 'noun', 'дом'),
      ('home_adv', 'adverb', 'домой'),
      ('home_adj', 'adjective', 'домашний'),
    ]) {
      final card = repository.wordById(id)!;
      expect(card.pos, pos);
      expect(card.ru.first, answer);
      expect(repository.matching('home', [answer])?.id, id);
      expect(repository.translations.meanings(card).map((s) => s.pos).toSet(), {
        'noun',
        'adverb',
        'adjective',
      });
      expect(card.senses.every((s) => s.example != null), isTrue);
    }
  });

  test('У каждой карточки все переводы доступны в нужном направлении', () {
    for (final word in repository.words()) {
      for (final sense in word.senses) {
        expect(repository.translations.answers(word, true, target: sense), containsAll(sense.ru));
        expect(
          repository.translations.answers(word, false, target: sense),
          containsAll([word.en.first, ...sense.enSynonyms]),
        );
        expect(Sense.fromJson(sense.toJson()).toJson(), sense.toJson());
      }
    }
  });

  test('Обратный индекс учитывает позицию перевода, часть речи и границы значения', () {
    const subject = Word(en: ['shore'], pos: 'noun', ru: ['берег']);
    Word other(String name, String pos, List<String> first, List<String> second) => Word(
      en: [name, '${name}_alias'],
      senses: [
        Sense(pos: 'noun', ru: first, primary: true),
        Sense(pos: pos, ru: second),
      ],
    );
    final index = TranslationIndex([
      subject,
      other('second', 'noun', ['а'], ['берег']),
      other('third', 'noun', ['а'], ['б', 'берег']),
      other('fourth', 'noun', ['а', 'б'], ['в', 'берег']),
      other('verb', 'verb', ['а'], ['берег']),
      other('primary', 'noun', ['а', 'б', 'в', 'берег'], ['г']),
    ]);
    expect(index.answers(subject, false), ['shore', 'second', 'third', 'primary', 'primary_alias']);
  });

  test('Значения plane объединены в словаре, прогресс и основное значение раздельны', () {
    final surface = repository.wordById('plane_n_surface')!;
    final aircraft = repository.wordById('plane_n_aircraft')!;
    expect(surface.statsKey(true), isNot(aircraft.statsKey(true)));
    const entry = DictionaryEntry('personal', 'plane', 'плоскость', 'геометрия');
    expect(entry.displayTranslations, ['плоскость', 'самолёт']);
    expect(entry.containsWord(aircraft), isTrue);
    expect(entry.matches('самолет'), isTrue);
    expect(entry.toCard().ru.first, 'плоскость');
    expect(entry.toCard().note, 'геометрия');
    expect(entry.toJson()['translation'], 'плоскость');
  });

  test('Пять переводов при показе не обрезают собственные записи', () {
    const entry = DictionaryEntry('personal', 'custom', 'а; б; в; г; д; е', '');
    expect(entry.displayTranslations, ['а', 'б', 'в', 'г', 'д']);
    expect(entry.toCard().ru, hasLength(6));
  });
}
