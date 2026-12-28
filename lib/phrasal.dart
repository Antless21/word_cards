import 'dart:math';

import 'training.dart';

enum VerbMode {
  translate('Перевод'),
  particle('Вставь частицу'),
  context('Выбери по контексту');

  const VerbMode(this.label);
  final String label;
}

class VerbMeaning {
  VerbMeaning.fromJson(Map<String, dynamic> json, String particle)
    : ru = List<String>.from(json['ru']),
      gap = json['gap'],
      distractors = List<String>.from(json['distractors']),
      example = Example(
        en: (json['gap'] as String).replaceFirst('___', particle),
        ru: json['translation'],
      );
  final String gap;
  final List<String> ru, distractors;
  final Example example;
}

class PhrasalVerb {
  PhrasalVerb.fromJson(Map<String, dynamic> json)
    : id = json['id'],
      en = json['en'],
      level = json['level'],
      frequency = json['frequency'],
      meanings = [
        for (final item in json['senses'])
          VerbMeaning.fromJson(item, (json['en'] as String).split(' ')[1]),
      ];
  final String id, en, level;
  final int frequency;
  final List<VerbMeaning> meanings;
  String get base => en.split(' ').first;
  String get particle => en.split(' ')[1];
}

class PhrasalCard extends Word {
  PhrasalCard(this.verb, this.mode)
    : super(
        id: verb.id,
        en: [verb.en],
        pos: 'verb',
        ru: distinctTranslations(verb.meanings.expand((m) => m.ru)),
        examples: [for (final m in verb.meanings) m.example],
        level: verb.level,
        frequency: verb.frequency,
      );

  final PhrasalVerb verb;
  final VerbMode mode;

  static const _particles = [
    'up',
    'down',
    'on',
    'off',
    'in',
    'out',
    'away',
    'back',
    'over',
    'through',
    'around',
    'along',
    'after',
    'for',
  ];

  // Advance only after a correct answer. Repeated mistakes keep the same context.
  VerbQuestion? question(int correct, {Random? random}) {
    if (mode == VerbMode.translate) return null;
    final meaning = verb.meanings[correct % verb.meanings.length];
    final particle = mode == VerbMode.particle;
    final answer = particle ? verb.particle : meaning.ru.first;
    // Do not offer equivalent particles (fill in/out, throw out/away, etc.).
    final excluded = switch (verb.base) {
      'fill' => {'in', 'out'},
      'throw' => {'out', 'away'},
      'get' => {'in', 'on', 'out', 'off', 'along', 'around'},
      'come' => {'around', 'over', 'in', 'round', 'back'},
      'hang' => {'around', 'out', 'on'},
      'cut' => {'back', 'down', 'out', 'off'},
      'put' => {'in', 'on', 'up', 'down', 'away', 'back'},
      'switch' || 'turn' => {'up', 'down'},
      'go' => {'in', 'on', 'out', 'away', 'ahead', 'over', 'along', 'through', 'around'},
      'take' => {'out', 'away', 'off', 'back', 'down'},
      'call' => {'out', 'up', 'back'},
      'drop' => {'in', 'by'},
      'move' => {'out', 'away', 'on', 'back'},
      _ => const <String>{},
    };
    final others = particle
        ? (_particles.where((item) => item != answer && !excluded.contains(item)).toList()
                ..shuffle(random))
              .take(3)
        : meaning.distractors;
    return VerbQuestion(verb.en, mode, meaning, answer, [answer, ...others]..shuffle(random));
  }
}

class VerbQuestion {
  final String head;
  const VerbQuestion(this.head, this.mode, this.meaning, this.answer, this.options);
  final VerbMode mode;
  final VerbMeaning meaning;
  final String answer;
  final List<String> options;
}
