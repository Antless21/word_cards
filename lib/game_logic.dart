import 'dart:math';

import 'training.dart';

// Either direction counts, using the same legacy keys as the practice screen.
List<Word> learnedWords(Iterable<Word> words, Map<String, WordStats> stats, Set<String> completed) {
  final seen = <String>{};
  return [
    for (final w in words)
      if (w.en.isNotEmpty &&
          w.ru.isNotEmpty &&
          (completed.contains(w.id) ||
              (stats[w.statsKey(true)]?.correct ?? 0) > 0 ||
              (stats[w.statsKey(false)]?.correct ?? 0) > 0) &&
          seen.add(normalize(w.en.first)))
        w,
  ];
}

class QuickRound {
  QuickRound(this.learned, List<Word> extras, {this.audio = false, Random? random})
    : _random = random ?? Random() {
    if (learned.isEmpty) throw ArgumentError('Нет пройденных слов');
    // Exclude the other senses of the same headword from its distractors.
    for (final word in [...learned, ...extras]) {
      for (final en in word.en) {
        _meanings.putIfAbsent(normalize(en), () => {}).addAll(word.ru.map(normalize));
      }
    }
    _extra = extras.toList();
    next();
  }

  static const limit = Duration(minutes: 3);
  final bool audio;
  Duration get duration => audio ? const Duration(seconds: 60) : limit;
  String get solution => audio ? prompt.en.first : prompt.ru.first;
  final Random _random;
  final List<Word> learned;
  final _meanings = <String, Set<String>>{};
  late final List<Word> _extra;
  final _queue = <Word>[];
  late Word prompt;
  late List<String> options;
  int score = 0, correct = 0, streak = 0, lives = 3;
  String? selected;
  int get multiplier => min(5, 1 + streak ~/ 3);
  bool finished(Duration elapsed) => lives == 0 || elapsed >= duration;

  void next() {
    if (lives == 0) return;
    if (_queue.isEmpty) {
      _queue.addAll(learned);
      _queue.shuffle(_random);
      if (selected != null && _queue.length > 1 && _queue.last == prompt) {
        _queue.insert(0, _queue.removeLast());
      }
    }
    prompt = _queue.removeLast();
    selected = null;
    if (audio) {
      final distractors =
          learned.map((w) => w.en.first).where((w) => w != solution).toSet().toList()
            ..shuffle(_random);
      if (distractors.length < 3) throw ArgumentError('Для аудирования нужны четыре разных слова');
      options = [solution, ...distractors.take(3)]..shuffle(_random);
      return;
    }
    final blocked = {for (final en in prompt.en) ..._meanings[normalize(en)]!};
    options = [prompt.ru.first];
    for (final choice in _choices()) {
      if (choice.ru.isEmpty || !blocked.add(normalize(choice.ru.first))) continue;
      options.add(choice.ru.first);
      if (options.length == 4) break;
    }
    options.shuffle(_random);
  }

  Iterable<Word> _choices() sync* {
    yield* (learned.toList()..shuffle(_random));
    // Only draw extra distractors when the learned set is too small.
    yield* (_extra..shuffle(_random));
  }

  bool answer(String choice, Duration elapsed) {
    if (selected != null || finished(elapsed) || !options.contains(choice)) return false;
    selected = choice;
    if (choice == solution) {
      score += 10 * multiplier;
      correct++;
      streak++;
    } else {
      if (!audio) lives--;
      streak = 0;
    }
    return true;
  }
}

typedef PairFace = ({int pair, String text});

class MemoryBoard {
  MemoryBoard(List<Word> learned, List<Word> fallback, {Random? random}) {
    final used = <String>{};
    final candidates = (learned.toList()..shuffle(random)).followedBy(
      fallback.toList()..shuffle(random),
    );
    for (final w in candidates) {
      if (w.en.isEmpty || w.ru.isEmpty) continue;
      final labels = [w.en.first, w.ru.first];
      final forms = [...w.en, ...w.ru].map(normalize);
      if (labels.any((s) => s.isEmpty || s.length > 12 || s.contains(' ')) ||
          normalize(labels.first) == normalize(labels.last) ||
          forms.any(used.contains)) {
        continue;
      }
      used.addAll(forms);
      final id = cards.length ~/ 2;
      pairWords.add(w);
      for (final label in labels) {
        cards.add((pair: id, text: label));
      }
      if (cards.length == 12) break;
    }
    if (cards.length != 12) throw ArgumentError('Нужно шесть разных пар');
    cards.shuffle(random);
  }

  final pairWords = <Word>[];
  final cards = <PairFace>[];
  final matched = <int>{};
  int? first, second;
  int moves = 0;
  bool get complete => matched.length == 6;
  bool get mismatch => second != null;
  bool found(int i) => matched.contains(cards[i].pair);
  bool visible(int i) => found(i) || i == first || i == second;

  bool flip(int i) {
    if (mismatch || visible(i)) return false;
    if (first == null) {
      first = i;
    } else {
      moves++;
      if (cards[first!].pair == cards[i].pair) {
        matched.add(cards[i].pair);
        first = null;
      } else {
        second = i;
      }
    }
    return true;
  }

  void conceal() {
    if (!mismatch) return;
    first = second = null;
  }
}

enum LetterMark { absent, misplaced, exact }

// Reserve exact positions before spending the remaining copies of each letter.
List<LetterMark> gradeLetters(String target, String input) {
  if (target.length != input.length) throw ArgumentError('Длина ответа не совпадает');
  final marks = List.filled(target.length, LetterMark.absent);
  final left = <String, int>{};
  for (int i = 0; i < target.length; i++) {
    if (input[i] == target[i]) {
      marks[i] = LetterMark.exact;
    } else {
      left[target[i]] = (left[target[i]] ?? 0) + 1;
    }
  }
  for (int i = 0; i < target.length; i++) {
    final letter = input[i];
    if (marks[i] == LetterMark.exact || (left[letter] ?? 0) == 0) continue;
    marks[i] = LetterMark.misplaced;
    left[letter] = left[letter]! - 1;
  }
  return marks;
}

int gameDay(DateTime date) {
  final local = date.toLocal();
  return DateTime.utc(local.year, local.month, local.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}

class DailyPuzzle {
  DailyPuzzle(this.day, this.target, this.translation, [this.guesses = const []]);
  static const limit = 6;
  static final _letters = RegExp(r'^[A-Za-z]+$');
  final int day;
  final String target, translation;
  final List<String> guesses;

  static DailyPuzzle? choose(int day, Iterable<Word> words) {
    final choices = <String, String>{};
    for (final word in words) {
      for (final text in word.en) {
        if (_letters.hasMatch(text)) {
          choices.putIfAbsent(text.toUpperCase(), () => word.ru.join(', '));
        }
      }
    }
    if (choices.isEmpty) return null;
    final keys = choices.keys.toList()..sort();
    final selected = keys[day % keys.length];
    return DailyPuzzle(day, selected, choices[selected]!);
  }

  bool get won => guesses.lastOrNull == target;
  bool get done => won || guesses.length >= limit;
  DailyPuzzle submit(String input) {
    if (done || input.length != target.length || !_letters.hasMatch(input)) return this;
    return DailyPuzzle(day, target, translation, [...guesses, input.toUpperCase()]);
  }

  Map<String, LetterMark> get keyboard {
    final keys = <String, LetterMark>{};
    for (final input in guesses) {
      final marks = gradeLetters(target, input);
      for (final (i, mark) in marks.indexed) {
        if ((keys[input[i]]?.index ?? -1) < mark.index) keys[input[i]] = mark;
      }
    }
    return keys;
  }

  Map<String, dynamic> toJson() => {
    'day': day,
    'target': target,
    'translation': translation,
    'guesses': guesses,
  };
  factory DailyPuzzle.fromJson(Map<String, dynamic> data) => DailyPuzzle(
    data['day'],
    data['target'],
    data['translation'],
    List<String>.from(data['guesses']),
  );
}
