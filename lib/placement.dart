import 'dart:math';

import 'course.dart' show Json;
import 'repository.dart' show levels;
import 'training.dart' show normalize;

/// Each level ends as soon as either the learner or the errors reach two.
class Placement {
  Placement(List<Json> bank, {Random? random}) {
    final rng = random ?? Random();
    final used = <String>{};
    for (final level in levels) {
      final pool = bank.where((q) => q['level'] == level).toList()..shuffle(rng);
      final batch = <Json>[];
      for (final question in pool) {
        final prompt = normalize(question['prompt'] as String);
        final choices = List<String>.from(question['options']);
        if (prompt.isEmpty ||
            choices.length != 4 ||
            choices.map(normalize).toSet().length != 4 ||
            !choices.contains(question['answer'])) {
          throw const FormatException('Проверьте банк теста');
        }
        if (batch.length < 3 && used.add(prompt)) batch.add(question);
      }
      if (batch.length < 3) throw FormatException('Недостаточно вопросов для $level');
      _batches.add(batch);
    }
  }

  final _batches = <List<Json>>[];
  int _stage = 0, _correct = 0, _wrong = 0;
  int _answered = 0;
  String _level = levels.first;
  int get index => _answered;
  String get level => _level;
  bool get done => _stage == levels.length;
  Json get current => _batches[_stage][_correct + _wrong];

  void submit(String? answer) {
    if (done) return;
    if (answer != null && answer == current['answer']) {
      _correct++;
    } else {
      _wrong++;
    }
    _answered++;
    if (_wrong == 2) {
      _stage = levels.length;
    } else if (_correct == 2) {
      _level = levels[_stage++];
      _wrong = _correct = 0;
    }
  }
}
