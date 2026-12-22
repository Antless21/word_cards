import 'training.dart' show normalize;

part 'practice_choices.dart';

typedef Json = Map<String, dynamic>;

String _text(Object? value, String field) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Ожидается непустая строка: $field');
  }
  return value;
}

List<T> _list<T>(Json data, String field, T Function(Object?) parse) {
  final values = data[field];
  if (values is! List || values.isEmpty) throw FormatException('Пустой список: $field');
  return List<T>.unmodifiable(values.map(parse));
}

Json _object(Object? value) {
  if (value is! Json) throw const FormatException('Ожидается объект JSON');
  return value;
}

void _unique(Iterable<String> values, String label) {
  final seen = <String>{};
  for (final value in values) {
    if (!seen.add(normalize(value))) throw FormatException('Повтор в $label: $value');
  }
}

List<String> _strings(Json json, String field) {
  final items = _list(json, field, (v) => _text(v, field));
  _unique(items, field);
  return items;
}

class Course {
  final String id, title;
  final List<Unit> units;
  Course({required this.id, required this.title, required List<Unit> units})
    : units = List.unmodifiable(units);

  factory Course.fromJson(Json json) {
    final units = _list(json, 'units', (item) => Unit.fromJson(_object(item)));
    _unique(units.map((u) => u.id), 'units');
    _unique(units.expand((u) => u.lessons).map((l) => l.id), 'lessons');
    return Course(id: _text(json['id'], 'id'), title: _text(json['title'], 'title'), units: units);
  }

  Json toJson() => {
    'id': id,
    'title': title,
    'units': [for (final unit in units) unit.toJson()],
  };
}

class Unit {
  final String id, title;
  final List<Lesson> lessons;
  Unit({required this.id, required this.title, required List<Lesson> lessons})
    : lessons = List.unmodifiable(lessons);

  factory Unit.fromJson(Json json) {
    final id = _text(json['id'], 'id');
    final lessons = _list(json, 'lessons', (item) => Lesson.fromJson(_object(item)));
    final prior = <String>{};
    for (final lesson in lessons) {
      if (lesson.exam && (lesson != lessons.last || !lesson.sourceLessons.every(prior.contains))) {
        throw FormatException('Неверные источники контрольной');
      }
      prior.add(lesson.id);
      if (lesson.unit != id) throw FormatException('Урок ${lesson.id} указывает на другой юнит');
    }
    return Unit(id: id, title: _text(json['title'], 'title'), lessons: lessons);
  }

  Json toJson() => {
    'id': id,
    'title': title,
    'lessons': [for (final lesson in lessons) lesson.toJson()],
  };
}

class Lesson {
  final String id, title, unit;
  // Stable Word.id references distinguish senses of the same English word.
  final List<String> introWords;
  final List<Exercise> exercises;
  final List<Exercise> listening;
  final List<GrammarBlock> explanation;
  final String? level;
  bool get grammar => explanation.isNotEmpty;
  final List<String> sourceLessons;
  final int questionCount, passPercent;
  bool get exam => sourceLessons.isNotEmpty;
  final Set<Exercise> reviews;
  final Map<Exercise, String> origins;
  Lesson({
    required this.id,
    required this.title,
    required this.unit,
    required List<String> introWords,
    required List<Exercise> exercises,
    List<GrammarBlock> explanation = const [],
    this.level,
    this.listening = const [],
    this.sourceLessons = const [],
    this.questionCount = 0,
    this.passPercent = 80,
    this.reviews = const {},
    this.origins = const {},
  }) : explanation = List.unmodifiable(explanation),
       introWords = List.unmodifiable(introWords),
       exercises = List.unmodifiable(exercises);

  factory Lesson.fromJson(Json json) {
    final id = _text(json['id'], 'id');
    if (json['type'] == 'unit_test') {
      final count = json['questionCount'], pass = json['passPercent'] ?? 80;
      if (count is! int || count < 12 || count > 15 || pass is! int || pass < 1 || pass > 100) {
        throw FormatException('Параметры контрольной $id');
      }
      return Lesson(
        id: id,
        title: _text(json['title'], 'title'),
        unit: _text(json['unit'], 'unit'),
        introWords: [],
        exercises: [],
        sourceLessons: _strings(json, 'sourceLessons'),
        questionCount: count,
        passPercent: pass,
      );
    }
    final grammar = json['type'] == 'grammar';
    if (!grammar && json['type'] != null && json['type'] != 'lesson') {
      throw FormatException('Тип урока $id');
    }
    var index = 0;
    final exercises = _list(json, 'exercises', (item) {
      index++;
      try {
        return Exercise.fromJson(_object(item));
      } on FormatException catch (e) {
        throw FormatException('$id, задание $index: ${e.message}');
      }
    });
    return Lesson(
      id: id,
      title: _text(json['title'], 'title'),
      unit: _text(json['unit'], 'unit'),
      introWords:
          grammar ||
              (json['intro_words'] is List &&
                  (json['intro_words'] as List).isEmpty &&
                  exercises.every((e) => e is TrapChoice || e is DialogueQuestion))
          ? []
          : _strings(json, 'intro_words'),
      level: grammar ? _text(json['level'], 'level') : null,
      explanation: grammar
          ? _list(json, 'explanation', (v) => GrammarBlock.fromJson(_object(v)))
          : [],
      listening: json.containsKey('listening')
          ? _list(json, 'listening', (item) {
              final e = Exercise.fromJson(_object(item));
              if (e is! Listening) throw const FormatException('Ожидалось аудирование');
              return e;
            })
          : [],
      exercises: exercises,
    );
  }

  Json toJson() => {
    'id': id,
    'title': title,
    'unit': unit,
    if (exam) ...{
      'type': 'unit_test',
      'sourceLessons': sourceLessons,
      'questionCount': questionCount,
      'passPercent': passPercent,
    } else ...{
      if (grammar) ...{
        'type': 'grammar',
        'level': level,
        'explanation': [for (final b in explanation) b.toJson()],
      } else
        'intro_words': introWords,
      if (listening.isNotEmpty) 'listening': [for (final e in listening) e.toJson()],
      'exercises': [for (final exercise in exercises) exercise.toJson()],
    },
  };
}

sealed class Exercise {
  final String? explain;
  const Exercise({this.explain});

  factory Exercise.fromJson(Json json) => switch (json['type']) {
    'trap_choice' => TrapChoice.fromJson(json),
    'dialogue_question' => DialogueQuestion.fromJson(json),
    'choose_translation' => ChooseTranslation.fromJson(json),
    'cloze_choice' => ClozeChoice.fromJson(json),
    'cloze_typed' => ClozeTyped.fromJson(json),
    'context_meaning' => ContextMeaning.fromJson(json),
    'listen_choose' => ListenChoose.fromJson(json),
    'listen_type' => ListenType.fromJson(json),
    'choose_form' => ChooseForm.fromJson(json),
    'fix_mistake' => FixMistake.fromJson(json),
    'build_sentence' => BuildSentence.fromJson(json),
    'match_pairs' => MatchPairs.fromJson(json),
    final type => throw FormatException('Неизвестный тип задания: $type'),
  };

  Object get answer;
  Json toJson();
  Json _fields(String type) => {'type': type, 'explain': ?explain};
}

String? _explain(Json json) => json['explain'] == null ? null : _text(json['explain'], 'explain');
String _gap(Json json) {
  final sentence = _text(json['sentence'], 'sentence');
  if (RegExp(r'_+').allMatches(sentence).length != 1 ||
      !sentence.contains('___') ||
      sentence.contains('____')) {
    throw const FormatException('Нужен один пропуск ___');
  }
  return sentence;
}

sealed class ChoiceExercise extends Exercise {
  final List<String> options;
  @override
  final String answer;
  ChoiceExercise({required List<String> options, required this.answer, super.explain})
    : options = List.unmodifiable(options) {
    _unique(options, 'options');
    if (options.length < 2 || !options.contains(answer)) {
      throw const FormatException('Нужны варианты и один ответ из списка');
    }
  }
  @override
  Json _fields(String type) => {...super._fields(type), 'options': options, 'answer': answer};
}

final class ChooseTranslation extends ChoiceExercise {
  final String word;
  ChooseTranslation({
    required this.word,
    required super.options,
    required super.answer,
    super.explain,
  });
  factory ChooseTranslation.fromJson(Json json) => ChooseTranslation(
    word: _text(json['word'], 'word'),
    options: _strings(json, 'options'),
    answer: _text(json['answer'], 'answer'),
    explain: _explain(json),
  );
  @override
  Json toJson() => {..._fields('choose_translation'), 'word': word};
}

final class ClozeChoice extends ChoiceExercise {
  final String sentence, ru;
  ClozeChoice({
    required this.sentence,
    required this.ru,
    required super.options,
    required super.answer,
    super.explain,
  });
  factory ClozeChoice.fromJson(Json json) => ClozeChoice(
    sentence: _gap(json),
    ru: _text(json['ru'], 'ru'),
    options: _strings(json, 'options'),
    answer: _text(json['answer'], 'answer'),
    explain: _explain(json),
  );
  @override
  Json toJson() => {..._fields('cloze_choice'), 'sentence': sentence, 'ru': ru};
}

final class ClozeTyped extends Exercise {
  final String sentence, ru;
  @override
  final String answer;
  final bool showTranslation;
  const ClozeTyped({
    this.showTranslation = false,
    required this.sentence,
    required this.ru,
    required this.answer,
    super.explain,
  });
  factory ClozeTyped.fromJson(Json json) => ClozeTyped(
    showTranslation: json['showTranslation'] ?? false,
    sentence: _gap(json),
    ru: _text(json['ru'], 'ru'),
    answer: _text(json['answer'], 'answer'),
    explain: _explain(json),
  );
  @override
  Json toJson() => {
    ..._fields('cloze_typed'),
    if (showTranslation) 'showTranslation': true,
    'sentence': sentence,
    'ru': ru,
    'answer': answer,
  };
}

final class ContextMeaning extends ChoiceExercise {
  final String sentence, word;
  ContextMeaning({
    required this.sentence,
    required this.word,
    required super.options,
    required super.answer,
    super.explain,
  });
  factory ContextMeaning.fromJson(Json json) {
    final word = _text(json['word'], 'word');
    final sentence = _text(json['sentence'], 'sentence');
    if (!RegExp(r'\b' + RegExp.escape(word) + r'\b', caseSensitive: false).hasMatch(sentence)) {
      throw FormatException('В предложении нет слова $word');
    }
    return ContextMeaning(
      sentence: sentence,
      word: word,
      options: _strings(json, 'options'),
      answer: _text(json['answer'], 'answer'),
      explain: _explain(json),
    );
  }
  @override
  Json toJson() => {..._fields('context_meaning'), 'sentence': sentence, 'word': word};
}

final class MatchPairs extends Exercise {
  final Map<String, String> pairs;
  MatchPairs({required Map<String, String> pairs, super.explain})
    : pairs = Map.unmodifiable(pairs) {
    if (pairs.length < 2) throw const FormatException('Нужно хотя бы две пары');
    _unique(pairs.keys, 'pairs');
    _unique(pairs.values, 'pairs');
  }
  factory MatchPairs.fromJson(Json json) => MatchPairs(
    pairs: _object(json['pairs']).map((k, v) => MapEntry(_text(k, 'pairs'), _text(v, 'pairs'))),
    explain: _explain(json),
  );
  @override
  Map<String, String> get answer => pairs;
  @override
  Json toJson() => {..._fields('match_pairs'), 'pairs': pairs};
}

sealed class GrammarBlock {
  const GrammarBlock();
  Json toJson();
  factory GrammarBlock.fromJson(Json json) => switch (json['type']) {
    'text' || 'tip' => RuleText(_text(json['text'], 'text'), json['type'] == 'tip'),
    'table' => RuleTable(
      _list(json, 'rows', (row) {
        if (row is! List || row.length != 2) throw const FormatException('Нужны два столбца');
        return (_text(row.first, 'left'), _text(row.last, 'right'));
      }),
    ),
    'examples' => RuleExamples(
      _list(json, 'items', (v) {
        final item = _object(v);
        final en = _text(item['en'], 'en'), form = _text(item['form'], 'form');
        if (!en.contains(form)) throw const FormatException('Форма отсутствует в примере');
        return (en: en, form: form, ru: _text(item['ru'], 'ru'));
      }),
    ),
    _ => throw const FormatException('Неизвестный блок правила'),
  };
}

final class RuleText extends GrammarBlock {
  final String text;
  final bool tip;
  const RuleText(this.text, this.tip);
  @override
  Json toJson() => {'type': tip ? 'tip' : 'text', 'text': text};
}

final class RuleTable extends GrammarBlock {
  final List<(String, String)> rows;
  const RuleTable(this.rows);
  @override
  Json toJson() => {
    'type': 'table',
    'rows': [
      for (final r in rows) [r.$1, r.$2],
    ],
  };
}

final class RuleExamples extends GrammarBlock {
  final List<({String en, String form, String ru})> items;
  const RuleExamples(this.items);
  @override
  Json toJson() => {
    'type': 'examples',
    'items': [
      for (final i in items) {'en': i.en, 'form': i.form, 'ru': i.ru},
    ],
  };
}

final class ChooseForm extends ChoiceExercise {
  final String sentence;
  ChooseForm.fromJson(Json json)
    : sentence = _gap(json),
      super(
        options: _strings(json, 'options'),
        answer: _text(json['answer'], 'answer'),
        explain: _explain(json),
      );
  @override
  Json toJson() => {..._fields('choose_form'), 'sentence': sentence};
}

final class FixMistake extends ChoiceExercise {
  final String sentence;
  FixMistake.fromJson(Json json)
    : sentence = _text(json['sentence'], 'sentence'),
      super(
        options: _strings(json, 'options'),
        answer: _text(json['answer'], 'answer'),
        explain: _explain(json),
      ) {
    if (options.length != 3 || normalize(sentence) == normalize(answer)) {
      throw const FormatException('Нужны три варианта и исправление');
    }
  }
  @override
  Json toJson() => {..._fields('fix_mistake'), 'sentence': sentence};
}

final class BuildSentence extends Exercise {
  final String ru;
  final List<String> words, answers;
  static String clean(String s) => normalize(s).replaceFirst(RegExp(r'[.?!]$'), '');
  static String bag(String s) => (clean(s).split(' ')..sort()).join(' ');
  BuildSentence.fromJson(Json json)
    : ru = _text(json['ru'], 'ru'),
      words = _list(json, 'words', (v) => _text(v, 'words')),
      answers = _strings(json, 'answers'),
      super(explain: _explain(json)) {
    _unique(answers.map(clean), 'answers');
    if (words.length < 2 ||
        words.any((w) => w.contains(RegExp(r'\s'))) ||
        answers.any((a) => bag(a) != bag(words.join(' ')))) {
      throw const FormatException('Слова не соответствуют ответу');
    }
  }
  bool accepts(String value) => answers.any((a) => clean(a) == clean(value));
  @override
  String get answer => answers.first;
  @override
  Json toJson() => {..._fields('build_sentence'), 'ru': ru, 'words': words, 'answers': answers};
}

abstract interface class Listening {
  String get audio;
}

final class ListenChoose extends ChoiceExercise implements Listening {
  @override
  final String audio;
  final bool translation;
  ListenChoose.fromJson(Json json)
    : audio = _text(json['audio'], 'audio'),
      translation = json['translation'] == true,
      super(
        options: _strings(json, 'options'),
        answer: _text(json['answer'], 'answer'),
        explain: _explain(json),
      ) {
    if (options.length != 4 || (!translation && normalize(audio) != normalize(answer))) {
      throw const FormatException('Проверьте варианты аудирования');
    }
  }
  @override
  Json toJson() => {..._fields('listen_choose'), 'audio': audio, 'translation': translation};
}

final class ListenType extends Exercise implements Listening {
  @override
  final String audio;
  @override
  String get answer => audio;
  ListenType.fromJson(Json json)
    : audio = _text(json['audio'], 'audio'),
      super(explain: _explain(json)) {
    if (audio != _text(json['answer'], 'answer') || audio.contains(RegExp(r'\s'))) {
      throw const FormatException('Неверный ответ на диктант');
    }
  }
  @override
  Json toJson() => {..._fields('listen_type'), 'audio': audio, 'answer': answer};
}
