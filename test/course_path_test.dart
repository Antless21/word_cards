import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_path.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/learning_progress.dart';
import 'package:word_cards/isometric_tile.dart';
import 'package:word_cards/settings_service.dart';
import 'package:word_cards/lesson_intro.dart';
import 'package:word_cards/lesson_result.dart';
import 'package:word_cards/repository.dart' as vocabulary;
import 'package:word_cards/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Course source;
  setUpAll(() async {
    await vocabulary.repository.load();
    source = await CourseRepository().load();
  });
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  Future<void> tap(WidgetTester t, String label) async {
    if (find.text(label).evaluate().isEmpty) await t.scrollUntilVisible(find.text(label), -200);
    await t.ensureVisible(find.text(label));
    await t.pumpAndSettle();
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  // Make a two-unit fixture for the boundary and end-of-course transitions.
  Future<void> path(WidgetTester t, {bool split = false, bool motion = false}) async {
    t.view.physicalSize = const Size(340, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final units = source.units.first;
    final course = split
        ? Course(
            id: source.id,
            title: source.title,
            units: [
              for (final l in units.lessons.take(2))
                Unit(
                  id: l.id,
                  title: units.title,
                  lessons: [
                    Lesson(
                      id: l.id,
                      title: l.title,
                      unit: l.id,
                      introWords: l.introWords,
                      exercises: [l.exercises.first],
                    ),
                  ],
                ),
            ],
          )
        : source;
    final repo = CourseRepository(reader: (_) async => jsonEncode(course));
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: !motion),
            child: CourseScreen(repository: repo),
          ),
        ),
      ),
    );
    if (!motion) {
      await t.pumpAndSettle();
      return;
    }
    await t.pump();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump();
  }

  testWidgets('Путь останавливает свечение за экраном и возвращается к текущему уроку', (t) async {
    await path(t, motion: true);
    final list = t.widget<ListView>(find.byKey(const ValueKey('path-scroll'))).controller!;
    expect(t.binding.transientCallbackCount, 1);
    list.jumpTo(list.position.maxScrollExtent);
    await t.pumpAndSettle();
    expect(t.binding.transientCallbackCount, 0);
    await t.tap(find.text('К текущему уроку'));
    await t.pump();
    await t.pump(Motion.slow);
    await t.pump(Motion.slow);
    expect(list.offset, 0);
    expect(find.text('Начать'), findsOneWidget);
    expect(find.text('К текущему уроку'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Системное и сохранённое отключение движения не оставляют активных кадров', (
    t,
  ) async {
    await path(t);
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pumpWidget(const SizedBox());
    await settings.update(animations: false);
    addTearDown(() => settings.update(animations: true));
    await settings.load();
    expect(settings.animations, isFalse);
    await path(t, motion: true);
    expect(find.text('Начать'), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('Открытие следующего раздела воспроизводится один раз после урока', (t) async {
    await path(t, split: true, motion: true);
    await t.tap(find.text('В кафе'));
    await t.pump();
    await t.pump(Motion.slow);
    for (final label in ['К заданиям', 'вода', 'Проверить', 'Дальше']) {
      await tap(t, label);
    }
    await t.tap(find.byTooltip('Вернуться на путь'));
    await t.pump();
    await t.pump();
    await t.pump(Motion.normal);
    IsometricTile current() => t
        .widgetList<IsometricTile>(find.byType(IsometricTile))
        .singleWhere((v) => v.state == TileState.current);
    expect(current().id, 'u1_l2');
    expect(current().celebration!.value, lessThan(1));
    await t.pump(Motion.celebrate);
    await t.pump(Motion.slow);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(3));
    await t.pumpWidget(const SizedBox());
    await path(t, split: true, motion: true);
    expect(current().celebration, isNull);
    expect((await ProgressStore().load()).totalXp, 30);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Путь по центру широкого окна, заголовок и XP с отступами', (t) async {
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        builder: PageWidth.appBuilder,
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: CourseScreen(
              repository: CourseRepository(reader: (_) async => jsonEncode(source)),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final rect = t.getRect(find.byType(Scaffold));
    expect(rect.width, 600);
    expect(rect.center.dx, 720);
    expect(t.getTopRight(find.text('0 XP')).dx, lessThanOrEqualTo(rect.right - Spacing.lg));
    final heading = t.getRect(find.textContaining('Раздел 1'));
    expect(heading.top, greaterThan(t.getBottomLeft(find.byType(AppBar)).dy + Spacing.md));
    expect(heading.bottom, lessThan(t.getTopLeft(find.text(source.units.first.title)).dy));
  });

  testWidgets('Второй урок закрыт, карточки листаются и озвучивают выбранное слово', (t) async {
    final log = <MethodCall>[];
    const channel = MethodChannel('flutter_tts');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      log.add(call);
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await path(t);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('path-unit-food_drinks')),
        matching: find.byIcon(Icons.lock_rounded),
      ),
      findsNWidgets(2),
    );
    expect(
      t.getCenter(find.byIcon(Icons.local_cafe_rounded)).dx,
      lessThan(
        t
            .getCenter(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('path-unit-food_drinks')),
                    matching: find.byIcon(Icons.lock_rounded),
                  )
                  .first,
            )
            .dx,
      ),
    );
    await tap(t, 'За столом');
    expect(find.byType(LessonIntroScreen), findsNothing);
    await tap(t, 'За завтраком');
    expect(find.byType(LessonIntroScreen), findsNothing);
    await tap(t, 'В кафе');
    expect(find.text('water'), findsOneWidget);
    expect(find.text('вода'), findsOneWidget);
    expect(find.text('Can I have a glass of water?'), findsOneWidget);
    expect(find.text('Можно мне стакан воды?'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-290, 0));
    await t.pumpAndSettle();
    expect(find.text('2 из 5'), findsOneWidget);
    expect(find.text('coffee'), findsOneWidget);
    await t.tap(find.byTooltip('Озвучить слово'));
    await t.pumpAndSettle();
    expect(log.singleWhere((c) => c.method == 'speak').arguments.toString(), contains('coffee'));
    await t.tap(find.byTooltip('Предыдущее слово'));
    await t.pumpAndSettle();
    expect(find.text('1 из 5'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect((await ProgressStore().load()).stars, isEmpty);
  });

  testWidgets('Сохранение, повтор, новый раздел, конец пути и повторное открытие', (t) async {
    await path(t, split: true);
    await tap(t, 'В кафе');
    await tap(t, 'К заданиям');
    await tap(t, 'вода');
    await tap(t, 'Проверить');
    await tap(t, 'Дальше');
    expect(find.text('+30 XP'), findsOneWidget);
    expect(find.text('1 день'), findsOneWidget);
    expect(find.byType(LessonResultScreen), findsOneWidget);
    expect((await ProgressStore().load()).stars, {'u1_l1': 3});
    await tap(t, 'Повторить');
    expect(find.text('Задание 1 из 1'), findsOneWidget);
    await tap(t, 'кофе');
    await tap(t, 'Проверить');
    await tap(t, 'Дальше');
    await tap(t, 'вода');
    await tap(t, 'Проверить');
    await tap(t, 'Дальше');
    expect(find.text('+20 XP'), findsOneWidget);
    expect(find.text('Всего 50 XP'), findsOneWidget);
    await tap(t, 'Дальше');
    expect(find.text('За завтраком'), findsOneWidget);
    expect(find.text('tea'), findsOneWidget);
    await tap(t, 'К заданиям');
    await tap(t, 'мёд');
    await tap(t, 'Проверить');
    await tap(t, 'Дальше');
    expect(find.text('Всего 80 XP'), findsOneWidget);
    await tap(t, 'Дальше');
    expect(find.text('Путь'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    await t.pumpWidget(const SizedBox());
    await path(t);
    expect(find.text('80 XP'), findsOneWidget);
    expect(find.text('Уроки  2/3'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('path-unit-food_drinks')),
        matching: find.byIcon(Icons.lock_rounded),
      ),
      findsNothing,
    );
    expect((await ProgressStore().load()).stars, {'u1_l1': 3, 'u1_l2': 3});
  });

  testWidgets(
    'За столом открывается после одной звезды, проверяет 10 пропусков и возвращает ошибку',
    (t) async {
      final store = ProgressStore();
      await store.complete('u1_l1', 3);
      await store.complete('u1_l2', 1);
      await path(t);
      expect(find.text('Уроки  2/3'), findsOneWidget);
      await tap(t, 'За столом');
      expect(find.text('1 из 10'), findsOneWidget);
      expect(find.text('breakfast'), findsOneWidget);
      await tap(t, 'К заданиям');
      final lesson = source.units.first.lessons.singleWhere((l) => l.id == 'u1_l3');
      final tasks = lesson.exercises.cast<ClozeChoice>();
      for (final (i, task) in tasks.indexed) {
        expect(find.text('Задание ${i + 1} из 10'), findsOneWidget);
        expect(find.text('Вставь слово'), findsOneWidget);
        for (final option in task.options) {
          expect(find.text(option), findsOneWidget);
        }
        final choice = i == 0 ? 'bread' : task.answer;
        await tap(t, choice);
        expect(find.text(task.sentence.replaceFirst('___', choice)), findsOneWidget);
        expect(find.text(task.ru), findsNothing);
        expect(find.text(task.explain!), findsNothing);
        await tap(t, 'Проверить');
        expect(find.text(i == 0 ? 'Неверно' : 'Верно!'), findsOneWidget);
        expect(find.text('Правильный ответ: ${task.answer}'), findsOneWidget);
        expect(find.text(task.ru), findsOneWidget);
        expect(find.text(task.explain!), findsOneWidget);
        await tap(t, 'Дальше');
      }
      expect(find.text('Повторение ошибок'), findsOneWidget);
      expect(find.text('Задание 1 из 1'), findsOneWidget);
      expect((await store.load()).stars, {'u1_l1': 3, 'u1_l2': 1});
      await tap(t, 'water');
      await tap(t, 'Проверить');
      await tap(t, 'Дальше');
      expect(find.text('Ошибок: 1'), findsOneWidget);
      expect(find.text('+20 XP'), findsOneWidget);
      await t.tap(find.byTooltip('Вернуться на путь'));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView), const Offset(0, 800));
      await t.pumpAndSettle();
      expect(find.text('Уроки  3/3'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await path(t);
      expect(find.text('Уроки  3/3'), findsOneWidget);
      expect(find.text('60 XP'), findsOneWidget);
      expect((await ProgressStore().load()).stars, {'u1_l1': 3, 'u1_l2': 1, 'u1_l3': 2});
    },
  );

  testWidgets('Звёзды загораются по очереди и перерисовка не начисляет XP заново', (t) async {
    Widget result() => MaterialApp(
      home: LessonResultScreen(
        lessonId: 'demo',
        title: 'Пример',
        stars: 3,
        errors: 0,
        store: ProgressStore(),
        onNext: null,
        onRepeat: () {},
        onSaved: null,
      ),
    );
    await t.pumpWidget(result());
    double scale(int i) =>
        t.widget<Transform>(find.byKey(ValueKey('star-$i'))).transform.entry(0, 0);
    await t.pump(const Duration(milliseconds: 180));
    expect(scale(0), greaterThan(0));
    expect(scale(1), 0);
    await t.pump(const Duration(milliseconds: 260));
    expect(scale(1), greaterThan(0));
    expect(scale(2), 0);
    await t.pumpAndSettle();
    expect(scale(2), 1);
    await t.pumpWidget(result());
    await t.pumpAndSettle();
    expect((await ProgressStore().load()).totalXp, 30);
  });
}
