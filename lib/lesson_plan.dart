import 'dart:math';

import 'course.dart';
import 'training.dart';
import 'progress_engine.dart';
import 'repository.dart';

Word? exerciseWord(Exercise e) {
  final en = switch (e) {
    ListenChoose(:final audio) || ListenType(:final audio) => audio,
    ChooseTranslation(:final word) || ContextMeaning(:final word) => word,
    TrapChoice() ||
    DialogueQuestion() ||
    MatchPairs() ||
    ChooseForm() ||
    BuildSentence() ||
    FixMistake() => null,
    _ => e.answer as String,
  };
  if (en == null) return null;
  return repository.matching(en, [e.answer.toString()]) ??
      repository.words().where((w) => w.en.contains(en)).firstOrNull;
}

ChooseTranslation translation(Word w, Random random) {
  final pool = repository.words(level: 'A1')..shuffle(random);
  final options = {w.ru.first};
  for (final other in pool) {
    if (!other.en.any(w.en.contains) && !other.ru.any(w.ru.contains)) options.add(other.ru.first);
    if (options.length == 4) break;
  }
  return ChooseTranslation(
    word: w.en.first,
    answer: w.ru.first,
    options: options.toList()..shuffle(random),
  );
}

Lesson mixReviews(
  Lesson lesson,
  Iterable<Lesson> earlier,
  Map<String, WordProgress> data,
  DateTime now, {
  Random? random,
}) {
  final rng = random ?? Random();
  final ids = {for (final l in earlier) ...l.introWords}..removeAll(lesson.introWords);
  final due = ids.where((id) => data[id]?.nextReviewAt?.isAfter(now) == false).toList()
    ..sort((a, b) => data[a]!.nextReviewAt!.compareTo(data[b]!.nextReviewAt!));
  if (due.isEmpty) return lesson;
  final tasks = lesson.exercises.toList();
  final added = <Exercise>{};
  for (final w in due.map(repository.wordById).whereType<Word>().take(4)) {
    final task = translation(w, rng);
    added.add(task);
    tasks.insert(rng.nextInt(tasks.length + 1), task);
  }
  return Lesson(
    id: lesson.id,
    title: lesson.title,
    unit: lesson.unit,
    introWords: lesson.introWords,
    explanation: lesson.explanation,
    level: lesson.level,
    exercises: tasks,
    reviews: added,
  );
}

Lesson withListening(Lesson lesson, bool enabled) {
  if (lesson.exam) return lesson;
  final tasks = lesson.exercises.where((e) => enabled || e is! Listening).toList();
  if (enabled) {
    for (final e in lesson.listening.indexed) {
      tasks.insert(
        (e.$1 + 1) * lesson.exercises.length ~/ (lesson.listening.length + 1) + e.$1,
        e.$2,
      );
    }
  }
  return Lesson(
    id: lesson.id,
    unit: lesson.unit,
    title: lesson.title,
    introWords: lesson.introWords,
    level: lesson.level,
    explanation: lesson.explanation,
    exercises: tasks,
    reviews: lesson.reviews,
  );
}

String prompt(Exercise e) => switch (e) {
  ListenChoose(:final audio) || ListenType(:final audio) => audio,
  ChooseTranslation(:final word) => word,
  BuildSentence(:final ru) => ru,
  TrapChoice(:final sentence) ||
  DialogueQuestion(:final sentence) ||
  ChooseForm(:final sentence) ||
  FixMistake(:final sentence) ||
  ContextMeaning(:final sentence) ||
  ClozeTyped(:final sentence) ||
  ClozeChoice(:final sentence) => sentence,
  MatchPairs() => '',
};

Lesson buildExam(Lesson exam, List<Lesson> sequence, {Random? random}) {
  final rng = random ?? Random();
  final pool = <String, (Exercise, String)>{};
  for (final l in sequence.where((l) => exam.sourceLessons.contains(l.id))) {
    void add(Exercise e) => pool.putIfAbsent(normalize(prompt(e)), () => (e, l.title));
    for (final e in l.exercises.where((e) => e is! MatchPairs && e is! Listening)) {
      add(e);
    }
    for (final w in l.introWords.map(repository.wordById).whereType<Word>()) {
      add(translation(w, rng));
    }
  }
  if (pool.length < exam.questionCount) throw StateError('Недостаточно вопросов');
  final items = pool.values.toList()..shuffle(rng);
  final origins = {for (final (e, title) in items.take(exam.questionCount)) e: title};
  return Lesson(
    id: exam.id,
    title: exam.title,
    unit: exam.unit,
    introWords: [],
    exercises: origins.keys.toList(),
    origins: origins,
    sourceLessons: exam.sourceLessons,
    questionCount: exam.questionCount,
    passPercent: exam.passPercent,
  );
}
