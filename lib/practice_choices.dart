part of 'course.dart';

final class TrapChoice extends ChoiceExercise {
  final String sentence, trap, detail;
  TrapChoice({
    required this.sentence,
    required this.trap,
    required this.detail,
    required super.options,
    required super.answer,
    required super.explain,
  }) {
    if (options.length != 3 || trap == answer || !options.contains(trap)) {
      throw const FormatException('Нужны три варианта, включая ложного друга');
    }
  }
  factory TrapChoice.fromJson(Json json) => TrapChoice(
    sentence: _text(json['sentence'], 'sentence'),
    trap: _text(json['trap'], 'trap'),
    detail: _text(json['detail'], 'detail'),
    options: _strings(json, 'options'),
    answer: _text(json['answer'], 'answer'),
    explain: _explain(json),
  );
  @override
  Json toJson() => {
    ..._fields('trap_choice'),
    'sentence': sentence,
    'trap': trap,
    'detail': detail,
  };
}

final class DialogueQuestion extends ChoiceExercise {
  final String sentence;
  DialogueQuestion.fromJson(Json json)
    : sentence = _text(json['sentence'], 'sentence'),
      super(
        options: _strings(json, 'options'),
        answer: _text(json['answer'], 'answer'),
        explain: _explain(json),
      );
  @override
  Json toJson() => {..._fields('dialogue_question'), 'sentence': sentence};
}
