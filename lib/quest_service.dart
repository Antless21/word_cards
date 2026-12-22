import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'training.dart';

final quests = QuestService();
const questKey = 'word_cards.quests.v1';

enum QuestType { words, lesson, game, accuracy }

class Quest {
  final String id;
  final QuestType type;
  final int target, progress, rewardXp;
  const Quest(this.id, this.type, this.target, this.progress, this.rewardXp);
  bool get done => progress >= target;
}

class Achievement {
  final String id, title, description, metric;
  final int target;
  Achievement.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      title = j['title'],
      description = j['description'],
      metric = j['metric'],
      target = j['target'];
}

// Replay local calendar days. Frozen dates preserve a run without earning new freezes.
({int streak, int freezes}) streakState(Iterable<int> dates, int today) {
  final active = dates.where((d) => d <= today).toSet().toList()..sort();
  int streak = 0, freezes = 0;
  int? last;
  void bridge(int gap) {
    final spent = min(gap, freezes);
    freezes -= spent;
    if (gap > spent) streak = 0;
  }

  for (final date in active) {
    if (last != null) bridge(date - last - 1);
    streak++;
    if (streak % 7 == 0) freezes = min(2, freezes + 1);
    last = date;
  }
  if (last != null) bridge(max(0, today - last - 1));
  return (streak: streak, freezes: freezes);
}

class WeekSummary {
  final int start, sessions, right, total, learned;
  final int? best;
  const WeekSummary(this.start, this.sessions, this.right, this.total, this.learned, this.best);
  int get accuracy => total == 0 ? 0 : (100 * right / total).round();
}

typedef _Data = Map<String, dynamic>;

class QuestService extends ChangeNotifier {
  QuestService({DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final DateTime Function() clock;
  SharedPreferencesAsync get _prefs => SharedPreferencesAsync();
  final notices = StreamController<String>.broadcast();
  _Data _data = {};
  List<Achievement> rules = [];
  bool ready = false;
  int get day => _data['day'] ?? calendarDay(clock());
  int get xp => _data['xp'] ?? 0;
  Set<int> get days => Set<int>.from(_data['days'] ?? []);
  Set<String> get earned => Set<String>.from(_data['earned'] ?? []);
  _Data get _history => _data.putIfAbsent('history', () => <String, dynamic>{});
  _Data get _row => _history.putIfAbsent('$day', () => <String, dynamic>{});
  int _count(String name) => _row[name] ?? 0;
  static const bonus = 25;
  List<Quest> get today {
    if (!ready) return [];
    final types = QuestType.values.toList()..shuffle(Random(day));
    return [
      for (final t in types.take(3))
        Quest(
          '$day-${t.name}',
          t,
          switch (t) {
            QuestType.words => 5,
            QuestType.accuracy => 90,
            _ => 1,
          },
          _count(t.name),
          t == QuestType.lesson ? 20 : 10,
        ),
    ];
  }

  bool get complete => ready && today.every((q) => q.done);
  Future<void>? _tail;
  Future<void> _serial(Future<void> Function() action) {
    final job = _tail?.then((_) => action()) ?? action();
    _tail = job.catchError((Object e) {
      debugPrint('Quest storage: $e');
    });
    final current = _tail!;
    current.whenComplete(() {
      if (identical(current, _tail)) _tail = null;
    });
    return job;
  }

  Future<void> initialize({
    List<Achievement> achievements = const [],
    Set<int> pastDays = const {},
    Map<String, WordStats> cards = const {},
    int lessons = 0,
    int learned = 0,
  }) async {
    rules = achievements;
    final saved = await _prefs.getString(questKey);
    _data = saved == null
        ? {'days': pastDays.toList(), 'lesson': lessons, 'learned': learned}
        : jsonDecode(saved);
    if (saved == null) {
      for (final s in cards.values) {
        _data['right'] = (_data['right'] ?? 0) + s.correct;
        for (final entry in s.history.entries) {
          final _Data r = _history.putIfAbsent('${entry.key}', () => <String, dynamic>{});
          r['total'] = (r['total'] ?? 0) + entry.value.total;
          r['right'] = (r['right'] ?? 0) + entry.value.right;
          r['sessions'] = 1;
        }
      }
    }
    ready = true;
    await rollover();
  }

  Future<void> reset() => _serial(() async {
    _data = {'day': calendarDay(clock())};
    await _save();
  });
  Future<void> _save() async {
    await _prefs.setString(questKey, jsonEncode(_data));
    notifyListeners();
  }

  Future<void> rollover() => _serial(() async {
    _data['day'] = calendarDay(clock());
    _unlock([]);
    await _save();
  });
  int progressFor(Achievement rule) => earned.contains(rule.id)
      ? rule.target
      : min<int>(
          rule.target,
          rule.metric == 'streak' ? streakState(days, day).streak : _data[rule.metric] ?? 0,
        );

  void _unlock(List<String> messages) {
    final ids = earned;
    for (final rule in rules) {
      final value = progressFor(rule);
      if (value >= rule.target && ids.add(rule.id)) messages.add('Достижение «${rule.title}»');
    }
    _data['earned'] = ids.toList();
  }

  Future<void> answer(
    bool right, {
    String? word,
    bool learned = false,
    bool start = false,
    int? accuracy,
  }) => _event(right: right, word: word, learned: learned, start: start, accuracy: accuracy);
  Future<void> lesson() => _event(kind: 'lesson');
  Future<void> game() => _event(kind: 'game');
  Future<void> _event({
    String? kind,
    bool? right,
    String? word,
    bool learned = false,
    bool start = false,
    int? accuracy,
  }) {
    if (!ready) return Future.value();
    final date = calendarDay(clock());
    return _serial(() async {
      final old = jsonEncode(_data);
      try {
        _data['day'] = date;
        final before = today.where((q) => q.done).map((q) => q.id).toSet();
        _data['days'] = (days..add(day)).toList();
        void add(String key) {
          _row[key] = _count(key) + 1;
          _data[key] = (_data[key] ?? 0) + 1;
        }

        if (kind != null) add(kind);
        if (start || kind != null) add('sessions');
        if (right != null) {
          add('total');
          if (right) {
            add('right');
            if (word != null) {
              final ids = Set<String>.from(_row['correctIds'] ?? [])..add(word);
              _row['correctIds'] = ids.toList();
              _row['words'] = ids.length;
            }
          }
        }
        if (learned && word != null) {
          final ids = Set<String>.from(_row['learnedIds'] ?? []);
          if (ids.add(word)) add('learned');
          _row['learnedIds'] = ids.toList();
        }
        if (accuracy != null) _row['accuracy'] = max(_count('accuracy'), accuracy);
        final messages = <String>[];
        for (final q in today.where((q) => q.done && !before.contains(q.id))) {
          _data['xp'] = xp + q.rewardXp;
          messages.add('Квест выполнен · +${q.rewardXp} XP');
        }
        if (complete && before.length < 3) {
          _data['xp'] = xp + bonus;
          add('perfectDays');
          messages.add('Все квесты выполнены · +$bonus XP');
        }
        _unlock(messages);
        await _save();
        for (final m in messages) {
          notices.add(m);
        }
      } catch (_) {
        _data = jsonDecode(old);
        rethrow;
      }
    });
  }

  int get monday => calendarDay(clock()) - clock().weekday + 1;
  WeekSummary week([int offset = 0]) {
    final start = monday + offset * 7;
    int sessions = 0, right = 0, total = 0, peak = 0;
    int? best;
    final learned = <String>{};
    for (var d = start; d < start + 7; d++) {
      final _Data? r = _history['$d'];
      if (r == null) continue;
      int read(String k) => r[k] ?? 0;
      sessions += read('sessions');
      right += read('right');
      total += read('total');
      learned.addAll(List<String>.from(r['learnedIds'] ?? []));
      final activity = read('total') + read('sessions');
      if (activity > peak) {
        peak = activity;
        best = d - start;
      }
    }
    return WeekSummary(start, sessions, right, total, learned.length, best);
  }

  Future<bool> claimSunday() async {
    bool show = false;
    await _serial(() async {
      if (clock().weekday != DateTime.sunday || _data['sunday'] == monday) return;
      show = week().sessions > 0;
      _data['sunday'] = monday;
      await _save();
    });
    return show;
  }
}
