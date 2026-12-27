import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'repository.dart';
import 'training.dart';

class DictionaryEntry {
  const DictionaryEntry(
    this.id,
    this.word,
    this.translation,
    this.note, {
    this.updatedAt,
    this.pos,
  });
  final String? updatedAt, pos;

  final String id;
  final String word;
  final String translation;
  final String note;

  factory DictionaryEntry.fromJson(Map<String, dynamic> json, int index) {
    final word = (json['word'] as String).trim();
    final translation = (json['translation'] as String).trim();
    if (word.isEmpty || translation.isEmpty) {
      throw const FormatException('Пустое слово или перевод');
    }
    final id = json['id'] as String? ?? 'legacy-$index';
    return DictionaryEntry(
      id,
      word,
      translation,
      json['note'] as String? ?? '',
      updatedAt: json['updatedAt'],
      pos: json['pos'],
    );
  }

  Map<String, String> toJson() => {
    'id': id,
    'word': word,
    'translation': translation,
    'note': note,
    'updatedAt': ?updatedAt,
    'pos': ?pos,
  };

  Word toCard() {
    final en = alternatives(word);
    final ru = alternatives(translation);
    final known = en.isEmpty ? null : repository.matching(en.first, ru);
    // A personal translation keeps its wording and order, even after an asset update.
    final first = ru.firstOrNull;
    final pos = known?.senses
        .where(
          (sense) => sense.ru.any((value) => first != null && normalize(value) == normalize(first)),
        )
        .firstOrNull
        ?.pos;
    return Word(
      personalId: id,
      senses: this.pos == null ? null : [Sense(pos: this.pos!, ru: ru, primary: true)],
      en: en,
      ru: ru,
      pos: pos ?? '',
      ipa: known?.ipa,
      note: note.trim().isNotEmpty ? note.trim() : known?.note,
      ipaUS: known?.ipaUS,
      ruHint: known?.ruHint,
      ruForms: known?.ruForms ?? const [],
      examples: known?.examples ?? const [],
    );
  }

  List<String> get displayTranslations =>
      (pos != null ? alternatives(translation) : repository.translations.russian(toCard()))
          .take(5)
          .toList();

  bool containsWord(Word other) {
    final english = alternatives(word).map(normalize).toSet();
    return other.en.any((variant) => english.contains(normalize(variant))) &&
        alternatives(translation).any(
          (value) =>
              repository.translations.russian(other).map(normalize).contains(normalize(value)),
        );
  }

  bool matches(String query) =>
      normalize(word).contains(query) ||
      normalize(translation).contains(query) ||
      normalize(note).contains(query) ||
      displayTranslations.any((value) => normalize(value).contains(query));
}

const dictionaryKey = 'word_cards.dictionary.v1';

Future<List<DictionaryEntry>> readDictionary(SharedPreferencesAsync preferences) async {
  final saved = await preferences.getString(dictionaryKey);
  final data = saved == null ? [] : jsonDecode(saved) as List;
  return [
    for (final (index, item) in data.indexed)
      DictionaryEntry.fromJson(item as Map<String, dynamic>, index),
  ];
}
