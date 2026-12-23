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
