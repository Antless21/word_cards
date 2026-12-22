import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'training.dart';

const levels = ['A1', 'A2', 'B1'];
const personalTopicsKey = 'word_cards.topics.v1';

class Topic {
  const Topic(
    this.id,
    this.name,
    this.icon, {
    this.updatedAt,
    this.members = const {},
    this.subtopics = const [],
  });
  final String id, name, icon;
  final String? updatedAt;
  final Set<String> members;
  final List<Topic> subtopics;
  bool get custom => id.startsWith('custom_');
  factory Topic.fromJson(Map<String, dynamic> data) => Topic(
    data['id'] as String,
    data['name'] as String,
    data['icon'] as String,
    updatedAt: data["updatedAt"],
    subtopics: [for (final s in data["subtopics"] ?? []) Topic.fromJson(s)],
    members: Set.unmodifiable((data['members'] as List? ?? []).cast<String>()),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'members': members.toList(),
    if (updatedAt != null) 'updatedAt': updatedAt,
    if (subtopics.isNotEmpty) 'subtopics': [for (final s in subtopics) s.toJson()],
  };
}

Future<List<Topic>> readCustomTopics() async {
  final raw = await SharedPreferencesAsync().getString(personalTopicsKey);
  return [for (final item in jsonDecode(raw ?? '[]')) Topic.fromJson(item)];
}

class WordRepository {
  WordRepository({Future<String> Function(String)? reader})
    : _read = reader ?? rootBundle.loadString;
  final Future<String> Function(String) _read;
  Future<void>? _pending;
  List<Topic> _topics = const [];
  Map<String, Word> _index = const {};
  final _byEnglish = <String, List<Word>>{};

  bool get isLoaded => _index.isNotEmpty;

  Future<void> load() => _pending ??= _load().onError((Object error, StackTrace stack) {
    _pending = null;
    Error.throwWithStackTrace(error, stack);
  });

  Future<void> _load() async {
    final files = await Future.wait([
      _read('assets/topics.json'),
      for (final level in levels) _read('assets/words/${level.toLowerCase()}.json'),
    ]);
    final titles = [for (final entry in jsonDecode(files.first)) Topic.fromJson(entry)];
    final index = <String, Word>{};
    for (final file in files.skip(1)) {
      for (final entry in jsonDecode(file)) {
        final word = Word.fromJson(entry);
        if (index.containsKey(word.id)) throw FormatException('Повтор id ${word.id}');
        index[word.id] = word;
      }
    }
    _topics = List.unmodifiable(titles);
    _index = Map.unmodifiable(index);
    for (final word in index.values) {
      _byEnglish.putIfAbsent(normalize(word.en.first), () => []).add(word);
    }
  }

  List<Topic> topics() => _topics;
  Word? wordById(String id) => _index[id];
  List<Word> words({String? level, String? topic}) => [
    for (final w in _index.values)
      if ((level == null || level == 'Все' || w.level == level) &&
          (topic == null || w.topics.contains(topic)))
        w,
  ];
  Word? matching(String en, List<String> ru) {
    final options = _byEnglish[normalize(en)];
    if (options == null) return null;
    final values = ru.map(normalize).toSet();
    return options.where((w) => w.ru.any((t) => values.contains(normalize(t)))).firstOrNull;
  }
}

final repository = WordRepository();
