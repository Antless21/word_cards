part of 'main.dart';

class _WordFace extends StatelessWidget {
  const _WordFace({
    super.key,
    required this.word,
    required this.fromEnglish,
    required this.result,
    required this.target,

    required this.compact,
  });
  final Word word;
  final Sense target;
  final bool fromEnglish, compact;
  final AnswerResult? result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final feedback = switch (result?.match.kind) {
      AnswerKind.exact => context.palette.success,
      AnswerKind.almost => context.palette.warning,
      AnswerKind.wrong => c.error,
      null => null,
    };
    final tone = feedback ?? c.outlineVariant;
    final shake = result != null && !result!.accepted && !result!.dontKnow;
    final foreground = fromEnglish
        ? word.en.first
        : word.hasArticle
        ? target.ru.take(3).join(', ')
        : word.ru.first;
    final pronunciation = settings.accent == 'en-US' ? target.ipaUS ?? target.ipa : target.ipa;
    final transcription = pronunciation == null ? word.ipaFor(settings.accent) : '/$pronunciation/';
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: result == null ? 0 : 1),
      duration: Motion.time(context, Motion.slow),
      builder: (context, t, child) => Transform.translate(
        offset: Offset(shake ? sin(6 * pi * t) * (1 - t) * 12 : 0, 0),
        child: Transform.scale(
          scale: result?.accepted == true ? 1 + .018 * sin(pi * t) : 1,
          child: child,
        ),
      ),
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: Spacing.corners,
          side: BorderSide(color: tone),
        ),
        clipBehavior: Clip.antiAlias,
        child: AnimatedContainer(
          duration: Motion.time(context),
          decoration: BoxDecoration(
            color: switch (result?.match.kind) {
              AnswerKind.exact => context.palette.successSurface,
              AnswerKind.almost => context.palette.accentSurface,
              AnswerKind.wrong => context.palette.errorSurface,
              null => context.palette.surface,
            },
            borderRadius: Spacing.corners,
          ),
          alignment: Alignment.center,
          constraints: BoxConstraints(minHeight: compact ? 112 : 192),
          padding: EdgeInsets.symmetric(
            vertical: compact ? Spacing.sm : Spacing.lg,
            horizontal: Spacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (word.id.startsWith('phrase:') || (!fromEnglish && foreground.length > 14))
                Text(foreground, style: theme.textTheme.headlineMedium, textAlign: TextAlign.center)
              else
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    foreground,
                    style: theme.textTheme.displaySmall,
                    textAlign: TextAlign.center,
                  ),
                ),
              if (target.label.isNotEmpty)
                Text(
                  target.label,
                  style: theme.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                ),
              if (result != null)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (transcription case final ipa?)
                      Flexible(
                        child: Text(
                          ipa,
                          style: theme.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant),
                        ),
                      ),
                    SpeechButton(word.en.first),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _slide(Widget child, Animation<double> animation) {
  return AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final exiting = animation.status == AnimationStatus.reverse;
      return IgnorePointer(
        ignoring: exiting,
        child: Opacity(
          opacity: animation.value,
          child: FractionalTranslation(
            translation: Offset((exiting ? -.35 : .35) * (1 - animation.value), 0),
            child: child,
          ),
        ),
      );
    },
  );
}

class _SenseReview extends StatefulWidget {
  const _SenseReview({super.key, required this.result});
  final AnswerResult result;

  @override
  State<_SenseReview> createState() => _SenseReviewState();
}

class _SenseReviewState extends State<_SenseReview> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final prompt = result.prompt;
    final word = prompt.word;
    final target = prompt.sense;
    final school = repository.translations.meanings(word)..remove(target);
    final ordered = word.personalId == null
        ? combinedSenses([target, ...school], result.extra.senses)
        : combinedSenses([target], [...school, ...result.extra.senses]);
    final first = ordered.removeAt(0);
    // Keep an accepted alternative visible even if it is normally folded.
    if (prompt.fromEnglish && result.accepted) {
      final match = ordered.indexWhere(
        (s) => s.pos == target.pos && s.ru.contains(result.match.solution),
      );
      if (match >= 0) ordered.insert(0, ordered.removeAt(match));
    }
    ordered.insert(0, first);
    final grouped = <String, List<Sense>>{};
    for (final s in ordered.take(expanded ? ordered.length : 3)) {
      grouped.putIfAbsent(s.pos, () => []).add(s);
    }
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in grouped.values) ...[
          Spacing.small,
          Text(
            group.first.label,
            style: text.labelLarge?.copyWith(color: theme.colorScheme.primary),
          ),
          for (final sense in group) ...[
            Spacing.small,
            if (prompt.fromEnglish &&
                !result.dontKnow &&
                result.match.kind != AnswerKind.exact &&
                sense.ru.contains(result.match.solution))
              Text.rich(
                TextSpan(
                  children: [
                    for (final (i, term) in sense.ru.indexed) ...[
                      if (i > 0) const TextSpan(text: ', '),
                      if (term == result.match.solution)
                        ...styledParts(
                          differenceParts(term, result.input),
                          TextStyle(color: context.palette.success, fontWeight: FontWeight.bold),
                        )
                      else
                        TextSpan(text: term),
                    ],
                  ],
                ),
                style: text.titleMedium,
              )
            else
              Text(sense.ru.join(', '), style: sense == first ? text.titleLarge : text.titleMedium),
            if (sense.hint.isNotEmpty) Text(sense.hint, style: text.bodySmall),
            if (sense.enSynonyms.isNotEmpty)
              Text('Синонимы: ${sense.enSynonyms.join(', ')}', style: text.bodyMedium),
            if (sense.example case final example?) ExampleBlock(word: word, example: example),
          ],
        ],
        if (ordered.length > 3)
          TextButton.icon(
            onPressed: () => setState(() => expanded = !expanded),
            icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
            label: Text(expanded ? 'Свернуть' : 'Ещё значения'),
          ),
      ],
    );
  }
}
