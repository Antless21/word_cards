import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_path.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/lesson_controller.dart';
import 'package:word_cards/lesson_plan.dart';
import 'package:word_cards/repository.dart' as vocabulary;
import 'package:word_cards/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Unit> units;
  setUpAll(() async {
    await vocabulary.repository.load();
    units = (await CourseRepository().load()).units.where((u) => u.lessons.first.grammar).toList();
  });
  test('Все уроки грамматики и контрольные можно пройти', () {
    final lessons = units.expand((u) => u.lessons).toList();
    expect(lessons.where((l) => l.grammar), hasLength(19));
    final seen = <String>{};
    for (final l in lessons) {
      if (l.exam) {
        final exam = buildExam(l, lessons);
        expect(exam.exercises.map(prompt).toSet(), hasLength(l.questionCount));
      } else {
        expect(l.exercises, hasLength(8));
        expect(l.exercises.map((e) => e.runtimeType).toSet(), {
          ChooseForm,
          FixMistake,
          BuildSentence,
        });
        final examples = l.explanation.whereType<RuleExamples>().single.items;
        expect(examples, hasLength(3));
        for (final i in examples) {
          expect(seen.add(i.en), isTrue, reason: i.en);
        }
        final controller = LessonController(l);
        for (final e in l.exercises) {
          final sentences = switch (e) {
            ChooseForm() => [e.sentence.replaceFirst('___', e.answer)],
            BuildSentence() => e.answers,
            _ => [e.answer.toString()],
          };
          for (final s in sentences) {
            expect(seen.add(s), isTrue, reason: s);
          }
          expect(exerciseWord(e), isNull);
          expect(controller.submit(e is BuildSentence ? e.answers.last : e.answer).correct, isTrue);
          controller.next();
        }
        expect(controller.finished, isTrue);
        expect(controller.stars(), 3);
        controller.dispose();
      }
    }
  });
  test('Порядок слов проверяется с учётом всех ответов и повторов', () {
    final task = units[1].lessons.first.exercises.whereType<BuildSentence>().first;
    expect(task.accepts('on Sundays we play football'), isTrue);
    expect(task.accepts('we play football on Sundays'), isTrue);
    expect(task.accepts('we football play on Sundays'), isFalse);
    expect(
      () => BuildSentence.fromJson({
        ...task.toJson(),
        'words': [...task.words, 'we'],
      }),
      throwsFormatException,
    );
  });
  testWidgets('Путь → объяснение → выбор → исправление → сборка с отменой', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    t.view.physicalSize = const Size(360, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final repo = CourseRepository(
      reader: (_) async => jsonEncode(Course(id: 'test', title: 'Тест', units: units)),
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: CourseScreen(repository: repo),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final finder = find.text(label);
      await t.ensureVisible(finder);
      await t.tap(finder);
      await t.pumpAndSettle();
    }

    final l = units.first.lessons.first;
    await tap(l.title);
    await t.scrollUntilVisible(find.text('Запомни'), 200);
    await t.pumpAndSettle();
    expect(find.text('К заданиям').hitTestable(), findsOneWidget);
    await tap('К заданиям');
    for (final e in l.exercises) {
      if (e is BuildSentence) {
        await tap(e.words.first);
        await tap(e.words.first);
        for (final word in e.words) {
          await tap(word);
        }
      } else {
        await tap(e.answer.toString());
      }
      await tap('Проверить');
      expect(find.text('Верно!'), findsOneWidget);
      if (e != l.exercises.last) await tap('Дальше');
    }
    expect(t.takeException(), isNull);
  });
}
