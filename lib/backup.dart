import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'dictionary.dart';
import 'game_logic.dart';
import 'game_store.dart';
import 'learning_progress.dart';
import 'progress_engine.dart';
import 'quest_service.dart';
import 'repository.dart';
import 'settings_service.dart';
import 'training.dart';
import 'word_store.dart';

typedef _Map = Map<String, dynamic>;
const reportKey = 'word_cards.reports.v1';
const _journal = 'word_cards.import.pending';
const _keys = {
  dictionaryKey,
  personalTopicsKey,
  statsKey,
  progressKey,
  wordProgressKey,
  questKey,
  SettingsService.key,
  reportKey,
  ...GameStore.progressKeys,
};

class UserBackup {
  UserBackup._(this.data, this.date);
  final Map<String, dynamic> data;
  final DateTime date;
  static const format = 'word_cards';
  static const version = 1;
  static const maxBytes = 20 * 1024 * 1024;

  static Future<UserBackup> capture() => WordStore.serial(() async {
    final values = await SharedPreferencesAsync().getAll(allowList: _keys);
    return UserBackup._({
      for (final e in values.entries)
        e.key: e.value is String ? jsonDecode(e.value as String) : e.value,
    }, DateTime.now().toUtc());
  });

  String encode() => jsonEncode({
    'format': format,
    'version': version,
    'createdAt': date.toIso8601String(),
    'data': data,
  });

  static UserBackup parse(String text) {
    try {
      final _Map doc = jsonDecode(text);
      if (doc['format'] != format) {
        throw const FormatException('Это не копия приложения «Английские карточки».');
      }
      if (doc['version'] != version) {
        throw const FormatException('Версия резервной копии не поддерживается.');
      }
      final _Map values = doc['data'];
      if (values.isEmpty || !values.keys.every(_keys.contains)) {
        throw const FormatException('Неизвестный состав данных.');
      }
      _validate(values);
      return UserBackup._(values, DateTime.parse(doc['createdAt']));
    } on FormatException catch (e) {
      if (e.message.startsWith('Это не') || e.message.startsWith('Версия')) rethrow;
      throw const FormatException('Файл повреждён или имеет неверный формат.');
    } catch (_) {
      throw const FormatException('Не удалось прочитать данные резервной копии.');
    }
  }

  static void _validate(_Map d) {
    void require(bool valid) {
      if (!valid) throw const FormatException();
    }

    void number(dynamic value) => require(value is int && value >= 0);
    for (final e in d.entries) {
      require(e.value != null);
      if (e.key == dictionaryKey || e.key == personalTopicsKey || e.key == reportKey) {
        final ids = <String>{};
        for (final _Map item in e.value as List) {
          require(item['id'] is String && item['id'].isNotEmpty && ids.add(item['id']));
          if (item['updatedAt'] != null) DateTime.parse(item['updatedAt']);
          if (e.key == dictionaryKey) {
            final w = DictionaryEntry.fromJson(item, 0);
            require(alternatives(w.word).isNotEmpty && alternatives(w.translation).isNotEmpty);
          } else if (e.key == personalTopicsKey) {
            require(Topic.fromJson(item).custom);
          } else {
            for (final k in ['reason', 'comment', 'createdAt', 'item']) {
              require(item[k] is String);
            }
          }
        }
      } else if (GameStore.progressKeys.contains(e.key)) {
        if (e.key.contains('.pairs.')) {
          number(e.value['moves']);
          number(e.value['ms']);
        } else if (e.key.contains('.daily.')) {
          final game = DailyPuzzle.fromJson(e.value);
          require(
            RegExp(r'^[A-Z]+$').hasMatch(game.target) &&
                game.guesses.length <= 6 &&
                game.guesses.every(
                  (s) => s.length == game.target.length && RegExp(r'^[A-Z]+$').hasMatch(s),
                ),
          );
        } else {
          number(e.value);
        }
      } else {
        require(e.value is _Map);
      }
    }
    final _Map config = d[SettingsService.key] ?? {};
    for (final k in [
      'sound',
      'animations',
      'vibration',
      'reminders',
      'autoSpeak',
      'slow',
      'fromEnglish',
    ]) {
      require(!config.containsKey(k) || config[k] is bool);
    }
    require(config['goal'] == null || config['goal'] is String);
    require(levels.contains(config['level'] ?? 'A1'));
    require(
      SettingsService.counts.contains(config['count'] ?? 30) && (config['count'] ?? 30) is int,
    );
    require(
      (config['minutes'] ?? 0) is int &&
          (config['minutes'] ?? 0) >= 0 &&
          (config['minutes'] ?? 0) < 1440,
    );
    require(
      (config['target'] ?? 10) is int &&
          (config['target'] ?? 10) > 0 &&
          (config['target'] ?? 10) <= 1000,
    );
    require(['dark', 'light', 'system'].contains(config['theme'] ?? 'dark'));
    require(['en-US', 'en-GB'].contains(config['accent'] ?? 'en-GB'));
    if (config['updatedAt'] != null) DateTime.parse(config['updatedAt']);
    for (final e in (d[wordProgressKey] as _Map? ?? {}).entries) {
      final p = WordProgress.fromJson(e.value);
      require(e.key == p.wordId);
      number(p.correct);
      number(p.mistakes);
      number(p.correctStreak);
    }
    for (final e in (d[statsKey] as _Map? ?? {}).entries) {
      final s = WordStats.fromJson(e.value);
      number(s.correct);
      number(s.errors);
      for (final r in s.history.values) {
        number(r.right);
        require(r.total >= r.right);
      }
    }
    final _Map path = d[progressKey] ?? {};
    for (final n in (path['stars'] as _Map? ?? {}).values) {
      number(n);
      require(n <= 3);
    }
    number(path['lessonXp'] ?? 0);
    final _Map q = d[questKey] ?? {};
    for (final m in [path, q]) {
      List<int>.from(m['days'] ?? []);
    }
    List<String>.from(q['earned'] ?? []);
    for (final k in (q['history'] as _Map? ?? {}).keys) {
      int.parse(k);
    }
    for (final _Map row in [q, ...(q['history'] as _Map? ?? {}).values]) {
      for (final k in [
        'day',
        'sunday',
        'xp',
        'total',
        'words',
        'right',
        'sessions',
        'accuracy',
        'lesson',
        'learned',
        'game',
        'perfectDays',
      ]) {
        if (row.containsKey(k)) number(row[k]);
      }
      for (final k in ['correctIds', 'learnedIds']) {
        List<String>.from(row[k] ?? []);
      }
    }
  }

  int get count => (data[dictionaryKey] as List? ?? []).length;
  int get words => (data[wordProgressKey] as _Map? ?? {}).length;
  int get xp =>
      (data[progressKey]?['lessonXp'] as int? ?? 0) +
      (data[questKey]?['xp'] as int? ?? 0) +
      (data[statsKey] as _Map? ?? {}).values.fold<int>(0, (n, v) => n + (v['correct'] as int));
  int get streak => streakState({
    ...List<int>.from(data[progressKey]?['days'] ?? []),
    ...List<int>.from(data[questKey]?['days'] ?? []),
    for (final v in (data[statsKey] as _Map? ?? {}).values) ...WordStats.fromJson(v).history.keys,
  }, calendarDay(DateTime.now())).streak;

  // Preserve totals shared by the same two snapshots without counting them twice.
  UserBackup merge(UserBackup incoming) {
    final merged = <String, dynamic>{...data};
    _Map newer(_Map a, _Map b, String field) {
      final x = DateTime.tryParse(a[field] ?? ''), y = DateTime.tryParse(b[field] ?? '');
      return y != null && (x == null || y.isAfter(x)) ? b : a;
    }

    List union(dynamic a, dynamic b) => {...?a as List?, ...?b as List?}.toList();
    _Map maxima(_Map a, _Map b) {
      final out = {...a, ...b};
      for (final key in a.keys.where(b.containsKey)) {
        if (a[key] is int && b[key] is int) out[key] = max<int>(a[key], b[key]);
        if (a[key] is List && b[key] is List) out[key] = union(a[key], b[key]);
      }
      return out;
    }

    for (final e in incoming.data.entries) {
      final k = e.key, a = data[k], b = e.value;
      if (a == null) {
        merged[k] = b;
        continue;
      }
      if (a is List) {
        final items = <String, _Map>{for (final row in a) row['id']: row};
        for (final _Map row in b) {
          final old = items[row['id']];
          items[row['id']] = old == null ? row : newer(old, row, 'updatedAt');
        }
        merged[k] = items.values.toList();
      } else if (a is int) {
        merged[k] = max<int>(a, b);
      } else if (k == wordProgressKey || k == statsKey) {
        final m = Map<String, dynamic>.from(a);
        for (final item in (b as _Map).entries) {
          final old = m[item.key];
          m[item.key] = old == null
              ? item.value
              : newer(old, item.value, k == statsKey ? 'lastPracticed' : 'lastReviewAt');
        }
        merged[k] = m;
      } else if (k == progressKey) {
        merged[k] = {...maxima(a, b), 'stars': maxima(a['stars'] ?? {}, b['stars'] ?? {})};
      } else if (k == questKey) {
        final _Map h = {...?a['history'] as _Map?};
        for (final item in (b['history'] as _Map? ?? {}).entries) {
          h[item.key] = maxima(h[item.key] ?? {}, item.value);
        }
        merged[k] = {...maxima(a, b), 'history': h};
      } else if (k == SettingsService.key) {
        merged[k] = newer(a, b, 'updatedAt');
      } else if (k.contains('.pairs.')) {
        merged[k] = {
          for (final key in ['moves', 'ms']) key: min<int>(a[key], b[key]),
        };
      } else if (k.contains('.daily.')) {
        if (b['day'] > a['day'] ||
            b['day'] == a['day'] && b['guesses'].length > a['guesses'].length) {
          merged[k] = b;
        }
      }
    }
    return UserBackup._(merged, DateTime.now().toUtc());
  }

  static Future<void> _write(SharedPreferencesAsync prefs, _Map raw) async {
    for (final key in _keys) {
      final value = raw[key];
      if (value == null) {
        await prefs.remove(key);
      } else if (value is int) {
        await prefs.setInt(key, value);
      } else {
        await prefs.setString(key, value as String);
      }
    }
  }

  static Future<void> recover() async {
    final prefs = SharedPreferencesAsync();
    final pending = await prefs.getString(_journal);
    if (pending == null) return;
    await _write(prefs, jsonDecode(pending));
    await prefs.remove(_journal);
  }

  Future<void> restore() => WordStore.serial(() async {
    _validate(data);
    final prefs = SharedPreferencesAsync();
    final old = await prefs.getAll(allowList: _keys);
    await prefs.setString(_journal, jsonEncode(old));
    try {
      await _write(prefs, {
        for (final e in data.entries) e.key: e.value is int ? e.value : jsonEncode(e.value),
      });
      await prefs.remove(_journal);
    } catch (_) {
      await recover();
      rethrow;
    }
  });
}
