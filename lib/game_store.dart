import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'course.dart';
import 'word_store.dart';
import 'progress_engine.dart';
import 'course_repository.dart';
import 'dictionary.dart';
import 'game_logic.dart';
import 'learning_progress.dart';
import 'repository.dart';
import 'training.dart';

class GameWords {
  const GameWords(this.learned, this.basic);
  final List<Word> learned, basic;

  static final _course = CourseRepository();

  static Future<GameWords> load({bool audio = false}) async {
    if (!repository.isLoaded) await repository.load();
    final stats = await readStats();
    final progress = await ProgressStore().load(cards: stats);
    final units = progress.stars.isEmpty ? const <Unit>[] : (await _course.load()).units;
    final completed = {
      for (final unit in units)
        for (final lesson in unit.lessons)
          if (progress.unlocked(lesson.id)) ...lesson.introWords,
    };
    final personal = await readDictionary(SharedPreferencesAsync());
    if (audio) {
      final progress = await WordStore.load();
      final seen = <String>{}, sounds = <String>{};
      final study = <Word>[];
      for (final w in [...repository.words(), for (final item in personal) item.toCard()]) {
        if (!completed.contains(w.id) &&
            (progress[w.reference]?.status ?? ProgressStatus.fresh) == ProgressStatus.fresh) {
          continue;
        }
        final name = normalize(w.en.first);
        if (!seen.add(name) || name.isEmpty) continue;
        if (w.ipa != null && !sounds.add(w.ipa!)) continue;
        study.add(w);
      }
      return GameWords(study, []);
    }
    return GameWords(
      learnedWords(
        [...repository.words(), for (final entry in personal) entry.toCard()],
        stats,
        completed,
      ),
      repository.words(level: 'A1'),
    );
  }
}

class GameRecords {
  const GameRecords({this.audio, this.score, this.moves, this.milliseconds});
  final int? audio, score, moves, milliseconds;
}

class GameStore {
  GameStore({DateTime Function()? clock}) : now = clock ?? DateTime.now;
  final DateTime Function() now;
  final _prefs = SharedPreferencesAsync();
  static const _audioKey = 'word_cards.games.audio.v1';
  static const _scoreKey = 'word_cards.games.quick.v1';
  static const _pairsKey = 'word_cards.games.pairs.v1';
  static const _dailyKey = 'word_cards.games.daily.v1';

  static const progressKeys = {_audioKey, _scoreKey, _pairsKey, _dailyKey};

  Future<GameRecords> records() async {
    final score = await _prefs.getInt(_scoreKey);
    final pairs = jsonDecode(await _prefs.getString(_pairsKey) ?? '{}');
    return GameRecords(
      audio: await _prefs.getInt(_audioKey),
      score: score,
      moves: pairs['moves'],
      milliseconds: pairs['ms'],
    );
  }

  Future<int> saveQuick(int score) => _saveScore(_scoreKey, score);
  Future<int> saveAudio(int score) => _saveScore(_audioKey, score);
  Future<int> _saveScore(String key, int score) async {
    final previous = await _prefs.getInt(key);
    if (previous != null && previous >= score) return previous;
    await _prefs.setInt(key, score);
    return score;
  }

  Future<GameRecords> savePairs(int moves, int milliseconds) async {
    final best = await records();
    final result = GameRecords(
      score: best.score,
      audio: best.audio,
      moves: min(moves, best.moves ?? moves),
      milliseconds: min(milliseconds, best.milliseconds ?? milliseconds),
    );
    await _prefs.setString(
      _pairsKey,
      jsonEncode({'moves': result.moves, 'ms': result.milliseconds}),
    );
    return result;
  }

  Future<DailyPuzzle?> today({bool create = false}) async {
    final day = gameDay(now());
    final raw = await _prefs.getString(_dailyKey);
    if (raw != null) {
      final saved = DailyPuzzle.fromJson(jsonDecode(raw));
      if (saved.day == day) return saved;
    }
    if (!create) return null;
    final entries = await readDictionary(_prefs);
    final puzzle = DailyPuzzle.choose(day, entries.map((e) => e.toCard()));
    if (puzzle != null) await savePuzzle(puzzle);
    return puzzle;
  }

  Future<void> savePuzzle(DailyPuzzle puzzle) async {
    if (puzzle.day != gameDay(now())) return;
    await _prefs.setString(_dailyKey, jsonEncode(puzzle));
  }
}
