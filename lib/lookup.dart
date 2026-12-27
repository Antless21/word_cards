import 'dart:convert';

import 'package:flutter/services.dart';

import 'training.dart';

typedef SearchHit = ({String en, String ru});

/// Reads one article bucket or one initial-letter index at a time.
/// The asset bundle's own unbounded string cache must not retain old buckets.
class LookupRepository {
  LookupRepository({Future<String> Function(String)? reader})
    : _read =
          reader ??
          ((path) async {
            final bytes = await rootBundle.load(path);
            return utf8.decode(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
          });

  final Future<String> Function(String) _read;
  final _cache = <String, Map<String, dynamic>>{};
  final _loading = <String, Future<Map<String, dynamic>>>{};

  Future<Map<String, dynamic>> _file(String name) async {
    final hit = _cache.remove(name);
    if (hit != null) return _cache[name] = hit;
    return _loading.putIfAbsent(name, () => _load(name));
  }

  Future<Map<String, dynamic>> _load(String name) async {
    try {
      final text = await _read('assets/lookup/$name.json');
      final values = jsonDecode(text) as Map<String, dynamic>;
      if (_cache.length >= 6) _cache.remove(_cache.keys.first);
      return _cache[name] = values;
    } finally {
      _loading.remove(name);
    }
  }

  Future<List<Sense>> article(String en) async {
    final key = normalize(en);
    final bucket = key.runes.fold<int>(0, (n, c) => (n * 31 + c) % 128);
    final shard = await _file('a$bucket');
    return [
      for (final fields in shard[key] ?? const [])
        Sense(
          pos: fields[0],
          ru: List<String>.from(fields[1]),
          enSynonyms: List<String>.from(fields[2]),
        ),
    ];
  }

  Future<Map<String, dynamic>> _index(String query) async {
    if (!RegExp(r'^[a-zа-щэ-я]').hasMatch(query)) return const {};
    return _file('i${query.runes.first}');
  }

  Future<List<SearchHit>> search(String input) async {
    final q = normalize(input);
    final index = await _index(q);
    final hits = <String, SearchHit>{};
    void add(String key) {
      final item = index[key];
      if (item is List) {
        hits[item[0]] = (en: item[0] as String, ru: item[1] as String);
      } else if (item is Map) {
        for (final en in (item['words'] as Map).keys.cast<String>()) {
          hits.putIfAbsent(en, () => (en: en, ru: item['ru'] as String));
        }
      }
    }

    add(q);
    for (final key in index.keys) {
      if (key != q && key.startsWith(q)) add(key);
    }
    return hits.values.toList();
  }

  Future<ExtraAnswers> forCard(Prompt prompt) async {
    if (!prompt.word.hasArticle) return const ExtraAnswers();
    final senses = await article(prompt.word.en.first);
    final reverse = <String>[];
    if (!prompt.fromEnglish) {
      final key = normalize(prompt.sense.ru.first);
      final matches = (await _index(key))[key]?['words'] as Map?;
      if (matches != null) {
        for (final entry in matches.entries) {
          if ((entry.value as List).contains(prompt.sense.pos)) reverse.add(entry.key as String);
        }
      }
    }
    return ExtraAnswers(senses: senses, reverse: reverse);
  }
}

final lookup = LookupRepository();
