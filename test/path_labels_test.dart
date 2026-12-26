import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_path.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/learning_progress.dart';
import 'package:word_cards/repository.dart' as vocabulary;
import 'package:word_cards/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Course source;
  setUpAll(() async {
    await (FontLoader('Inter')..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
    await vocabulary.repository.load();
    source = await CourseRepository().load();
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('Путь на 320 px при масштабе $scale сохраняет отступы заголовка и метки', (
      t,
    ) async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      t.view.physicalSize = const Size(320, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final lessons = source.units.first.lessons;
      await ProgressStore().complete(lessons.first.id, 3);
      final repo = CourseRepository(reader: (_) async => jsonEncode(source));
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: CourseScreen(repository: repo),
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump();
      await t.pump(Motion.pulse ~/ 2);
      final title = t.getRect(find.text('Путь'));
      final tabs = t.getRect(find.byType(SegmentedButton<bool>));
      final xp = t.getRect(find.text('30 XP'));
      final badge = find
          .ancestor(of: find.text('Начать'), matching: find.byType(DecoratedBox))
          .first;
      final tile = find.byKey(ValueKey('lesson-${lessons[1].id}'));
      // Measure at both extremes of the vertical pulse.
      for (int i = 0; i < 2; i++) {
        final label = t.getRect(badge);
        final rect = t.getRect(tile);
        expect(label.bottom, lessThanOrEqualTo(rect.top - Spacing.sm + .01));
        await t.pump(Motion.pulse ~/ 2);
      }
      final heading = t.getRect(find.textContaining('Раздел 1').first);
      expect(heading.top, greaterThan(tabs.bottom));
      expect(title.top, greaterThanOrEqualTo(Spacing.sm));
      expect(title.bottom, lessThanOrEqualTo(tabs.top - Spacing.sm));
      expect(title.right, lessThan(xp.left));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  for (final (width, scale) in [(390.0, 1.0), (320.0, 1.5)]) {
    testWidgets('Подписи уроков переносятся целыми словами при ширине $width', (t) async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      t.view.physicalSize = Size(width, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      for (final unit in source.units) {
        final course = Course(id: source.id, title: source.title, units: [unit]);
        final repo = CourseRepository(reader: (_) async => jsonEncode(course));
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
                child: CourseScreen(key: ValueKey(unit.id), repository: repo),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        for (final lesson in unit.lessons.where((e) => !e.exam)) {
          final title = lesson.title;
          final label = find.text(title);
          expect(label, findsOneWidget);
          final paragraph = t.renderObject<RenderParagraph>(label);
          expect(paragraph.didExceedMaxLines, isFalse, reason: title);
          for (final match in RegExp(r'\S+').allMatches(title)) {
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: match.start, extentOffset: match.end),
            );
            expect(boxes.map((b) => b.top).toSet(), hasLength(1), reason: title);
          }
        }
      }
    });
  }
}
