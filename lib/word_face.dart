part of 'main.dart';

class _WordFace extends StatelessWidget {
  const _WordFace({
    super.key,
    required this.word,
    required this.fromEnglish,
    required this.result,

    required this.compact,
  });
  final Word word;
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
    final motion = !MediaQuery.disableAnimationsOf(context);
    final foreground = fromEnglish ? word.en.first : word.ru.first;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: result == null ? 0 : 1),
      duration: Duration(milliseconds: motion ? 360 : 0),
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
          duration: Duration(milliseconds: motion ? 240 : 0),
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
              if (word.id.startsWith('phrase:'))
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
              if (word.sense != null) Text(word.sense!, style: theme.textTheme.bodyMedium),
              if (fromEnglish || result != null)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (word.ipaFor(settings.accent) case final ipa?)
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
