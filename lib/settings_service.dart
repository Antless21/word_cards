import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_store.dart';
import 'quest_service.dart';
import 'word_store.dart';
import 'learning_progress.dart';

final settings = SettingsService();

List<String> goalTopics(String? goal) => switch (goal) {
  'Путешествия' => ['travel', 'city', 'food_drinks', 'shopping'],
  'Работа' => ['work', 'study', 'city', 'travel'],
  'Учёба' => ['study', 'work', 'home', 'city'],
  'Для себя' => ['home', 'family', 'food_drinks', 'health'],
  _ => [],
};

List<T> prioritizeTopics<T>(Iterable<T> items, String Function(T) id, String? goal) {
  final priorities = goalTopics(goal);
  return [
    for (final topic in priorities) ...items.where((item) => id(item) == topic),
    ...items.where((item) => !priorities.contains(id(item))),
  ];
}

class SettingsService extends ChangeNotifier {
  static const key = 'word_cards.settings.v1';
  static const counts = [10, 15, 30, 50];

  Map<String, dynamic> _values = {};
  String? get goal => _values['goal'];
  bool get onboarded => goal != null;
  int get target => _values['target'] ?? 30;
  String get level => _values['level'] ?? 'A1';
  bool get reminders => _values['reminders'] == true;
  int get minutes => _values['minutes'] ?? 1080;
  bool get fromEnglish => _values['fromEnglish'] != false;
  bool get sound => _values['sound'] != false;
  bool get animations => _values['animations'] != false;
  bool get vibration => _values['vibration'] != false;
  bool get slow => _values['slow'] == true;
  String get accent => _values['accent'] == 'en-US' ? 'en-US' : 'en-GB';
  bool get autoSpeak => _values['autoSpeak'] == true;
  int get count => counts.contains(_values['count']) ? _values['count'] as int : 30;
  ThemeMode get theme =>
      ThemeMode.values.where((mode) => mode.name == _values['theme']).firstOrNull ?? ThemeMode.dark;

  Future<void> load() async {
    try {
      final raw = await SharedPreferencesAsync().getString(key);
      _values = raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
    } catch (error) {
      debugPrint('Settings read failed: ${error.runtimeType}');
      _values = {};
    }
    notifyListeners();
  }

  Future<void> update({
    String? goal,
    String? level,
    int? target,
    bool? reminders,
    int? minutes,
    bool? fromEnglish,
    int? count,
    bool? sound,
    bool? animations,
    bool? vibration,
    bool? autoSpeak,
    bool? slow,
    String? accent,
    ThemeMode? theme,
  }) async {
    if (count != null && !counts.contains(count)) throw ArgumentError.value(count);
    final next = {
      ..._values,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'goal': ?goal,
      'level': ?level,
      'target': ?target,
      'reminders': ?reminders,
      'minutes': ?minutes,
      'fromEnglish': ?fromEnglish,
      'count': ?count,
      'sound': ?sound,
      'animations': ?animations,
      'vibration': ?vibration,
      'autoSpeak': ?autoSpeak,
      'slow': ?slow,
      'accent': ?accent,
      'theme': ?theme?.name,
    };
    await SharedPreferencesAsync().setString(key, jsonEncode(next));
    _values = next;
    notifyListeners();
  }

  // Never clear personal words, custom topics or the preferences themselves.
  Future<void> resetProgress() => WordStore.serial(() async {
    if (quests.ready) await quests.reset();
    await SharedPreferencesAsync().clear(
      allowList: {statsKey, progressKey, wordProgressKey, ...GameStore.progressKeys},
    );
    if (level != 'A1') await update(level: "A1");
  });
}
