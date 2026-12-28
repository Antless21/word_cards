import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import 'course.dart';
import 'phrasal.dart';
import 'training.dart';

class FalseFriend {
  final String word, looksLike, realMeaning, falseMeaning, tip;
  final Example example;
  FalseFriend.fromJson(Json json)
    : word = json['word'],
      looksLike = json['looksLike'],
      realMeaning = json['realMeaning'],
      falseMeaning = json['falseMeaning'],
      example = Example.fromJson(json['example']),
      tip = json['tip'];
}

class Phrase {
  final String en, ru, level, topic;
  final Example example;
  Phrase.fromJson(Json json)
    : en = json['en'],
      ru = json['ru'],
      level = json['level'],
      topic = json['topic'],
      example = Example.fromJson(json['example']);

  Word toCard() => Word(
    id: 'phrase:${normalize(en)}',
    en: [en],
    ru: alternatives(ru),
    level: level,
    topics: [topic],
    examples: [example],
  );
}

class DialogueLine {
  final String speaker, en, ru;
  final Map<String, String> highlights;
  DialogueLine.fromJson(Json json)
    : speaker = json['speaker'],
      en = json['en'],
      ru = json['ru'],
      highlights = Map.unmodifiable(Map<String, String>.from(json['highlights']));
}

class Dialogue {
  final String id, title, level;
  final List<DialogueLine> lines;
  final List<DialogueQuestion> questions;
  Dialogue.fromJson(Json json)
    : id = json['id'],
      title = json['title'],
      level = json['level'],
      lines = List.unmodifiable((json['lines'] as List).cast<Json>().map(DialogueLine.fromJson)),
      questions = List.unmodifiable(
        (json['questions'] as List).cast<Json>().map(DialogueQuestion.fromJson),
      );
}

class PracticeRepository {
  final Future<String> Function(String) _read;
  PracticeRepository({Future<String> Function(String)? reader})
    : _read = reader ?? rootBundle.loadString;
  final _cache = <String, List<Json>>{};
  final _pending = <String, Future<List<Json>>>{};
  Future<List<Json>> _rows(String name) async {
    if (_cache[name] case final rows?) return rows;
    return _pending.putIfAbsent(name, () => _load(name));
  }

  Future<List<Json>> _load(String name) async {
    try {
      final raw = await _read('assets/$name.json');
      return _cache[name] = (jsonDecode(raw) as List).cast<Json>();
    } finally {
      _pending.remove(name);
    }
  }

  Future<List<FalseFriend>> falseFriends() async =>
      (await _rows('false_friends')).map(FalseFriend.fromJson).toList();
  Future<List<PhrasalVerb>> phrasalVerbs() async =>
      (await _rows('phrasal_verbs')).map(PhrasalVerb.fromJson).toList();
  Future<List<Phrase>> phrases() async => (await _rows('phrases')).map(Phrase.fromJson).toList();
  Future<List<Dialogue>> dialogues() async =>
      (await _rows('dialogues')).map(Dialogue.fromJson).toList();

  Future<List<TrapChoice>> traps({Random? random}) async {
    final friends = {for (final f in await falseFriends()) f.word: f};
    final rng = random ?? Random();
    final items = (await _rows('traps')).toList()..shuffle(rng);
    return [for (final item in items.take(10)) _trap(item, friends[item['word']]!, rng)];
  }

  TrapChoice _trap(Json item, FalseFriend f, Random rng) {
    final extras = (item['distractors'] as List).cast<String>();
    final String answer = item['answer'];
    return TrapChoice(
      sentence: item['sentence'],
      answer: answer,
      trap: f.word,
      options: [answer, f.word, extras[rng.nextInt(extras.length)]]..shuffle(rng),
      explain: '${f.word} — ${f.realMeaning}. ${f.tip}',
      detail:
          '${f.word} напоминает «${f.looksLike}». В примере ниже это «${f.realMeaning}».\n${f.tip}\n\n${f.example.en}\n${f.example.ru}',
    );
  }
}

final practiceContent = PracticeRepository();
