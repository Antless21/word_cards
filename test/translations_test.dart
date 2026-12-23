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
    ('plane_n_aircraft', true, ' САМОЛЕТ ', AnswerKind.exact, false),
    ('plane_n_aircraft', true, 'плоскость', AnswerKind.exact, true),
    ('plane_n_surface', true, 'самолёт', AnswerKind.exact, true),
    ('plane_n_surface', false, 'plane', AnswerKind.exact, false),
    ('plane_n_aircraft', false, 'airplane', AnswerKind.exact, true),
    ('plane_n_surface', false, 'airplane', AnswerKind.wrong, false),
    ('plane_n_aircraft', false, 'aeroplane', AnswerKind.exact, true),
    ('light_n', true, 'СВЕТ', AnswerKind.exact, false),
    ('light_n', true, 'освещение', AnswerKind.exact, true),
    ('light_n', true, 'легкий', AnswerKind.exact, true),
    ('light_n', true, 'светлый', AnswerKind.exact, true),
    ('light_n', true, 'зажигать', AnswerKind.exact, true),
    ('light_n', false, 'right', AnswerKind.wrong, false),
    ('right_adj', true, 'право', AnswerKind.exact, true),
    ('right_adj', true, 'правильный', AnswerKind.exact, true),
    ('right_adj', true, 'верный', AnswerKind.exact, true),
    ('right_adj', true, 'слева', AnswerKind.wrong, false),
    ('right_adj', false, 'light', AnswerKind.wrong, false),
    ('watch_n', true, '  НАРУЧНЫЕ   часы ', AnswerKind.exact, false),
    ('watch_n', true, 'смотреть', AnswerKind.exact, true),
    ('watch_n', false, 'look', AnswerKind.wrong, false),
    ('look_verb', false, 'watch', AnswerKind.exact, true),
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
