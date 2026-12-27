part of 'training.dart';

class Sense {
  const Sense({
    required this.pos,
    required this.ru,
    this.primary = false,
    this.hint = '',
    this.enSynonyms = const [],
    this.example,
    this.ipa,
    this.ipaUS,
  });
  final String pos;
  final List<String> ru;
  final bool primary;
  final String hint;
  final List<String> enSynonyms;
  final Example? example;
  final String? ipa, ipaUS;

  String get label =>
      const {
        'noun': 'сущ.',
        'verb': 'глагол',
        'adverb': 'нареч.',
        'adjective': 'прил.',
        'number': 'числит.',
        'numeral': 'числит.',
        'preposition': 'предлог',
        'pronoun': 'мест.',
        'phrase': 'фраза',
        'conjunction': 'союз',
        'determiner': 'определитель',
        'interjection': 'междом.',
        'auxiliary': 'вспом. глагол',
        'modal': 'модальный глагол',
        'article': 'артикль',
      }[pos] ??
      '';

  factory Sense.fromJson(Map<String, dynamic> data) {
    final values = data['ru'];
    final ru = values is String ? [values] : List<String>.from(values as List);
    if (ru.isEmpty || ru.any((s) => normalize(s).isEmpty)) {
      throw const FormatException('Пустой перевод');
    }
    return Sense(
      pos: data['pos'] ?? '',
      hint: data['hint'] ?? '',
      enSynonyms: List<String>.unmodifiable(data['enSynonyms'] ?? const []),
      example: data['example'] == null ? null : Example.fromJson(data['example']),
      ipa: data['transcription'],
      ipaUS: data['transcriptionUS'],
      ru: List.unmodifiable(ru),
      primary: data['primary'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'pos': pos,
    'ru': ru,
    if (primary) 'primary': true,
    if (hint.isNotEmpty) 'hint': hint,
    if (enSynonyms.isNotEmpty) 'enSynonyms': enSynonyms,
    if (example != null) 'example': example!.toJson(),
    if (ipa != null) 'transcription': ipa,
    if (ipaUS != null) 'transcriptionUS': ipaUS,
  };
}

List<Sense> _readSenses(Map<String, dynamic> data) {
  final items = data.containsKey('senses')
      ? [for (final item in data['senses'] as List) Sense.fromJson(item)]
      : [
          Sense.fromJson({'pos': data['pos'], 'ru': data['ru'], 'primary': true}),
        ];
  if (items.where((s) => s.primary).length != 1) {
    throw FormatException('Нужно одно основное значение для ${data["id"]}');
  }
  return List.unmodifiable(_primaryFirst(items));
}

Iterable<Sense> _primaryFirst(List<Sense> senses) sync* {
  yield senses.singleWhere((s) => s.primary);
  yield* senses.where((s) => !s.primary);
}

List<String> distinctTranslations(Iterable<String> values) {
  final seen = <String>{};
  return [
    for (final value in values)
      if (seen.add(normalize(value))) value,
  ];
}

/// Supplement for a single question. Never alters the learning deck or its IDs.
class ExtraAnswers {
  const ExtraAnswers({this.senses = const [], this.reverse = const []});
  final List<Sense> senses;
  final List<String> reverse;

  Iterable<String> english(Sense target) sync* {
    yield* reverse;
    for (final s in senses) {
      if (s.pos == target.pos && s.ru.any((t) => target.ru.map(normalize).contains(normalize(t)))) {
        yield* s.enSynonyms;
      }
    }
  }
}

/// Keep course examples and order. Only merge an overlapping sense when
/// doing so will not discard any additional translations or synonyms.
List<Sense> combinedSenses(List<Sense> course, List<Sense> supplement) {
  final result = course.toList();
  for (final next in supplement) {
    final terms = next.ru.map(normalize).toSet();
    final index = result.indexWhere(
      (s) =>
          s.pos == next.pos &&
          (terms.containsAll(s.ru.map(normalize)) ||
              s.ru.map(normalize).toSet().containsAll(terms)),
    );
    if (index >= 0) {
      final old = result[index];
      final ru = distinctTranslations([...old.ru, ...next.ru]);
      final synonyms = distinctTranslations([...old.enSynonyms, ...next.enSynonyms]);
      if (ru.length <= 5 && synonyms.length <= 4) {
        result[index] = Sense(
          pos: old.pos,
          ru: ru,
          primary: old.primary,
          hint: old.hint,
          example: old.example ?? next.example,
          ipa: old.ipa,
          ipaUS: old.ipaUS,
          enSynonyms: synonyms,
        );
        continue;
      }
    }
    result.add(next);
  }
  return result;
}

/// Keep homographs separate for progress and examples. Group only their Russian
/// translations. English aliases belong to their own entry, never to a sibling.
class TranslationIndex {
  TranslationIndex(Iterable<Word> words) {
    for (final word in words) {
      if (word.en.isEmpty || word.pos.isEmpty) continue;
      _byEnglish.putIfAbsent(normalize(word.en.first), () => []).add(word);
      _knownEnglish.addAll(word.en.map(normalize));
      var rank = 0;
      for (final sense in _primaryFirst(word.senses)) {
        for (final term in sense.ru) {
          rank++;
          if (!sense.primary && rank > 3) continue;
          final key = (normalize(term), sense.pos);
          final options = _reverse.putIfAbsent(key, () => []);
          options.add(word.en.first);
          if (sense.primary) options.addAll(word.en.skip(1));
        }
      }
    }
  }

  final _byEnglish = <String, List<Word>>{};
  final _knownEnglish = <String>{};
  final _reverse = <(String, String), List<String>>{};

  List<Sense> courseArticle(String en) => [
    for (final w in _byEnglish[normalize(en)] ?? const <Word>[]) ...w.senses,
  ];

  Word? matching(String en, Iterable<String> translations) {
    final options = _byEnglish[normalize(en)];
    if (options == null) return null;
    for (final value in translations.map(normalize)) {
      for (final word in options) {
        if (word.ru.any((t) => normalize(t) == value)) return word;
      }
    }
    return null;
  }

  List<String> russian(Word word) {
    if (word.pos.isEmpty) return word.ru;
    return distinctTranslations([
      ...word.ru,
      for (final other in _byEnglish[normalize(word.en.first)] ?? const <Word>[])
        if (other != word) ...other.ru,
    ]);
  }

  List<Sense> meanings(Word word) => [
    ...word.senses,
    if (word.hasArticle)
      for (final other in _byEnglish[normalize(word.en.first)] ?? const <Word>[])
        if (other.id != word.id && other.hasArticle) ...other.senses,
  ];

  // The prompt reveals only POS in English. No hidden distinction between
  // senses of the same POS can make an otherwise correct answer wrong.
  List<String> answers(
    Word word,
    bool fromEnglish, {
    Sense? target,
    ExtraAnswers extra = const ExtraAnswers(),
  }) {
    if (word.hasArticle) {
      final sense = target ?? word.senses.first;
      return distinctTranslations(
        fromEnglish
            ? [
                ...sense.ru,
                for (final other in [...meanings(word), ...extra.senses])
                  if (other.pos == sense.pos) ...other.ru,
              ]
            : [
                word.en.first,
                if (sense.primary) ...word.en.skip(1),
                ...sense.enSynonyms,
                ...extra.english(sense),
              ],
      );
    }
    if (fromEnglish) return russian(word);
    if (word.pos.isEmpty) return word.en;
    return distinctTranslations([...word.en, ...?_reverse[(normalize(word.ru.first), word.pos)]]);
  }

  bool differentMeaning(Prompt prompt, String input, {ExtraAnswers extra = const ExtraAnswers()}) {
    final word = prompt.word;
    if (!word.hasArticle) return false;
    final value = normalize(input);
    if (answers(
      word,
      prompt.fromEnglish,
      target: prompt.sense,
      extra: extra,
    ).any((x) => normalize(x) == value)) {
      return false;
    }
    if (extra.senses.any(
      (s) => (prompt.fromEnglish ? s.ru : s.enSynonyms).any((x) => normalize(x) == value),
    )) {
      return true;
    }
    final siblings = _byEnglish[normalize(word.en.first)] ?? const <Word>[];
    return [word, ...siblings].any(
      (entry) =>
          (prompt.fromEnglish
                  ? entry.ru
                  : [...entry.en, for (final s in entry.senses) ...s.enSynonyms])
              .any((x) => normalize(x) == value),
    );
  }

  AnswerMatch compare(
    Word word,
    bool fromEnglish,
    String input, {
    Sense? target,
    ExtraAnswers extra = const ExtraAnswers(),
  }) {
    final match = compareAnswer(input, answers(word, fromEnglish, target: target, extra: extra));
    // A real, excluded headword (light vs right) is not a typo of the answer.
    if (!fromEnglish &&
        word.pos.isNotEmpty &&
        match.kind == AnswerKind.almost &&
        _knownEnglish.contains(normalize(input))) {
      return (kind: AnswerKind.wrong, solution: word.en.first);
    }
    return match;
  }
}
