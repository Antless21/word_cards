import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/about_repository.dart';
import 'package:word_cards/main.dart';
import 'package:word_cards/settings_service.dart';
import 'package:word_cards/sources.dart';
import 'package:word_cards/support.dart';
import 'package:word_cards/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppInfo info;
  late FaqEntry first;
  setUpAll(() async {
    info = await aboutRepository.info;
    await aboutRepository.privacy;
    first = (await aboutRepository.faq).first;
    await aboutRepository.releases;
    await rootBundle.loadString('assets/sources.json');
    await rootBundle.loadString('assets/fonts/OFL.txt');
  });
  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => [],
    );
    await settings.load();
  });

  test('Версия и контакт из ресурсов, все разделы заполнены', () async {
    expect(await rootBundle.loadString('pubspec.yaml'), contains('version: ${info.version}'));
    expect((await aboutRepository.releases).first.version, info.version);
    expect(await aboutRepository.privacy, contains(info.contact));
    expect((await aboutRepository.faq).length, greaterThanOrEqualTo(7));
    for (final item in await aboutRepository.faq) {
      expect(item.question.trim(), isNotEmpty);
      expect(item.answer.trim(), isNotEmpty);
    }
  });

  test('История отсортирована, номер сборки скрыт, адрес берётся из конфига', () async {
    final repo = AboutRepository(
      reader: (path) async => switch (path) {
        'assets/config.json' => '{"contact":"example+app@example.org"}',
        'pubspec.yaml' => 'version: 1.2.3+55',
        'assets/changelog.json' => '[{"version":"1","date":"2026-01-01","changes":["a"]},{"version":"2","date":"2026-02-01","changes":["b"]}]',
        _ => throw ArgumentError(path),
      },
    );
    expect((await repo.releases).map((r) => r.version), ['2', '1']);
    final mail = feedbackUri(await repo.info, 'Веб (macOS)');
    expect(mail.scheme, 'mailto');
    expect(mail.path, 'example+app@example.org');
    expect(mail.queryParameters['subject'], contains('Английские карточки'));
    expect(
      mail.queryParameters['body'],
      contains('Версия приложения: 1.2.3\r\nПлатформа: Веб (macOS)'),
    );
    expect(mail.query, isNot(contains('+')));
  });

  Future<void> start(WidgetTester t, {bool narrow = false}) async {
    t.view.physicalSize = narrow ? const Size(320, 640) : const Size(420, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: narrow ? AppTheme.light : AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(narrow ? 1.5 : 1)),
          child: child!,
        ),
        home: const SettingsScreen(),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('О приложении'), 230);
    await t.ensureVisible(find.text('О приложении'));
    await t.pumpAndSettle();
    await t.tap(find.text('О приложении'));
    await t.pump();
    await t.runAsync(() async => aboutRepository.info);
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label);
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(f, 140, scrollable: find.byType(Scrollable).first);
    }
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pump();
    await t.runAsync(() async {
      await aboutRepository.faq;
      await aboutRepository.releases;
      await aboutRepository.privacy;
      await rootBundle.loadString('assets/sources.json');
      await rootBundle.loadString('assets/fonts/OFL.txt');
    });
    await t.pumpAndSettle();
  }

  for (final narrow in [false, true]) {
    testWidgets('Настройки → О приложении, шесть разделов, узкий экран $narrow', (t) async {
      await start(t, narrow: narrow);
      expect(find.text(info.name), findsOneWidget);
      expect(find.text('Версия ${info.version}'), findsOneWidget);
      Future<void> back() async {
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.text('О приложении'), findsOneWidget);
      }

      await tap(t, 'Как это работает');
      await tap(t, first.question);
      expect(find.text(first.answer), findsOneWidget);
      await back();
      await tap(t, 'Данные и резервная копия');
      await t.scrollUntilVisible(find.text('Экспорт прогресса'), 160);
      await t.scrollUntilVisible(find.text('Импорт прогресса'), 160);
      await back();
      await tap(t, 'Источники и лицензии');
      expect(find.byType(SourceLink), findsWidgets);
      await back();
      await tap(t, 'Политика конфиденциальности');
      await t.scrollUntilVisible(
        find.text('Политика конфиденциальности GitHub'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        t
            .widget<SourceLink>(
              find.widgetWithText(SourceLink, 'Политика конфиденциальности GitHub'),
            )
            .address,
        startsWith('https://docs.github.com/'),
      );
      await back();
      await tap(t, 'Что нового');
      expect(find.text('Версия ${info.version}'), findsOneWidget);
      await back();
      await tap(t, 'Обратная связь');
      await t.scrollUntilVisible(
        find.text('Написать нам'),
        130,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(t, 'Сообщить об ошибке');
      await t.tap(find.text('Неверный перевод'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'bank — берег');
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect((await readReports()).single['comment'], 'bank — берег');
    });
  }
}
