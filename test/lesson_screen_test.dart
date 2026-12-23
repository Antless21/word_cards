import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/course_path.dart';
import 'package:word_cards/repository.dart' as vocabulary;
import 'package:material_ui/material_ui.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/lesson_screen.dart';
import 'package:word_cards/lesson_controller.dart';
import 'package:word_cards/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Lesson lesson;
  late Course course;
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });
  setUpAll(() async {
    await vocabulary.repository.load();
    course = await CourseRepository().load();
    lesson = course.units.first.lessons.first;
  });

  Future<void> tap(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label));
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  Future<void> show(WidgetTester t, {List<Exercise>? exercises, bool dark = false}) async {
    t.view.physicalSize = const Size(360, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: LessonScreen(
          lesson: exercises == null
              ? lesson
              : Lesson(
                  id: 'test',
                  title: 'Тест',
                  unit: lesson.unit,
                  introWords: lesson.introWords,
                  exercises: exercises,
                ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final dark in [true, false]) {
    testWidgets('Выбор отличается от результата, тёмная тема = $dark', (t) async {
      await show(t, dark: dark);
      final palette = dark ? AppColors.dark : AppColors.light;
      void check(String label, Color text, Color fill) {
        final option = find.text(label);
        expect(t.widget<Text>(option).style!.color, text);
        final parent = find.ancestor(of: option, matching: find.byType(AnimatedContainer));
        final box = t.widget<AnimatedContainer>(parent.first).decoration! as BoxDecoration;
        expect(box.color, fill);
      }

      await tap(t, 'кофе');
      check('кофе', palette.primary, palette.selected);
      await tap(t, 'Проверить');
      check('кофе', palette.error, palette.errorSurface);
      check('вода', palette.success, palette.successSurface);
    });
  }

  testWidgets('Вход из курса и подтверждение выхода кнопкой и системной командой', (t) async {
    final repo = CourseRepository(reader: (_) async => jsonEncode(course));
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: CourseScreen(repository: repo),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, 'В кафе');
    await tap(t, 'К заданиям');
    await tap(t, 'вода');
    await t.tap(find.byTooltip('Закрыть урок'));
    await t.pumpAndSettle();
    expect(find.text('Выйти из урока?'), findsOneWidget);
    await tap(t, 'Продолжить');
    expect(
      t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Проверить')).onPressed,
      isNotNull,
    );
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, 'Выйти');
    expect(find.text('Путь'), findsOneWidget);
  });

  testWidgets('Все пять заданий, смена выбора, объяснение, Enter и результат', (t) async {
    await show(t);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    for (final name in ['кофе', 'стакан', 'вода', 'хлеб']) {
      expect(find.text(name), findsOneWidget);
    }
    await tap(t, 'кофе');
    await tap(t, 'вода');
    await tap(t, 'Проверить');
    expect(find.text('Верно!'), findsOneWidget);
    expect(find.text('Правильный ответ: вода'), findsOneWidget);
    expect(find.text(lesson.exercises.first.explain!), findsOneWidget);
    expect(t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 1 / 6);
    await tap(t, 'Дальше');
    await tap(t, 'хлеб');
    await tap(t, 'Проверить');
    await tap(t, 'Дальше');
    final gap = lesson.exercises.whereType<ClozeChoice>().single;
    await tap(t, 'coffee');
    expect(find.text('I drink coffee with milk.'), findsOneWidget);
    expect(find.text(gap.ru), findsNothing);
    await tap(t, 'Проверить');
    expect(find.text(gap.ru), findsOneWidget);
    await tap(t, 'Дальше');
    final context = lesson.exercises.whereType<ContextMeaning>().single;
    final phrase = t.widget<Text>(find.text(context.sentence)).textSpan! as TextSpan;
    final highlighted = phrase.children!.cast<TextSpan>().singleWhere(
      (s) => s.text == context.word,
    );
    expect(highlighted.style!.fontWeight, FontWeight.w800);
    await tap(t, 'стакан');
    await tap(t, 'Проверить');
    await tap(t, 'Дальше');
    final pairs = lesson.exercises.whereType<MatchPairs>().single.pairs;
    expect(pairs, hasLength(5));
    expect(find.text('Проверить'), findsNothing);
    for (final entry in pairs.entries) {
      await tap(t, entry.value);
      await tap(t, entry.key);
      expect(find.text(entry.key), findsNothing);
      expect(find.text(entry.value), findsNothing);
    }
    expect(find.text('Проверить'), findsNothing);
    expect(find.text('Верно!'), findsOneWidget);
    await tap(t, 'Дальше');
    final typed = lesson.exercises.whereType<ClozeTyped>().single;
    expect(find.text(typed.ru), findsNothing);
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(find.byType(TextField)).dy, lessThan(400));
    await t.enterText(find.byType(TextField), ' BRAD ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('Почти! Ответ засчитан'), findsOneWidget);
    expect(find.text('Правильный ответ: bread'), findsOneWidget);
    expect(find.text(typed.ru), findsOneWidget);
    await tap(t, 'Дальше');
    expect(find.text('Урок пройден'), findsOneWidget);
    expect(find.text('Ошибок: 0'), findsOneWidget);
  });

  testWidgets('Неправильный вариант, повтор того же задания и завершение без explain', (t) async {
    final ex = ChooseTranslation(
      word: 'cat',
      options: ['кот', 'дом', 'чай', 'вода'],
      answer: 'кот',
    );
    await show(t, exercises: [ex], dark: true);
    await tap(t, 'дом');
    await tap(t, 'Проверить');
    expect(find.text('Неверно'), findsOneWidget);
    expect(find.text('Правильный ответ: кот'), findsOneWidget);
    await tap(t, 'Дальше');
    expect(find.text('Повторение ошибок'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tap(t, 'кот');
    await tap(t, 'Проверить');
    await tap(t, 'Дальше');
    expect(find.text('Ошибок: 1'), findsOneWidget);
  });

  testWidgets('Неверная пара красная одну секунду, после исправления упражнение повторяется', (
    t,
  ) async {
    final pairs = lesson.exercises.whereType<MatchPairs>().single;
    await show(t, exercises: [pairs]);
    await tap(t, 'water');
    await t.tap(find.text('хлеб'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    Color? ink(String label) => t.widget<Text>(find.text(label)).style!.color;
    expect(ink('water'), AppTheme.light.colorScheme.error);
    expect(ink('хлеб'), AppTheme.light.colorScheme.error);
    await t.pump(const Duration(milliseconds: 101));
    expect(ink('water'), isNot(AppTheme.light.colorScheme.error));
    for (final item in pairs.pairs.entries) {
      await tap(t, item.key);
      await tap(t, item.value);
    }
    expect(find.text('Проверить'), findsNothing);
    expect(find.text('Есть ошибки в парах'), findsOneWidget);
    await tap(t, 'Дальше');
    expect(find.text('Повторение ошибок'), findsOneWidget);
    expect(find.text('Собрано: 0 из 5'), findsOneWidget);
  });

  test('Только ввод допускает опечатку, близкий вариант кнопки остаётся неверным', () {
    final c = LessonController(
      Lesson(
        id: 'test',
        title: 'test',
        unit: lesson.unit,
        introWords: lesson.introWords,
        exercises: [
          ChooseTranslation(
            word: 'cat',
            options: ['кошка', 'мошка', 'кит', 'коза'],
            answer: 'кошка',
          ),
          const ClozeTyped(sentence: '___', ru: 'кошка', answer: 'кошка'),
        ],
      ),
    );
    expect(c.submit('мошка').correct, isFalse);
    c.next();
    expect(c.submit('коша').almost, isTrue);
    expect(c.errors, 1);
    c.dispose();
  });
}
