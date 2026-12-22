part of 'lesson_screen.dart';

class _ExerciseView extends StatelessWidget {
  const _ExerciseView({
    required this.exercise,
    required this.selected,
    required this.result,
    required this.select,
    required this.check,
    required this.position,
    required this.total,
  });
  final Exercise exercise;
  final Object? selected;
  final ExerciseResult? result;
  final ValueChanged<Object> select;
  final VoidCallback check;
  final int position, total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final c = theme.colorScheme;
    final e = exercise;
    final instruction = switch (e) {
      TrapChoice() => 'Не попадись',
      DialogueQuestion() => 'Вспомни диалог',
      ListenChoose() => e.translation ? 'Выбери перевод на слух' : 'Выбери написание',
      ListenType() => 'Напиши слово по-английски',
      ChooseForm() => 'Выбери форму',
      FixMistake() => 'Исправь ошибку',
      BuildSentence() => 'Собери предложение',
      ChooseTranslation() => 'Выбери перевод',
      ClozeChoice() => 'Вставь слово',
      ClozeTyped() => 'Впиши слово',
      ContextMeaning() => 'Выбери значение',
      MatchPairs() => 'Найди пары',
    };
    final sentenceStyle = text.headlineSmall!.copyWith(fontWeight: FontWeight.w500, height: 1.55);
    final highlight = result?.correct == true ? context.palette.success : c.primary;
    final emphasis = sentenceStyle.copyWith(
      color: highlight,
      fontWeight: FontWeight.w800,
      decoration: TextDecoration.underline,
      decorationColor: highlight,
    );
    final value = selected is String ? selected as String : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Задание $position из $total',
          textAlign: TextAlign.center,
          style: text.labelLarge!.copyWith(color: c.primary),
        ),
        Spacing.small,
        Text(instruction, textAlign: TextAlign.center, style: text.titleLarge),
        Spacing.large,
        switch (e) {
          TrapChoice() => Text.rich(
            TextSpan(
              children: [
                for (final part in e.sentence.split(RegExp(r'[\[\]]')).indexed)
                  TextSpan(text: part.$2, style: part.$1.isOdd ? emphasis : null),
              ],
            ),
            textAlign: TextAlign.center,
            style: sentenceStyle,
          ),
          DialogueQuestion() => Text(e.sentence, textAlign: TextAlign.center, style: sentenceStyle),
          ListenChoose(:final audio) || ListenType(:final audio) => Column(
            children: [
              ListenControls(audio),
              if (e is ListenType) ...[
                Spacing.medium,
                TextField(
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  readOnly: result != null,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(hintText: 'Что ты слышишь?'),
                  onChanged: select,
                  onSubmitted: (_) => check(),
                ),
              ],
              if (result != null) ...[Spacing.medium, Text(audio, style: text.titleLarge)],
            ],
          ),
          ChooseForm() => Text.rich(
            TextSpan(
              children: [
                TextSpan(text: e.sentence.split('___').first),
                TextSpan(
                  text: value ?? '____',
                  style: result?.correct == false
                      ? emphasis.copyWith(color: c.error, decorationColor: c.error)
                      : emphasis,
                ),
                TextSpan(text: e.sentence.split('___').last),
              ],
            ),
            textAlign: TextAlign.center,
            style: sentenceStyle,
          ),
          FixMistake() => Text(
            e.sentence,
            style: sentenceStyle.copyWith(color: c.error),
            textAlign: TextAlign.center,
          ),
          BuildSentence() => _BuilderBoard(
            key: ObjectKey(e),
            exercise: e,
            locked: result != null,
            select: select,
          ),
          ChooseTranslation() => Text(
            e.word,
            textAlign: TextAlign.center,
            style: text.displaySmall,
          ),
          ContextMeaning() => Text.rich(
            TextSpan(
              children: [
                for (final part in exampleParts(e.sentence, [e.word]))
                  TextSpan(text: part.text, style: part.highlight ? emphasis : null),
              ],
            ),
            textAlign: TextAlign.center,
            style: sentenceStyle,
          ),
          ClozeChoice() => _Gap(
            sentence: e.sentence,
            translation: e.ru,
            revealed: result != null,
            insert: TextSpan(
              text: value ?? '_____',
              style: result?.correct == false
                  ? emphasis.copyWith(color: c.error, decorationColor: c.error)
                  : emphasis,
            ),
          ),
          ClozeTyped() => _Gap(
            sentence: e.sentence,
            translation: e.ru,
            revealed: result != null || e.showTranslation,
            insert: WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: SizedBox(
                width: 144,
                child: TextField(
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  readOnly: result != null,
                  textAlign: TextAlign.center,
                  style: text.titleLarge,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: '…',
                    isDense: true,
                    contentPadding: EdgeInsets.all(Spacing.sm),
                  ),
                  onChanged: select,
                  onSubmitted: (_) => check(),
                ),
              ),
            ),
          ),
          MatchPairs() => _PairBoard(exercise: e, onComplete: select),
        },
        if (e is ChoiceExercise) ...[
          Spacing.large,
          for (final option in e.options) ...[
            _Option(
              label: option,
              selected: value == option,
              mark: result == null
                  ? null
                  : option == e.answer
                  ? true
                  : value == option
                  ? false
                  : null,
              onTap: result == null ? () => select(option) : null,
            ),
            Spacing.small,
          ],
        ],
      ],
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap({
    required this.sentence,
    required this.translation,
    required this.revealed,
    required this.insert,
  });
  final String sentence, translation;
  final bool revealed;
  final InlineSpan insert;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = sentence.split('___');
    return Column(
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: parts.first),
              insert,
              TextSpan(text: parts.last),
            ],
          ),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall!.copyWith(height: 1.65, fontWeight: FontWeight.w500),
        ),
        if (revealed) ...[
          Spacing.medium,
          Text(
            translation,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.selected,
    required this.onTap,
    this.mark,
    this.pair = false,
  });
  final String label;
  final bool selected, pair;
  final bool? mark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final accent = switch (mark) {
      true => context.palette.success,
      false => c.error,
      null => c.primary,
    };
    final active = mark != null || selected;
    final border = active ? accent : c.outlineVariant;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        constraints: const BoxConstraints(minHeight: 56),
        decoration: BoxDecoration(
          borderRadius: Spacing.buttonCorners,
          color: switch (mark) {
            true => context.palette.successSurface,
            false => context.palette.errorSurface,
            null => selected ? context.palette.selected : context.palette.surface,
          },
          border: Border.all(color: border),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: Spacing.buttonCorners,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: pair ? Spacing.sm : Spacing.md,
                vertical: Spacing.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      label,
                      textAlign: pair ? TextAlign.center : TextAlign.start,
                      style: theme.textTheme.titleMedium!.copyWith(
                        color: active ? accent : c.onSurface,
                      ),
                    ),
                  ),
                  if (!pair)
                    Icon(switch (mark) {
                      true => Icons.check_circle_rounded,
                      false => Icons.cancel_rounded,
                      null => selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    }, color: active ? accent : c.outlineVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PairBoard extends StatefulWidget {
  const _PairBoard({required this.exercise, required this.onComplete});
  final MatchPairs exercise;
  final ValueChanged<Map<String, String>> onComplete;
  @override
  State<_PairBoard> createState() => _PairBoardState();
}

class _PairBoardState extends State<_PairBoard> {
  late final left = widget.exercise.pairs.keys.toList();
  late final right = widget.exercise.pairs.values.toList()..shuffle();
  final found = <String, String>{};
  final firstAttempts = <String, String>{};
  String? english, russian;
  Timer? reset;

  @override
  void initState() {
    super.initState();
    if (left.asMap().entries.every((e) => widget.exercise.pairs[e.value] == right[e.key])) {
      right.add(right.removeAt(0));
    }
  }

  @override
  void dispose() {
    reset?.cancel();
    super.dispose();
  }

  void pick(bool isLeft, String word) {
    if (reset != null) return;
    setState(() {
      if (isLeft) {
        english = english == word ? null : word;
      } else {
        russian = russian == word ? null : word;
      }
      final en = english, ru = russian;
      if (en == null || ru == null) return;
      // Score the first try for each word, even if the learner later fixes it.
      final target = repository.matching(en, [widget.exercise.pairs[en]!]);
      if (target != null) WordStore.record(target, widget.exercise.pairs[en] == ru);
      firstAttempts.putIfAbsent(en, () => ru);
      if (widget.exercise.pairs[en] == ru) {
        found[en] = ru;
        english = russian = null;
      } else {
        reset = Timer(const Duration(seconds: 1), () {
          setState(() {
            english = russian = null;
            reset = null;
          });
        });
      }
    });
    if (found.length == left.length) widget.onComplete(Map.unmodifiable(firstAttempts));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget column(bool isLeft) => Expanded(
      child: Column(
        children: [
          for (final word in isLeft ? left : right)
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.md),
              child: (isLeft ? found.containsKey(word) : found.containsValue(word))
                  ? const SizedBox(height: 56)
                  : _Option(
                      label: word,
                      pair: true,
                      selected: word == (isLeft ? english : russian),
                      mark: reset != null && word == (isLeft ? english : russian) ? false : null,
                      onTap: reset == null ? () => pick(isLeft, word) : null,
                    ),
            ),
        ],
      ),
    );
    if (found.length == left.length) {
      return Column(
        children: [
          Icon(Icons.done_all_rounded, size: 48, color: context.palette.success),
          Spacing.small,
          Text('Все пары собраны', style: theme.textTheme.titleMedium),
        ],
      );
    }
    return Column(
      children: [
        Text('Собрано: ${found.length} из ${left.length}', style: theme.textTheme.bodySmall),
        Spacing.medium,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            column(true),
            const SizedBox(width: Spacing.md),
            column(false),
          ],
        ),
      ],
    );
  }
}

class _BuilderBoard extends StatefulWidget {
  final BuildSentence exercise;
  final bool locked;
  final ValueChanged<Object> select;
  const _BuilderBoard({
    super.key,
    required this.exercise,
    required this.locked,
    required this.select,
  });
  @override
  State<_BuilderBoard> createState() => _BuilderBoardState();
}

class _BuilderBoardState extends State<_BuilderBoard> {
  final used = <int>[];
  late final words = widget.exercise.words;
  late final order = shuffle();
  List<int> shuffle() {
    final indices = List.generate(words.length, (i) => i)..shuffle();
    if (widget.exercise.accepts(indices.map((i) => words[i]).join(' '))) {
      // A rotation may also be correct when adverbials can move.
      for (var i = 1; i < indices.length; i++) {
        final first = indices.first;
        indices[0] = indices[i];
        indices[i] = first;
        if (!widget.exercise.accepts(indices.map((j) => words[j]).join(' '))) break;
      }
    }
    return indices;
  }

  void toggle(int i) {
    setState(() {
      if (!used.remove(i)) used.add(i);
    });
    widget.select(used.length == words.length ? used.map((j) => words[j]).join(' ') : '');
  }

  Widget tokens(Iterable<int> ids) => Wrap(
    spacing: Spacing.sm,
    runSpacing: Spacing.sm,
    alignment: WrapAlignment.center,
    children: [
      for (final i in ids)
        OutlinedButton(
          key: ValueKey(i),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(56, 52),
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md, vertical: 12),
            textStyle: Theme.of(context).textTheme.titleMedium,
          ),
          onPressed: widget.locked ? null : () => toggle(i),
          child: Text(words[i]),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        widget.exercise.ru,
        style: Theme.of(context).textTheme.titleLarge,
        textAlign: TextAlign.center,
      ),
      Spacing.medium,
      Card(
        child: Padding(
          padding: Spacing.inset,
          child: used.isEmpty
              ? const Text('Нажимай на слова по порядку', textAlign: TextAlign.center)
              : tokens(used),
        ),
      ),
      Spacing.small,
      if (!widget.locked) ...[
        if (used.isNotEmpty)
          const Text('Нажми на слово в ответе, чтобы вернуть его', textAlign: TextAlign.center),
        Spacing.medium,
        tokens(order.where((i) => !used.contains(i))),
      ],
    ],
  );
}
