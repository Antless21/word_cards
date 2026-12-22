import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Читает курс из Flutter assets один раз и сохраняет все поля JSON', () async {
    var reads = 0;
    final repo = CourseRepository(
      reader: (path) {
        reads++;
        expect(path, 'assets/course/course.json');
        return rootBundle.loadString(path);
      },
    );
    final courses = await Future.wait([repo.load(), repo.load()]);
    final course = await repo.load();
    expect(reads, 1);
    expect(courses.first, same(course));
    final json = jsonDecode(await rootBundle.loadString(CourseRepository.path));
    expect(jsonDecode(jsonEncode(course)), json);
    expect(Course.fromJson(course.toJson()).toJson(), json);
  });

  test('После ошибки загрузку можно повторить', () async {
    var reads = 0;
    final repo = CourseRepository(
      reader: (path) async {
        if (++reads == 1) return '[]';
        return rootBundle.loadString(path);
      },
    );
    await expectLater(repo.load(), throwsFormatException);
    expect((await repo.load()).units, isNotEmpty);
  });

  test('Уроки и задания опираются на слова A1 из темы «Еда и напитки»', () async {
    final words = WordRepository();
    await words.load();
    final unit = (await CourseRepository().load()).units.first;
    expect(unit.lessons.map((lesson) => lesson.id), [
      'u1_l1',
      'u1_l2',
      'u1_l3',
      'food_drinks_test',
    ]);
    for (final lesson in unit.lessons.where((l) => !l.exam)) {
      final clozeLesson = lesson.id == 'u1_l3';
      expect(lesson.introWords, hasLength(clozeLesson ? 10 : 5));
      expect(lesson.exercises, hasLength(clozeLesson ? 10 : 6));
      final intro = <String, List<String>>{};
      for (final id in lesson.introWords) {
        final word = words.wordById(id)!;
        expect(word.level, 'A1');
        expect(word.topics, contains(unit.id));
        expect(word.examples, isNotEmpty);
        intro[word.en.first] = word.ru;
      }
      if (clozeLesson) {
        expect(lesson.exercises, everyElement(isA<ClozeChoice>()));
        expect(lesson.exercises.map((e) => e.answer).toSet(), intro.keys.toSet());
      } else {
        expect(lesson.exercises.map((e) => e.runtimeType).toSet(), {
          ChooseTranslation,
          ClozeChoice,
          ClozeTyped,
          ContextMeaning,
          MatchPairs,
        });
      }
      for (final e in lesson.exercises) {
        expect(e.explain, isNotEmpty);
        switch (e) {
          case TrapChoice() ||
              DialogueQuestion() ||
              ListenChoose() ||
              ListenType() ||
              ChooseForm() ||
              FixMistake() ||
              BuildSentence():
            fail('Ожидалось лексическое задание');
          case ChooseTranslation():
            expect(e.options, hasLength(4));
            expect(e.options.where(intro[e.word]!.contains), [e.answer]);
          case ContextMeaning():
            expect(intro[e.word], contains(e.answer));
          case ClozeChoice() || ClozeTyped():
            expect(intro, contains(e.answer));
          case MatchPairs(:final pairs):
            expect(pairs.keys.toSet(), intro.keys.toSet());
            for (final item in pairs.entries) {
              expect(intro[item.key], contains(item.value));
            }
        }
      }
    }
  });

  test('Нельзя загрузить неизвестное задание, повтор ответа или неверный пропуск', () {
    for (final invalid in <Json>[
      {'type': 'unknown'},
      {
        'type': 'choose_translation',
        'word': 'honey',
        'options': ['мёд', ' МЕД '],
        'answer': 'мёд',
      },
      {
        'type': 'choose_translation',
        'word': 'egg',
        'options': ['чай', 'вода'],
        'answer': 'яйцо',
      },
      {
        'type': 'context_meaning',
        'word': 'tea',
        'sentence': 'A team.',
        'options': ['чай', 'кофе'],
        'answer': 'чай',
      },
      {'type': 'cloze_typed', 'sentence': 'No gap.', 'ru': 'Нет пропуска', 'answer': 'tea'},
      {
        'type': 'cloze_choice',
        'sentence': '___ or ___',
        'ru': 'чай или кофе',
        'answer': 'tea',
        'options': ['tea', 'coffee'],
      },
      {
        'type': 'match_pairs',
        'pairs': {'one': 'один', 'two': 'один'},
      },
    ]) {
      expect(() => Exercise.fromJson(invalid), throwsFormatException, reason: invalid.toString());
    }
  });

  test('Пояснение необязательно', () {
    final json = {
      'type': 'cloze_typed',
      'sentence': 'I like ___.',
      'ru': 'Я люблю чай.',
      'answer': 'tea',
    };
    expect(Exercise.fromJson(json).toJson(), json);
  });
}
