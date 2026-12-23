import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'course.dart';
import 'dictionary.dart';
import 'lesson_screen.dart';
import 'practice_content.dart';
import 'theme.dart';
import 'training.dart';
import 'tts_service.dart';
import 'word_details.dart';
import 'word_store.dart';

Future<bool> saveDialogueWord(DialogueLine line, String word) => WordStore.serial(() async {
  final prefs = SharedPreferencesAsync();
  final entries = await readDictionary(prefs);
  final translation = line.highlights[word]!;
  final index = entries.indexWhere(
    (e) => alternatives(e.word).map(normalize).contains(normalize(word)),
  );
  final context = '${line.en}\n${line.ru}';
  if (index < 0) {
    entries.insert(
      0,
      DictionaryEntry(
        DateTime.now().microsecondsSinceEpoch.toString(),
        word,
        translation,
        context,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      ),
    );
  } else {
    final old = entries[index];
    final hasMeaning = alternatives(old.translation)
        .map(normalize)
        .contains(normalize(translation));
    final hasContext = old.note.contains(context);
    if (hasMeaning && hasContext) return false;
    entries[index] = DictionaryEntry(
      old.id,
      old.word,
      hasMeaning ? old.translation : '${old.translation}; $translation',
      hasContext ? old.note : [if (old.note.isNotEmpty) old.note, context].join('\n\n'),
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
  }
  await prefs.setString(dictionaryKey, jsonEncode(entries));
  return true;
});

class DialogueScreen extends StatefulWidget {
  const DialogueScreen({super.key, required this.dialogue});
  final Dialogue dialogue;
  @override
  State<DialogueScreen> createState() => _DialogueScreenState();
}

class _DialogueScreenState extends State<DialogueScreen> {
  final scroll = ScrollController();
  int visible = 1;
  @override
  void dispose() {
    tts.stop();
    scroll.dispose();
    super.dispose();
  }

  void advance() {
    final d = widget.dialogue;
    tts.stop();
    if (visible == d.lines.length) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => LessonScreen(
            practice: true,
            lesson: Lesson(
              id: d.id,
              title: d.title,
              unit: 'dialogues',
              introWords: [],
              exercises: d.questions,
            ),
          ),
        ),
      );
      return;
    }
    setState(() => visible++);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        if (!Motion.enabled(context)) {
          scroll.jumpTo(scroll.position.maxScrollExtent);
          return;
        }
        scroll.animateTo(
          scroll.position.maxScrollExtent,
          duration: Motion.normal,
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dialogue;
    return Scaffold(
      appBar: AppBar(title: Text('${d.title} · ${d.level}')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: PageWidth(
          child: Padding(
            padding: Spacing.inset,
            child: ChunkyButton(
              onPressed: advance,
              child: Text(visible == d.lines.length ? 'К вопросам' : 'Следующая реплика'),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: PageWidth(
          child: Column(
            children: [
              Padding(
                padding: Spacing.inset,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SmoothProgress(value: visible / d.lines.length),
                    Spacing.small,
                    Text(
                      'Удерживай реплику для перевода. Нажми на выделенное слово, чтобы сохранить его в словарь.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: scroll,
                  padding: Spacing.inset,
                  child: Column(
                    children: [
                      for (final line in d.lines.take(visible))
                        _Bubble(line: line, right: line.speaker != d.lines.first.speaker),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatefulWidget {
  const _Bubble({required this.line, required this.right});
  final DialogueLine line;
  final bool right;
  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  bool translate = false;
  late final taps = {
    for (final word in widget.line.highlights.keys)
      word: TapGestureRecognizer()..onTap = () => save(word),
  };
  @override
  void dispose() {
    for (final tap in taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  Future<void> save(String word) async {
    String message;
    try {
      final added = await saveDialogueWord(widget.line, word);
      message = added ? '«$word» в словаре вместе с примером' : '«$word» уже в словаре';
    } catch (_) {
      message = 'Не удалось сохранить слово. Попробуй ещё раз.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final theme = Theme.of(context), c = theme.colorScheme;
    final color = widget.right ? context.palette.success : c.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: Align(
        alignment: widget.right ? Alignment.centerRight : Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: .88,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: () => setState(() => translate = !translate),
            child: Container(
              decoration: BoxDecoration(
                color: widget.right ? context.palette.successSurface : context.palette.selected,
                borderRadius: BorderRadius.circular(Spacing.md),
              ),
              padding: Spacing.inset,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          line.speaker,
                          style: theme.textTheme.titleSmall!.copyWith(color: color),
                        ),
                      ),
                      SpeechButton(line.en, example: true),
                    ],
                  ),
                  Spacing.small,
                  Text.rich(
                    TextSpan(
                      children: [
                        for (final part in exampleParts(line.en, taps.keys.toList()))
                          TextSpan(
                            text: part.text,
                            recognizer: part.highlight ? taps[normalize(part.text)] : null,
                            style: part.highlight
                                ? TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.bold,
                                    decoration: TextDecoration.underline,
                                    decorationColor: color,
                                  )
                                : null,
                          ),
                      ],
                    ),
                    style: theme.textTheme.titleMedium!.copyWith(height: 1.55),
                  ),
                  if (translate) ...[
                    Spacing.small,
                    Text(line.ru, style: theme.textTheme.bodyLarge),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
