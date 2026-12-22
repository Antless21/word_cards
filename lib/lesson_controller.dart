import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'course.dart';
import 'training.dart' show normalize, compareAnswer, AnswerKind;

class ExerciseResult {
  const ExerciseResult({
    required this.exercise,
    required this.correct,
    required this.isRetry,
    this.selectedTrap = false,
    this.almost = false,
  });
  final Exercise exercise;
  final bool correct, isRetry, almost, selectedTrap;
  Object get expected =>
      exercise is BuildSentence ? (exercise as BuildSentence).answers.join(" / ") : exercise.answer;
  String? get explanation => selectedTrap ? (exercise as TrapChoice).detail : exercise.explain;
}

class LessonController extends ChangeNotifier {
  final bool repeatMistakes;
  LessonController(this.lesson, {this.repeatMistakes = true}) : _queue = Queue.of(lesson.exercises);
  final Lesson lesson;
  final Queue<Exercise> _queue;
  final List<Exercise> _mistakes = [];
  int _errors = 0;
  int reviewXp = 0;
  final given = <Exercise, Object>{};
  int get percent => 100 * (total - errors) ~/ total;
  bool _reviewing = false;
  ExerciseResult? _result;

  int _skipped = 0;
  int get total => reviewing ? _mistakes.length : lesson.exercises.length - _skipped;
  void skipUnavailableAudio() {
    if (current is! Listening || result != null) return;
    if (!_reviewing) _skipped += _queue.whereType<Listening>().length;
    _queue.removeWhere((e) => e is Listening);
    _mistakes.removeWhere((e) => e is Listening);
    if (_queue.isEmpty && !_reviewing && !lesson.exam) {
      _reviewing = true;
      _queue.addAll(_mistakes);
    }
    notifyListeners();
  }

  int get position => finished ? total : total - _queue.length + 1;
  double get progress => finished ? 1 : (position - (_result == null ? 1 : 0)) / total;

  Exercise? get current => _queue.firstOrNull;
  ExerciseResult? get result => _result;
  int get errors => _errors;
  bool get finished => _queue.isEmpty;
  bool get reviewing => _reviewing && !finished;
  List<Exercise> get mistakes => UnmodifiableListView(_mistakes);
  List<Exercise> get queue => List.unmodifiable(_queue);

  // The result stays visible until next(). Double taps never score twice.
  ExerciseResult submit(Object answer) {
    if (_result case final previous?) return previous;
    final exercise = current;
    if (exercise == null) throw StateError('Урок завершён');
    final typedMatch = (exercise is ClozeTyped || exercise is ListenType) && answer is String
        ? compareAnswer(answer, [exercise.answer as String]).kind
        : AnswerKind.wrong;
    final correct = switch (exercise) {
      MatchPairs(:final pairs) => _matchPairs(answer, pairs),
      ChoiceExercise(answer: final solution) =>
        answer is String && normalize(answer) == normalize(solution),
      BuildSentence() => answer is String && exercise.accepts(answer),
      ClozeTyped() || ListenType() => typedMatch != AnswerKind.wrong,
    };
    given[exercise] = answer;
    if (lesson.reviews.contains(exercise)) {
      if (correct) reviewXp++;
    } else if (!correct) {
      _errors++;
      if (!_reviewing) _mistakes.add(exercise);
    }
    final result = ExerciseResult(
      exercise: exercise,
      selectedTrap: exercise is TrapChoice && exercise.trap == answer,
      correct: correct,
      isRetry: _reviewing,
      almost: typedMatch == AnswerKind.almost,
    );
    _result = result;
    notifyListeners();
    return result;
  }

  void next() {
    if (_result == null) return;
    _result = null;
    _queue.removeFirst();
    if (repeatMistakes && !lesson.exam && _queue.isEmpty && !_reviewing && _mistakes.isNotEmpty) {
      _reviewing = true;
      _queue.addAll(_mistakes);
    }
    notifyListeners();
  }

  int stars() => switch (_errors) {
    0 => 3,
    <= 2 => 2,
    _ => 1,
  };

  static bool _matchPairs(Object answer, Map<String, String> pairs) {
    if (answer is! Map || answer.length != pairs.length) return false;
    final given = <String, String>{};
    for (final entry in answer.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || value is! String) return false;
      given[normalize(key)] = normalize(value);
    }
    return pairs.entries.every((e) => given[normalize(e.key)] == normalize(e.value));
  }
}
