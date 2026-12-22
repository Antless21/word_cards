import 'package:flutter_test/flutter_test.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/lesson_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Lesson> lessons;
  late LessonController controller;
  setUpAll(() async {
    lessons = (await CourseRepository().load()).units.first.lessons;
  });
  setUp(() {
    controller = LessonController(lessons.first);
  });
  tearDown(() => controller.dispose());

  test('Все уроки можно пройти без ошибок, все типы заданий принимают ответы', () {
    for (final lesson in lessons) {
      final c = LessonController(lesson);
      for (final exercise in lesson.exercises) {
        expect(c.current, same(exercise));
        final result = c.submit(exercise.answer);
        expect(result.correct, isTrue);
        expect(result.isRetry, isFalse);
        expect(result.explanation, exercise.explain);
        c.next();
      }
      expect(c.finished, isTrue);
      expect(c.mistakes, isEmpty);
      expect(c.stars(), 3);
      c.dispose();
    }
  });

  test('next до ответа не пропускает задание, повторное нажатие не влияет на счёт', () {
    var updates = 0;
    controller.addListener(() => updates++);
    final first = controller.current!;
    controller.next();
    expect(updates, 0);
    final result = controller.submit('хлеб');
    expect(controller.result, same(result));
    expect(result.expected, 'вода');
    expect(result.correct, isFalse);
    expect(controller.submit('вода'), same(result));
    expect(controller.current, same(first));
    expect(controller.errors, 1);
    expect(updates, 1);
    controller.next();
    expect(updates, 2);
    expect(controller.result, isNull);
    expect(controller.queue, hasLength(5));
  });

  for (final mistakes in [1, 2, 3, 6]) {
    test('$mistakes ошибок, по одному повтору в исходном порядке', () {
      final exercises = lessons.first.exercises;
      final failed = exercises.skip(exercises.length - mistakes).toList();
      for (final e in exercises) {
        controller.submit(failed.contains(e) ? 'не знаю' : e.answer);
        controller.next();
      }
      expect(controller.mistakes, failed);
      expect(controller.queue, failed);
      expect(controller.reviewing, isTrue);
      for (final e in failed) {
        expect(controller.current, same(e));
        final result = controller.submit(e.answer);
        expect(result.isRetry, isTrue);
        expect(result.correct, isTrue);
        controller.next();
      }
      expect(controller.current, isNull);
      expect(controller.finished, isTrue);
      expect(controller.errors, mistakes);
      expect(controller.stars(), mistakes <= 2 ? 2 : 1);
    });
  }

  test('Повторная ошибка влияет на звёзды, но третьего показа нет', () {
    for (final e in lessons.first.exercises) {
      controller.submit(e is ChooseTranslation ? 'ошибка' : e.answer);
      controller.next();
    }
    expect(controller.errors, 2);
    controller.submit('ошибка');
    controller.next();
    controller.submit(controller.current!.answer);
    controller.next();
    expect(controller.mistakes, hasLength(2));
    expect(controller.errors, 3);
    expect(controller.stars(), 1);
    expect(controller.finished, isTrue);
    controller.next();
    expect(controller.queue, isEmpty);
    expect(() => controller.submit('чай'), throwsStateError);
  });

  test('Учитывает пробелы, регистр и е/ё, проверяет контекст и ввод с клавиатуры', () {
    final c = LessonController(lessons.singleWhere((lesson) => lesson.id == 'u1_l2'));
    expect(c.submit(' МЕД ').correct, isTrue);
    c.next();
    expect(c.submit('egg').correct, isTrue);
    c.next();
    expect(c.submit('оранжевый цвет').correct, isFalse);
    c.next();
    expect(
      c.submit({
        'HONEY': 'мед',
        'egg': 'яйцо',
        'tea': ' ЧАЙ ',
        'orange': 'апельсин',
        'apple': 'яблоко',
      }).correct,
      isTrue,
    );
    c.next();
    expect(c.submit(' TeA ').correct, isTrue);
    c.next();
    expect(c.submit('sugar').correct, isFalse);
    c.dispose();
  });

  test('Пары проверяются целиком, без лишних или перепутанных значений', () {
    final pairs = lessons.first.exercises.whereType<MatchPairs>().single;
    for (final input in [
      {'water': 'вода'},
      {...pairs.pairs, 'glass': 'хлеб', 'bread': 'стакан'},
      {...pairs.pairs, 'tea': 'чай'},
      {...pairs.pairs, 'coffee': 42},
      'вода',
    ]) {
      final c = LessonController(
        Lesson(
          id: 'pairs',
          title: 'Пары',
          unit: 'food_drinks',
          introWords: lessons.first.introWords,
          exercises: [pairs],
        ),
      );
      expect(c.submit(input).correct, isFalse);
      c.next();
      expect(c.submit(pairs.answer).correct, isTrue);
      c.next();
      expect(c.finished, isTrue);
      c.dispose();
    }
  });
}
