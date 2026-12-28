import 'dart:convert';
import 'dart:math';

part 'translations.dart';

class Example {
  const Example({required this.en, required this.ru, this.source});
  final String en, ru;
  final Map<String, String>? source;
  Map<String, dynamic> toJson() => {'en': en, 'ru': ru, if (source != null) 'source': source};
  factory Example.fromJson(Map<String, dynamic> map) => Example(
    en: map['en'],
    ru: map['ru'],
    source: map['source'] == null
        ? null
        : Map.unmodifiable(Map<String, String>.from(map['source'])),
  );
}

typedef Prompt = ({Word word, bool fromEnglish, Sense sense});

final _spaces = RegExp(r'\s+');

String normalize(String text) =>
    text.trim().toLowerCase().replaceAll('ё', 'е').replaceAll(_spaces, ' ');

List<String> alternatives(String text) {
  final variants = <String, String>{};
  for (final part in text.split(';')) {
    final value = part.trim().replaceAll(_spaces, ' ');
    if (value.isNotEmpty) variants.putIfAbsent(normalize(value), () => value);
  }
  return variants.values.toList();
}

enum CardState { question, revealed }

enum AnswerKind { exact, almost, wrong }

typedef AnswerMatch = ({AnswerKind kind, String solution});

class AnswerResult {
  const AnswerResult({
    required this.prompt,
    required this.input,
    required this.match,
    required this.hintsUsed,
    required this.dontKnow,
    this.choiceSolution,
    this.extra = const ExtraAnswers(),
  });

  final Prompt prompt;
  final String input;
  final AnswerMatch match;
  final int hintsUsed;
  final bool dontKnow;
  final String? choiceSolution;
  final ExtraAnswers extra;

  bool get accepted => match.kind != AnswerKind.wrong;
  String get mainAnswer =>
      choiceSolution ?? (prompt.fromEnglish ? prompt.sense.ru.first : prompt.word.en.first);
  bool get alternative => accepted && normalize(match.solution) != normalize(mainAnswer);
}

// Check all variants for an exact match before considering typos.
AnswerMatch compareAnswer(String answer, Iterable<String> accepted) {
  final input = normalize(answer);
  final options = accepted.where((s) => normalize(s).isNotEmpty).toList();
  final fallback = (kind: AnswerKind.wrong, solution: options.firstOrNull ?? '');
  if (input.isEmpty || options.isEmpty) return fallback;
  for (final option in options) {
    if (input == normalize(option)) {
      return (kind: AnswerKind.exact, solution: option);
    }
  }

  var best = fallback;
  int closest = 3;
  for (final option in options) {
    final target = normalize(option);
    final letters = target.replaceAll(' ', '').runes.length;
    final limit = letters <= 4 ? 0 : (letters < 7 ? 1 : 2);
    if (limit == 0) continue;
    final distance = _boundedDistance(input, target, limit);
    if (distance <= limit && distance < closest) {
      closest = distance;
      best = (kind: AnswerKind.almost, solution: option);
    }
  }
  return best;
}

bool isCorrectAnswer(String answer, Iterable<String> accepted) =>
    compareAnswer(answer, accepted).kind != AnswerKind.wrong;

// Levenshtein only needs a narrow band for one or two edits.
int _boundedDistance(String a, String b, int limit) {
  final x = a.runes.toList();
  final y = b.runes.toList();
  final outside = limit + 1;
  if ((x.length - y.length).abs() > limit) return outside;
  var previous = List.generate(y.length + 1, (j) => j);
  var row = List.filled(y.length + 1, outside);
  for (int i = 1; i <= x.length; i++) {
    final start = max(1, i - limit);
    final end = min(y.length, i + limit);
    row[start - 1] = start == 1 ? i : outside;
    for (int j = start; j <= end; j++) {
      final substitution = previous[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1);
      row[j] = min(substitution, 1 + min(previous[j], row[j - 1]));
    }
    if (end < y.length) row[end + 1] = outside;
    (previous, row) = (row, previous);
  }
  return previous.last;
}

typedef WordPart = ({String text, bool highlight});

// The example and the gap use exactly the same matches, including repetitions.
Iterable<WordPart> exampleParts(String sentence, List<String> english) sync* {
  final tokens = english.where((s) => s.isNotEmpty).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  if (tokens.isEmpty) {
    yield (text: sentence, highlight: false);
    return;
  }
  final pattern = RegExp(
    r'\b(?:' + tokens.map(RegExp.escape).join('|') + r')\b',
    caseSensitive: false,
  );
  int start = 0;
  for (final match in pattern.allMatches(sentence)) {
    if (match.start > start) {
      yield (text: sentence.substring(start, match.start), highlight: false);
    }
    yield (text: match.group(0)!, highlight: true);
    start = match.end;
  }
  if (start < sentence.length) {
    yield (text: sentence.substring(start), highlight: false);
  }
}

String? sentenceHint(Word word, {bool fromEnglish = false}) {
  if (fromEnglish) {
    if (word.ruHint case final hint?) return hint;
    final forms = {...word.ru, ...word.ruForms}.map(normalize).where((s) => s.isNotEmpty).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (forms.isEmpty) return null;
    // Dart's word boundary is ASCII-only. Keep punctuation and mask whole Russian words.
    final pattern = RegExp(
      r'(^|[^а-яёa-z0-9])(?:' +
          forms
              .map((s) => RegExp.escape(s).replaceAll('е', '[её]').replaceAll(' ', r'\s+'))
              .join('|') +
          r')(?=$|[^а-яёa-z0-9])',
      caseSensitive: false,
    );
    for (final example in word.examples) {
      final masked = example.ru.replaceAllMapped(pattern, (m) => '${m[1]}____');
      if (masked != example.ru && RegExp('[а-яё]', caseSensitive: false).hasMatch(masked)) {
        return masked;
      }
    }
    return null;
  }
  for (final example in word.examples) {
    final parts = exampleParts(example.en, word.en).toList();
    if (parts.any((part) => part.highlight)) {
      return parts.map((part) => part.highlight ? '____' : part.text).join();
    }
  }
  return null;
}

String letterHint(String solution) {
  final chars = solution.trim().replaceAll(_spaces, ' ').runes.toList();
  final letters = chars.where((c) => c != 32 && c != 45).length;
  final ending = switch (letters % 100) {
    11 || 12 || 13 || 14 => 'букв',
    _ => switch (letters % 10) {
      1 => 'буква',
      2 || 3 || 4 => 'буквы',
      _ => 'букв',
    },
  };
  final mask = [
    for (int i = 0; i < chars.length; i++)
      if (chars[i] == 32)
        '  '
      else if (chars[i] == 45 || (i == 0 && letters > 1))
        String.fromCharCode(chars[i])
      else
        '_',
  ].join(' ');
  return '$mask  ·  $letters $ending';
}

// Return the differing span on one side of the comparison. Preserve the
// original spelling for display, including ё, case and accents.
List<WordPart> differenceParts(String value, String other) {
  final display = value.trim().replaceAll(_spaces, ' ').runes.toList();
  final left = normalize(value).runes.toList();
  final right = normalize(other).runes.toList();
  if (display.length != left.length) return [(text: value, highlight: true)];
  final n = min(left.length, right.length);
  int prefix = 0;
  int suffix = 0;
  while (prefix < n && left[prefix] == right[prefix]) {
    prefix++;
  }
  while (prefix + suffix < n &&
      left[left.length - suffix - 1] == right[right.length - suffix - 1]) {
    suffix++;
  }
  return [
    if (prefix > 0) (text: String.fromCharCodes(display, 0, prefix), highlight: false),
    if (prefix + suffix < display.length)
      (text: String.fromCharCodes(display, prefix, display.length - suffix), highlight: true),
    if (suffix > 0)
      (text: String.fromCharCodes(display, display.length - suffix), highlight: false),
  ];
}

class Word {
  const Word({
    required this.en,
    List<String> ru = const [],
    this._senses,
    this.uncertain = false,
    this.examples = const [],
    this.personalId,
    this.ipa,
    this.id = '',
    String pos = '',
    this.level = '',
    this.topics = const [],
    this.subtopics = const [],
    this.frequency = 0,
    this.legacyKey,
    this.sense,
    this.note,
    this.ipaUS,
    this.ruForms = const [],
    this.ruHint,
  }) : _legacyRu = ru,
       _legacyPos = pos;
  final String id, level;
  final bool uncertain;
  final List<Sense>? _senses;
  bool get hasArticle => _senses != null && !id.startsWith('phrase:');
  final List<String> _legacyRu;
  final String _legacyPos;
  List<Sense> get senses => _senses ?? [Sense(pos: _legacyPos, ru: _legacyRu, primary: true)];
  String get pos => _senses?.singleWhere((s) => s.primary).pos ?? _legacyPos;
  List<String> get ru => _senses == null
      ? _legacyRu
      : _senses.length == 1
      ? _senses.first.ru
      : [for (final s in _primaryFirst(_senses)) ...s.ru];
  final String? personalId, ipa, legacyKey, sense, note;
  final String? ipaUS;
  final List<String> ruForms;
  final String? ruHint;
  String? ipaFor(String accent) => accent == 'en-US' ? ipaUS ?? ipa : ipa;
  final List<String> en, topics, subtopics;
  final List<Example> examples;
  final int frequency;
  String get reference => personalId == null ? id : 'personal:$personalId';

  factory Word.fromJson(Map<String, dynamic> map) => Word(
    id: map['id'],
    en: List.unmodifiable([map['en'] as String, ...(map['aliases'] as List? ?? []).cast<String>()]),
    senses: _readSenses(map),
    uncertain: map['uncertain'] ?? false,
    level: map['level'] ?? '',
    ipa: map['transcription'] == null ? null : '/${map["transcription"]}/',
    legacyKey: map['legacyKey'],
    sense: map['sense'],
    note: (map['note'] as String?)?.trim(),
    ipaUS: map['transcriptionUS'] == null ? null : '/${map["transcriptionUS"]}/',
    ruForms: List<String>.unmodifiable(map['ruForms'] ?? const []),
    ruHint: map['ruHint'],
    frequency: map['frequency'] ?? 0,
    subtopics: List<String>.unmodifiable(map['subtopics'] ?? const []),
    topics: List<String>.unmodifiable(map['topics'] ?? const []),
    examples: List.unmodifiable([for (final e in map['examples'] ?? const []) Example.fromJson(e)]),
  );

  String statsKey(bool fromEnglish) {
    final key = personalId == null
        ? 'base:${legacyKey ?? (id.isEmpty ? en.first : id)}'
        : 'personal:$personalId';
    return '${fromEnglish ? 'en-ru' : 'ru-en'}:$key';
  }
}

// A calendar date, independent of DST and of the length of the local day.
int calendarDay(DateTime time) {
  final date = time.toLocal();
  return DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}

typedef DayAnswers = ({int right, int total});

class WordStats {
  const WordStats({
    this.correct = 0,
    this.errors = 0,
    this.priority = 1,
    this.hintsUsed = 0,
    this.lastHints = 0,
    this.lastPracticed,
    this.history = const {},
  });

  final int correct;
  final int errors;
  final int priority;
  final int hintsUsed;
  final int lastHints;
  final DateTime? lastPracticed;
  final Map<int, DayAnswers> history;

  int get attempts => correct + errors;

  WordStats record(bool right, {required bool automatic, int hints = 0, DateTime? time}) {
    final now = time ?? DateTime.now();
    final today = calendarDay(now);
    final previous = history[today] ?? (right: 0, total: 0);
    final days = Map.of(history)..removeWhere((day, _) => day < today - 83);
    // Old versions kept the last visit but no dated answer counts.
    if (history.isEmpty && lastPracticed != null && calendarDay(lastPracticed!) >= today - 83) {
      days[calendarDay(lastPracticed!)] = (right: 0, total: 0);
    }
    days[today] = (right: previous.right + (right ? 1 : 0), total: previous.total + 1);
    final change = right && hints == 0 ? -1 : 1;
    return WordStats(
      correct: correct + (right ? 1 : 0),
      errors: errors + (right ? 0 : 1),
      hintsUsed: hintsUsed + hints,
      lastHints: hints,
      priority: automatic ? priority : (priority + change).clamp(1, 5).toInt(),
      lastPracticed: now.toUtc(),
      history: Map.unmodifiable(days),
    );
  }

  Map<String, Object?> toJson() => {
    'correct': correct,
    'errors': errors,
    'priority': priority,
    'hintsUsed': hintsUsed,
    'lastHints': lastHints,
    'lastPracticed': lastPracticed?.toIso8601String(),
    if (history.isNotEmpty)
      'history': {
        for (final entry in history.entries)
          entry.key.toString(): [entry.value.right, entry.value.total],
      },
  };

  factory WordStats.fromJson(Map<String, dynamic> data) => WordStats(
    hintsUsed: data['hintsUsed'] as int? ?? 0,
    lastHints: data['lastHints'] as int? ?? 0,
    correct: data['correct'] as int,
    errors: data['errors'] as int,
    priority: (data['priority'] as int).clamp(1, 5).toInt(),
    history: {
      for (final entry in (data['history'] as Map? ?? const {}).entries)
        int.parse(entry.key): (right: entry.value[0] as int, total: entry.value[1] as int),
    },
    lastPracticed: DateTime.tryParse(data['lastPracticed'] as String? ?? ''),
  );
}

Map<String, WordStats> decodeStats(String? saved) {
  if (saved == null) return {};
  final data = jsonDecode(saved) as Map<String, dynamic>;
  return data.map((key, value) => MapEntry(key, WordStats.fromJson(value as Map<String, dynamic>)));
}

List<Word> drawWords(
  List<Word> deck,
  int count,
  Map<String, WordStats> stats,
  bool fromEnglish, {
  Random? random,
}) {
  final tickets = <int>[];
  for (int index = 0; index < deck.length; index++) {
    final priority = stats[deck[index].statsKey(fromEnglish)]?.priority ?? 1;
    tickets.addAll(List.filled(priority, index));
  }
  tickets.shuffle(random);
  final picked = <int>{};
  final words = <Word>[];
  for (final index in tickets) {
    if (words.length == count) break;
    if (picked.add(index)) words.add(deck[index]);
  }
  return words;
}

class TrainingRound {
  final TranslationIndex translations;
  TrainingRound(
    this.deck,
    this.stats, {
    required int count,
    this.fromEnglish = true,
    TranslationIndex? translations,
  }) : translations = translations ?? TranslationIndex(deck) {
    words = drawWords(deck, count, stats, fromEnglish);
  }

  final List<Word> deck;
  final Map<String, WordStats> stats;
  late final List<Word> words;
  final mistakes = <Prompt>[];
  List<Prompt>? _review;
  bool _automatic = false;
  int index = 0;
  int firstErrors = 0;
  bool needsRussian = false;
  bool retryMeaning = false;
  String? get retryMessage {
    if (needsRussian) return 'Нужен русский перевод';
    if (!retryMeaning) return null;
    return fromEnglish
        ? 'Другая часть речи. Попробуй ещё раз (${target.label}).'
        : 'Другое значение. Переведи «${target.ru.take(3).join(', ')}» ещё раз.';
  }

  // Snapshot before recording an attempt. A retry or a correction in the same
  // round must never silently select the next meaning.
  Sense? _target;
  Sense get target => _review?[index].sense ?? (_target ??= _chooseSense());
  Sense _chooseSense() {
    final senses = word.senses;
    if (!word.hasArticle) return senses.first;
    final seen = <String>{};
    final options = fromEnglish ? senses.where((s) => seen.add(s.pos)).toList() : senses;
    return options[currentStats.attempts % options.length];
  }

  bool fromEnglish;
  final attempts = <AnswerResult>[];
  AnswerResult? _result;
  int _hintsUsed = 0;

  AnswerResult? get result => _result;
  CardState get state => _result == null ? CardState.question : CardState.revealed;
  bool? get correct => _result?.accepted;
  int get hintsUsed => _hintsUsed;
  String? get contextHint {
    if (!word.hasArticle || word.senses.length == 1) {
      return sentenceHint(word, fromEnglish: fromEnglish);
    }
    final example = target.example;
    if (example == null) return null;
    return sentenceHint(
      Word(en: word.en, ru: target.ru, examples: [example]),
      fromEnglish: fromEnglish,
    );
  }

  bool get canHint =>
      !finished &&
      state == CardState.question &&
      (_hintsUsed == 0 || (_hintsUsed == 1 && contextHint != null));

  void useHint() {
    if (canHint) _hintsUsed++;
  }

  bool get reviewing => _review != null;
  int get total => _review?.length ?? words.length;
  bool get finished => index == total;
  Word get word => _review?[index].word ?? words[index];
  List<String> get expected => translations.answers(word, fromEnglish, target: target);
  WordStats get currentStats => stats[word.statsKey(fromEnglish)] ?? const WordStats();
  int get firstCorrect => words.length - firstErrors;
  int get corrected => firstErrors - mistakes.length;

  void switchDirection() {
    if (reviewing || finished || state == CardState.revealed || hintsUsed != 0) {
      return;
    }
    needsRussian = retryMeaning = false;
    _target = null;
    fromEnglish = !fromEnglish;
    final answered = words.take(index).toSet();
    final remaining = deck.where((item) => !answered.contains(item)).toList();
    // Changing direction should not expose the current answer when another
    // unattempted word can be shown instead.
    final selected = drawWords(remaining, max(total - index, 2), stats, fromEnglish);
    if (selected.length > 1 && selected.first == word) {
      final current = selected.first;
      selected[0] = selected[1];
      selected[1] = current;
    }
    words.setRange(index, total, selected);
  }

  bool submit(
    String answer, {
    bool dontKnow = false,
    ExtraAnswers extra = const ExtraAnswers(),
    String? choiceSolution,
  }) {
    if (finished || state != CardState.question) return false;
    final normalized = normalize(answer);
    if (!dontKnow && normalized.isEmpty) return false;
    needsRussian =
        !dontKnow &&
        fromEnglish &&
        word.en.any((en) => normalize(en) == normalized) &&
        !expected.any((ru) => normalize(ru) == normalized);
    final prompt = (word: word, fromEnglish: fromEnglish, sense: target);
    retryMeaning = !dontKnow && translations.differentMeaning(prompt, answer, extra: extra);
    if (needsRussian || retryMeaning) return false;
    final input = dontKnow ? '' : answer.trim();
    final result = AnswerResult(
      prompt: prompt,
      input: input,
      choiceSolution: choiceSolution,
      match: choiceSolution == null
          ? translations.compare(word, fromEnglish, input, target: target, extra: extra)
          : (
              kind: input == choiceSolution ? AnswerKind.exact : AnswerKind.wrong,
              solution: choiceSolution,
            ),
      extra: extra,
      hintsUsed: hintsUsed,
      dontKnow: dontKnow,
    );
    _result = result;
    attempts.add(result);
    stats[word.statsKey(fromEnglish)] = currentStats.record(
      result.accepted,
      automatic: _automatic,
      hints: result.hintsUsed,
    );
    if (!result.accepted) {
      mistakes.add(prompt);
      if (!reviewing) firstErrors++;
    }
    return true;
  }

  void advance() {
    if (state != CardState.revealed) return;
    _result = null;
    _target = null;
    _hintsUsed = 0;
    index++;
    if (finished && !reviewing && mistakes.isNotEmpty) {
      repeatMistakes(automatic: true);
    } else if (reviewing && !finished) {
      fromEnglish = _review![index].fromEnglish;
    }
  }

  void repeatMistakes({bool automatic = false}) {
    if (!finished || mistakes.isEmpty) return;
    _review = mistakes.toList();
    mistakes.clear();
    _automatic = automatic;
    index = 0;
    fromEnglish = _review!.first.fromEnglish;
  }
}
