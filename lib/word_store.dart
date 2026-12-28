import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

import 'training.dart';
import 'repository.dart';
import 'dictionary.dart';
import 'progress_engine.dart';
import 'practice_content.dart';
import 'phrasal.dart';
import 'quest_service.dart';

const wordProgressKey = 'word_cards.progress.v2';

class WordStore {
  static Future<void>? _tail;
  static Future<T> serial<T>(Future<T> Function() task) {
    final job = _tail?.then((_) => task()) ?? task();
    _tail = job.then<void>(
      (_) {},
      onError: (Object e) {
        debugPrint('Word progress: $e');
      },
    );
    final current = _tail!;
    current.whenComplete(() {
      if (_tail == current) _tail = null;
    });
    return job;
  }

  static Future<Map<String, WordProgress>> _read() async {
    final prefs = SharedPreferencesAsync();
    final raw = await prefs.getString(wordProgressKey);
    if (raw != null) {
      return (jsonDecode(raw) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, WordProgress.fromJson(v)),
      );
    }
    final stats = decodeStats(await prefs.getString('word_cards.stats.v1'));
    final result = <String, WordProgress>{};
    final ids = {for (final w in repository.words()) w.statsKey(true).substring(6): w.id};
    final groups = <String, List<WordStats>>{};
    for (final e in stats.entries) {
      final key = e.key.substring(e.key.indexOf(':') + 1);
      final id = ids[key] ?? (key.startsWith('base:') ? key.substring(5) : key);
      (groups[id] ??= []).add(e.value);
    }
    for (final e in groups.entries) {
      int right = 0, wrong = 0;
      DateTime? last;
      final dated = <DateTime>[];
      for (final s in e.value) {
        right += s.correct;
        wrong += s.errors;
        if (s.lastPracticed case final t?) {
          if (last == null || t.isAfter(last)) last = t;
        }
        for (final d in s.history.entries) {
          final day = DateTime.fromMillisecondsSinceEpoch(
            d.key * Duration.millisecondsPerDay,
            isUtc: true,
          );
          dated.addAll(
            List.filled(
              d.value.total - d.value.right,
              DateTime(day.year, day.month, day.day).toUtc(),
            ),
          );
        }
      }
      result[e.key] = ProgressEngine.migrate(e.key, right, wrong, last, dated);
    }
    if (repository.isLoaded) await prefs.setString(wordProgressKey, jsonEncode(result));
    return result;
  }

  static Future<void> place(Set<String> earlier) => serial(() async {
    final data = await _read();
    final now = DateTime.now().toUtc();
    int index = 0;
    for (final w in repository.words().where((w) => earlier.contains(w.level))) {
      final p = data[w.id] ?? WordProgress(w.id);
      if (p.status == ProgressStatus.learned || p.status == ProgressStatus.review) continue;
      data[w.id] = WordProgress(
        w.id,
        status: ProgressStatus.review,
        correctStreak: 2,
        correct: p.correct,
        mistakes: p.mistakes,
        errors: p.errors,
        lastReviewAt: p.lastReviewAt,
        nextReviewAt: now.add(Duration(days: index++ ~/ 20)),
      );
    }
    await SharedPreferencesAsync().setString(wordProgressKey, jsonEncode(data));
  });
  static Future<Map<String, WordProgress>> load() => serial(_read);
  static Future<WordProgress> record(Word word, [bool? right, bool start = false, int? accuracy]) =>
      serial(() async {
        final data = await _read();
        final id = word.reference.isEmpty ? word.en.first : word.reference;
        final p = data[id] ?? WordProgress(id);
        final now = DateTime.now().toUtc();
        final next = right == null
            ? ProgressEngine.show(p, now)
            : ProgressEngine.answer(p, right, now);
        if (next != p) {
          data[id] = next;
          await SharedPreferencesAsync().setString(wordProgressKey, jsonEncode(data));
        }
        if (right != null) {
          await quests.answer(
            right,
            word: id,
            start: start,
            accuracy: accuracy,
            learned: p.status != ProgressStatus.learned && next.status == ProgressStatus.learned,
          );
        }
        return next;
      });
  static Future<void> daily(String target, String translation, bool right) async {
    for (final e in await readDictionary(SharedPreferencesAsync())) {
      final w = e.toCard();
      if (w.en.any((s) => normalize(s) == normalize(target)) && w.ru.join(', ') == translation) {
        await record(w, right);
        return;
      }
    }
  }

  static Future<List<(Word, WordProgress)>> weak() async {
    final data = await load();
    final now = DateTime.now();
    final all = [
      ...repository.words(),
      if (data.values.any((p) => p.wordId.startsWith('pv:') && p.recent(now) > 0))
        for (final verb in await practiceContent.phrasalVerbs())
          if (verb.id.startsWith('pv:')) PhrasalCard(verb, VerbMode.translate),
      for (final e in await readDictionary(SharedPreferencesAsync())) e.toCard(),
    ];
    final rows = [
      for (final w in all)
        if (data[w.reference] case final p? when p.recent(now) > 0) (w, p),
    ];
    rows.sort((a, b) => b.$2.recent(now).compareTo(a.$2.recent(now)));
    return rows.take(20).toList();
  }
}
