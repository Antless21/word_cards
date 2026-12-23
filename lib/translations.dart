part of 'training.dart';

class Sense {
  const Sense({required this.pos, required this.ru, this.primary = false});
  final String pos;
  final List<String> ru;
  final bool primary;

  factory Sense.fromJson(Map<String, dynamic> data) {
    final values = data['ru'];
    final ru = values is String ? [values] : List<String>.from(values as List);
    if (ru.isEmpty || ru.any((s) => normalize(s).isEmpty)) {
      throw const FormatException('Пустой перевод');
    }
    return Sense(
      pos: data['pos'] ?? '',
      ru: List.unmodifiable(ru),
      primary: data['primary'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {'pos': pos, 'ru': ru, if (primary) 'primary': true};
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

  List<String> answers(Word word, bool fromEnglish) {
    if (fromEnglish) return russian(word);
    if (word.pos.isEmpty) return word.en;
    return distinctTranslations([...word.en, ...?_reverse[(normalize(word.ru.first), word.pos)]]);
  }

  AnswerMatch compare(Word word, bool fromEnglish, String input) {
    final match = compareAnswer(input, answers(word, fromEnglish));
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
