import 'package:material_ui/material_ui.dart';

import 'tts_service.dart';
import 'theme.dart';
import 'sources.dart';
import 'training.dart';

class SpeechButton extends StatefulWidget {
  const SpeechButton(this.text, {super.key, this.example = false});
  final String text;
  final bool example;
  @override
  State<SpeechButton> createState() => _SpeechButtonState();
}

class _SpeechButtonState extends State<SpeechButton> {
  @override
  void initState() {
    super.initState();
    if (tts.accents.isEmpty) tts.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tts,
    builder: (context, _) => tts.available
        ? IconButton(
            tooltip: widget.example ? 'Озвучить пример' : 'Озвучить слово',
            onPressed: () => tts.speak(widget.text),
            icon: Icon(Icons.volume_up_outlined, color: Theme.of(context).colorScheme.primary),
          )
        : const SizedBox.shrink(),
  );
}

List<TextSpan> styledParts(Iterable<WordPart> parts, TextStyle emphasis) => [
  for (final part in parts) TextSpan(text: part.text, style: part.highlight ? emphasis : null),
];

class ExampleBlock extends StatelessWidget {
  const ExampleBlock({super.key, required this.word, required this.example});
  final Word word;
  final Example example;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: styledParts(
                    exampleParts(example.en, word.en),
                    const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                style: text.bodyLarge,
              ),
            ),
            SpeechButton(example.en, example: true),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        Text(example.ru, style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
        if (example.source case final credit?)
          InkWell(
            onTap: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Tatoeba · CC BY 2.0 FR'),
                scrollable: true,
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final lang in ['en', 'ru'])
                      SourceLink(
                        '${lang.toUpperCase()} · ${credit["${lang}Author"]}',
                        'https://tatoeba.org/en/sentences/show/${credit["${lang}Id"]}',
                      ),
                    const SourceLink(
                      'Лицензия CC BY 2.0 FR',
                      'https://creativecommons.org/licenses/by/2.0/fr/',
                    ),
                  ],
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Закрыть')),
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
              child: Text(
                'Tatoeba · ${credit["enAuthor"]} / ${credit["ruAuthor"]} · CC BY',
                style: text.bodySmall?.copyWith(color: colors.primary),
              ),
            ),
          ),
      ],
    );
  }
}
