enum ProgressStatus {
  fresh('new', 'Новое'),
  learning('learning', 'Учу'),
  review('review', 'Повторяю'),
  learned('learned', 'Выучено');

  const ProgressStatus(this.code, this.label);
  final String code, label;
}

class WordProgress {
  const WordProgress(
    this.wordId, {
    this.status = ProgressStatus.fresh,
    this.correctStreak = 0,
    this.correct = 0,
    this.mistakes = 0,
    this.lastReviewAt,
    this.nextReviewAt,
    this.errors = const [],
  });
  final String wordId;
  final ProgressStatus status;
  final int correctStreak, correct, mistakes;
  final DateTime? lastReviewAt, nextReviewAt;
  final List<DateTime> errors;
  int recent(DateTime now) =>
      errors.where((d) => !d.isAfter(now) && now.difference(d).inDays < 30).length;
  Map<String, dynamic> toJson() => {
    'wordId': wordId,
    'status': status.code,
    'correctStreak': correctStreak,
    'correct': correct,
    'mistakes': mistakes,
    'lastReviewAt': lastReviewAt?.toIso8601String(),
    'nextReviewAt': nextReviewAt?.toIso8601String(),
    'errors': [for (final d in errors) d.toIso8601String()],
  };
  factory WordProgress.fromJson(Map<String, dynamic> j) => WordProgress(
    j['wordId'],
    status: ProgressStatus.values.firstWhere((s) => s.code == j['status']),
    correctStreak: j['correctStreak'],
    correct: j['correct'],
    mistakes: j['mistakes'],
    lastReviewAt: DateTime.tryParse(j['lastReviewAt'] ?? ''),
    nextReviewAt: DateTime.tryParse(j['nextReviewAt'] ?? ''),
    errors: [for (final s in j['errors']) DateTime.parse(s)],
  );
}

class ProgressEngine {
  static WordProgress show(WordProgress p, DateTime now) => p.status != ProgressStatus.fresh
      ? p
      : WordProgress(
          p.wordId,
          status: ProgressStatus.learning,
          nextReviewAt: now.toUtc().add(const Duration(days: 1)),
        );
  static WordProgress answer(WordProgress p, bool right, DateTime time) {
    final now = time.toUtc();
    final streak = right ? p.correctStreak + 1 : 0;
    final longGap = p.lastReviewAt != null && now.difference(p.lastReviewAt!).inDays >= 21;
    final status = !right
        ? ProgressStatus.learning
        : p.status == ProgressStatus.learned || (p.status == ProgressStatus.review && longGap)
        ? ProgressStatus.learned
        : streak >= 2
        ? ProgressStatus.review
        : ProgressStatus.learning;
    final interval = switch (status) {
      ProgressStatus.learned => 42,
      ProgressStatus.review => 21,
      _ => 1,
    };
    return WordProgress(
      p.wordId,
      status: status,
      correctStreak: streak,
      correct: p.correct + (right ? 1 : 0),
      mistakes: p.mistakes + (right ? 0 : 1),
      lastReviewAt: now,
      nextReviewAt: now.add(Duration(days: interval)),
      errors: [
        for (final d in p.errors)
          if (now.difference(d).inDays < 30) d,
        if (!right) now,
      ],
    );
  }

  static WordProgress migrate(
    String id,
    int correct,
    int errors,
    DateTime? last,
    List<DateTime> dated,
  ) {
    final streak = errors == 0 ? correct : 0;
    final review = streak >= 2;
    return WordProgress(
      id,
      status: review
          ? ProgressStatus.review
          : correct + errors == 0
          ? ProgressStatus.fresh
          : ProgressStatus.learning,
      correct: correct,
      correctStreak: streak,
      mistakes: errors,
      lastReviewAt: last,
      nextReviewAt: last?.add(Duration(days: review ? 21 : 1)) ?? DateTime.utc(1970),
      errors: dated,
    );
  }
}
