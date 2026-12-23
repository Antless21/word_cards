import 'package:material_ui/material_ui.dart';

import 'tts_service.dart';
import 'settings_service.dart';
import 'theme.dart';
import 'word_store.dart';
import 'training.dart';
import 'word_details.dart';

class LessonIntroScreen extends StatefulWidget {
  const LessonIntroScreen({
    super.key,
    required this.title,
    required this.words,
    required this.onStart,
  });
  final String title;
  final List<Word> words;
  final VoidCallback onStart;
  @override
  State<LessonIntroScreen> createState() => _LessonIntroScreenState();
}

class _LessonIntroScreenState extends State<LessonIntroScreen> {
  final pages = PageController();

  int index = 0;

  @override
  void initState() {
    super.initState();
    if (widget.words.isNotEmpty) WordStore.record(widget.words.first);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.words.isNotEmpty) tts.autoSpeak(widget.words[index].en.first);
    });
  }

  @override
  void dispose() {
    tts.stop();
    pages.dispose();
    super.dispose();
  }

  void go(int i) {
    if (!Motion.enabled(context)) {
      pages.jumpToPage(i);
      return;
    }
    pages.animateToPage(i, duration: Motion.normal, curve: Motion.ease);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final words = widget.words;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        child: PageWidth(
          child: Column(
            children: [
              Padding(
                padding: Spacing.inset,
                child: Row(
                  children: [
                    Expanded(child: Text('Слова урока', style: theme.textTheme.titleLarge)),
                    Text(
                      '${index + 1} из ${words.length}',
                      style: theme.textTheme.labelLarge!.copyWith(color: c.primary),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: pages,
                  itemCount: words.length,
                  onPageChanged: (i) {
                    WordStore.record(words[i]);
                    tts.stop();
                    setState(() => index = i);
                    tts.autoSpeak(words[i].en.first);
                  },
                  itemBuilder: (context, i) {
                    final word = words[i];
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.md,
                        Spacing.sm,
                        Spacing.md,
                        Spacing.sm,
                      ),
                      child: Card(
                        child: LayoutBuilder(
                          builder: (context, bounds) => SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: bounds.maxHeight),
                              child: Padding(
                                padding: const EdgeInsets.all(Spacing.lg),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SpeechButton(word.en.first),
                                    Spacing.medium,
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        word.en.first,
                                        style: theme.textTheme.displaySmall,
                                      ),
                                    ),
                                    if (word.ipaFor(settings.accent) case final ipa?) ...[
                                      Spacing.small,
                                      Text(
                                        ipa,
                                        style: theme.textTheme.bodyLarge!.copyWith(
                                          color: c.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                    Spacing.medium,
                                    Text(
                                      word.ru.first,
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.headlineSmall!.copyWith(
                                        color: c.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (word.examples.isNotEmpty) ...[
                                      Spacing.large,
                                      Container(
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          borderRadius: Spacing.corners,
                                          color: c.surfaceContainer,
                                        ),
                                        padding: Spacing.inset,
                                        child: ExampleBlock(
                                          word: word,
                                          example: word.examples.first,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: Spacing.inset,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      tooltip: 'Предыдущее слово',
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: index > 0 ? () => go(index - 1) : null,
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          children: [
                            for (int i = 0; i < words.length; i++)
                              AnimatedContainer(
                                duration: Motion.time(context, Motion.fast),
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                height: 8,
                                width: i == index ? 24 : 8,
                                decoration: BoxDecoration(
                                  color: i == index ? c.primary : c.outlineVariant,
                                  borderRadius: Spacing.corners,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Следующее слово',
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: index + 1 < words.length ? () => go(index + 1) : null,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Spacing.md, 0, Spacing.md, Spacing.md),
                child: SizedBox(
                  width: double.infinity,
                  child: ChunkyButton(onPressed: widget.onStart, child: const Text('К заданиям')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
