import 'package:material_ui/material_ui.dart';

import 'course.dart';
import 'theme.dart';
import 'word_details.dart';
import 'tts_service.dart';

class GrammarIntro extends StatefulWidget {
  const GrammarIntro({super.key, required this.lesson, required this.onStart});
  final Lesson lesson;
  final VoidCallback onStart;
  @override
  State<GrammarIntro> createState() => _GrammarIntroState();
}

class _GrammarIntroState extends State<GrammarIntro> {
  @override
  void dispose() {
    tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lesson = widget.lesson;
    final onStart = widget.onStart;
    final theme = Theme.of(context), c = theme.colorScheme, t = theme.textTheme;
    final strong = t.titleMedium!.copyWith(color: c.primary, fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: Text('Грамматика · ${lesson.level}')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: PageWidth(
          child: Padding(
            padding: Spacing.inset,
            child: SizedBox(
              width: double.infinity,
              child: ChunkyButton(onPressed: onStart, child: const Text('К заданиям')),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: Spacing.inset,
            children: [
              Text(lesson.title, style: t.headlineMedium),
              for (final b in lesson.explanation) ...[
                Spacing.medium,
                switch (b) {
                  RuleText(tip: false) => Text(b.text, style: t.bodyLarge),
                  RuleText() => Card(
                    color: context.palette.accentSurface,
                    child: Padding(
                      padding: Spacing.inset,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Запомни', style: strong.copyWith(color: context.palette.accent)),
                          Spacing.small,
                          Text(b.text, style: t.bodyLarge),
                        ],
                      ),
                    ),
                  ),
                  RuleTable() => Card(
                    child: Padding(
                      padding: Spacing.inset,
                      child: Table(
                        border: TableBorder(horizontalInside: BorderSide(color: c.outlineVariant)),
                        children: [
                          for (final row in b.rows)
                            TableRow(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(Spacing.sm),
                                  child: Text(row.$1, style: t.bodyLarge),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(Spacing.sm),
                                  child: Text(row.$2, style: strong),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  RuleExamples() => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Примеры', style: t.titleLarge),
                      for (final i in b.items) ...[
                        Spacing.medium,
                        Row(
                          children: [
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: i.en.substring(0, i.en.indexOf(i.form))),
                                    TextSpan(text: i.form, style: strong),
                                    TextSpan(
                                      text: i.en.substring(i.en.indexOf(i.form) + i.form.length),
                                    ),
                                  ],
                                ),
                                style: t.bodyLarge,
                              ),
                            ),
                            SpeechButton(i.en, example: true),
                          ],
                        ),
                        Text(i.ru, style: t.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                      ],
                    ],
                  ),
                },
              ],
            ],
          ),
        ),
      ),
    );
  }
}
