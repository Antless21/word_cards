import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'training.dart';
import 'quest_service.dart';
import 'word_store.dart';
import 'progress_engine.dart';

const statsKey = 'word_cards.stats.v1';
const xpPerStar = 10;
const progressKey = 'word_cards.learning.v1';

Future<Map<String, WordStats>> readStats() async =>
    decodeStats(await SharedPreferencesAsync().getString(statsKey));

String dayCount(int n) {
  final unit = switch (n % 100) {
    >= 11 && <= 14 => 'дней',
    _ => switch (n % 10) {
      1 => 'день',
      2 || 3 || 4 => 'дня',
      _ => 'дней',
    },
  };
  return '$n $unit';
}

class LearningProgress {
  final Map<String, int> stars;
  final int lessonXp, cardXp;
  final Set<int> _days;
  final int _today;

  LearningProgress._(this.stars, this.lessonXp, this.cardXp, this._days, this._today);

  int get totalXp => cardXp + lessonXp + quests.xp;
  Set<int> get activityDays => {..._days, ...quests.days};
  int get streak => streakState(activityDays, _today).streak;
  int get freezes => streakState(activityDays, _today).freezes;
  bool unlocked(String? previousId) => previousId == null || stars.containsKey(previousId);

  String _encode() => jsonEncode({'stars': stars, 'lessonXp': lessonXp, 'days': _days.toList()});
}

class LessonReward {
  const LessonReward(this.progress, this.stars, this.bonus);
  final LearningProgress progress;
  final int stars, bonus;
  int get earned => stars * xpPerStar + bonus;
}

class ProgressStore {
  ProgressStore({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  final _preferences = SharedPreferencesAsync();

  Future<LearningProgress> load({Map<String, WordStats>? cards}) async {
    final raw = await _preferences.getString(progressKey);
    final data = raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
    final stats = cards ?? await readStats();
    final dates = Set<int>.from(data['days'] ?? const []);
    int cardXp = 0;
    for (final item in stats.values) {
      cardXp += item.correct;
      dates.addAll(item.history.keys);
      if (item.lastPracticed case final time?) dates.add(calendarDay(time));
    }
    return LearningProgress._(
      Map<String, int>.unmodifiable(data['stars'] ?? const {}),
      data['lessonXp'] ?? 0,
      cardXp,
      dates,
      calendarDay(_clock()),
    );
  }

  // Preserve the practice date even if the same card is seen again tomorrow.
  int? _recorded;
  Future<void> recordPractice() async {
    final day = calendarDay(_clock());
    if (_recorded == day) return;
    final progress = await load();
    progress._days.add(day);
    await _preferences.setString(progressKey, progress._encode());
    _recorded = day;
  }

  Future<LessonReward> complete(String lessonId, int stars, {int reviewXp = 0}) async {
    RangeError.checkValueInInterval(stars, 1, 3, 'stars');
    final before = await load();
    before._days.add(before._today);
    final bonus = min(10, (before.streak - 1) * 2) + reviewXp;
    final best = max(stars, before.stars[lessonId] ?? 0);
    final after = LearningProgress._(
      Map.unmodifiable({...before.stars, lessonId: best}),
      before.lessonXp + stars * xpPerStar + bonus,
      before.cardXp,
      before._days,
      before._today,
    );
    // One write commits XP, activity and the best result together.
    await _preferences.setString(progressKey, after._encode());
    await quests.lesson();
    return LessonReward(after, stars, bonus);
  }
}

class ProfileStats {
  const ProfileStats({
    this.streak = 0,
    this.freezes = 0,
    this.xp = 0,
    this.learned = 0,
    this.learning = 0,
    this.accuracy = 0,
    this.lessons = 0,
    this.activity = const {},
  });

  final int freezes, streak, xp, learned, learning, accuracy, lessons;
  final Map<int, int> activity;

  static Future<ProfileStats> load({DateTime? now}) async {
    final date = now ?? DateTime.now();
    final today = calendarDay(date);
    final cards = await readStats();
    final progress = await ProgressStore(clock: () => date).load(cards: cards);
    final seen = <String>{};
    final progressWords = await WordStore.load();
    final learned = <String>{};
    final visits = <int, Set<String>>{};
    int right = 0, total = 0;

    for (final entry in cards.entries) {
      final word = entry.key.substring(entry.key.indexOf(':') + 1);
      final stats = entry.value;

      void visit(int day) {
        if (day >= today - 83 && day <= today) (visits[day] ??= {}).add(word);
      }

      if (stats.lastPracticed case final time?) visit(calendarDay(time));
      for (final day in stats.history.entries) {
        visit(day.key);
        if (day.key >= today - 6 && day.key <= today) {
          right += day.value.right;
          total += day.value.total;
        }
      }
    }
    for (final p in progressWords.values) {
      if (p.status != ProgressStatus.fresh) seen.add(p.wordId);
      if (p.status == ProgressStatus.learned) learned.add(p.wordId);
    }
    return ProfileStats(
      streak: progress.streak,
      freezes: progress.freezes,
      xp: progress.totalXp,
      learned: learned.length,
      learning: seen.difference(learned).length,
      accuracy: total == 0 ? 0 : (100 * right / total).round(),
      lessons: progress.stars.length,
      activity: visits.map((key, words) => MapEntry(key, words.length)),
    );
  }
}
