import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/backup.dart';
import 'package:word_cards/course.dart';
import 'package:word_cards/course_path.dart';
import 'package:word_cards/course_repository.dart';
import 'package:word_cards/lesson_plan.dart';
import 'package:word_cards/lesson_screen.dart';
import 'package:word_cards/main.dart';
import 'package:word_cards/motivation.dart';
import 'package:word_cards/onboarding.dart';
import 'package:word_cards/practice_content.dart';
import 'package:word_cards/quest_service.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/settings_service.dart';
import 'package:word_cards/support.dart';
import 'package:word_cards/theme.dart';
import 'package:word_cards/word_store.dart';
import 'package:word_cards/learning_progress.dart';
import 'package:word_cards/game_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Course course;
  setUpAll(() async {
    await repository.load();
    course = await CourseRepository().load();
  });
  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => [],
    );
    await settings.load();
    await quests.initialize(
      achievements: [
        Achievement.fromJson({
          'id': 'ten',
          'metric': 'right',
          'target': 10,
          'title': 'Десятка',
          'description': 'Дай десять верных ответов',
        }),
      ],
    );
  });
  test('Все разделы имеют задания, слова и контрольные без повторов', () async {
    final groups = course.units.where((u) => !u.lessons.first.grammar);
    expect(groups.length, 9);
    for (final u in groups) {
      expect(u.lessons.last.exam, isTrue);
      final exam = buildExam(u.lessons.last, u.lessons);
      expect(exam.exercises.map(prompt).toSet().length, exam.questionCount);
      for (final l in u.lessons.where((l) => !l.exam)) {
        for (final id in l.introWords) {
          expect(repository.wordById(id)!.topics, contains(u.id), reason: id);
        }
      }
    }
    expect((await practiceContent.dialogues()).length, 8);
    final phrases = await practiceContent.phrases();
    expect(phrases.length, 67);
    final penPal = phrases.singleWhere((p) => p.en == 'pen pal').toCard();
    expect(penPal.ru, ['друг по переписке']);
    expect(penPal.examples.single.en, contains('pen pal'));
    expect(penPal.examples.single.source?['enAuthor'], 'Amastan');
  });
  test('Копия JSON восстанавливает приложение и не затрагивает чужие ключи', () async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString('other', 'keep');
    await prefs.setString(
      dictionaryKey,
      jsonEncode([const DictionaryEntry('x', 'water', 'вода', 'заметка')]),
    );
    await prefs.setString(
      personalTopicsKey,
      jsonEncode([
        const Topic('custom_x', 'Дом', '🏠', members: {'personal:x'}),
      ]),
    );
    await settings.update(goal: 'Работа', target: 5);
    await GameStore().saveAudio(25);
    await GameStore().savePairs(14, 15000);
    await WordStore.record(repository.wordById('water_n')!, true);
    await ProgressStore().complete('work_1', 2);
    final copy = UserBackup.parse((await UserBackup.capture()).encode());
    expect(copy.xp, (await ProgressStore().load()).totalXp);
    expect(copy.streak, 1);
    await prefs.remove(progressKey);
    await prefs.remove(dictionaryKey);
    await prefs.remove(wordProgressKey);
    await copy.restore();
    expect((await UserBackup.capture()).data, copy.data);
    expect(await prefs.getString('other'), 'keep');
    expect((await readDictionary(prefs)).first.note, 'заметка');
    expect((await WordStore.load())['water_n']!.correct, 1);
    expect((await GameStore().records()).audio, 25);
    expect((await readCustomTopics()).single.members, contains('personal:x'));
  });
  test('Слияние берёт свежую запись, сохраняет остальные и не удваивает XP', () async {
    final p = SharedPreferencesAsync();
    await p.setString(
      dictionaryKey,
      jsonEncode([const DictionaryEntry('x', 'water', 'вода', 'раньше', updatedAt: '2026-01-01')]),
    );
    await ProgressStore().complete('travel_1', 3);
    final old = await UserBackup.capture();
    await p.setString(
      dictionaryKey,
      jsonEncode([
        const DictionaryEntry('x', 'water', 'вода', 'позже', updatedAt: '2026-01-03'),
        const DictionaryEntry('z', 'house', 'дом', ''),
      ]),
    );
    final recent = await UserBackup.capture();
    for (final merged in [old.merge(recent), recent.merge(old)]) {
      await merged.restore();
      final entries = await readDictionary(p);
      expect(entries, hasLength(2));
      expect(entries.first.note, 'позже');
      expect(merged.xp, old.xp);
    }
  });
  test('Импорт отклоняет другую версию, чужие ключи и повреждённые записи', () async {
    final b = jsonDecode((await UserBackup.capture()).encode()) as Map;
    for (final obj in [
      {},
      {...b, 'version': 55},
      {
        ...b,
        'data': {'alien': 0},
      },
      {
        ...b,
        'data': {
          dictionaryKey: [{}],
        },
      },
      {
        ...b,
        'data': {
          SettingsService.key: {'minutes': 9000},
        },
      },
    ]) {
      expect(() => UserBackup.parse(jsonEncode(obj)), throwsFormatException);
    }
  });

  Future<void> mount(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: page,
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label).first;
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('Две дорожки, первый урок грамматики без лексики и порядок под цель', (t) async {
    await settings.update(goal: 'Путешествия');
    await mount(
      t,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: CourseScreen(
            repository: CourseRepository(reader: (_) async => jsonEncode(course)),
          ),
        ),
      ),
    );
    expect(find.text('В аэропорту'), findsOneWidget);
    await tap(t, 'Грамматика');
    final first = course.units.firstWhere((u) => u.lessons.first.grammar).lessons.first;
    await t.scrollUntilVisible(
      find.text(first.title),
      150,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 5,
    );
    expect(t.widget<InkWell>(find.byKey(ValueKey('lesson-${first.id}'))).onTap, isNotNull);
    await tap(t, first.title);
    expect(find.text('К заданиям'), findsOneWidget);
  });
  testWidgets('Прогресс онбординга остаётся на месте', (t) async {
    await mount(t, const Onboarding());
    final progress = find.byType(LinearProgressIndicator);
    final top = t.getTopLeft(progress).dy;
    for (var i = 1; i < 4; i++) {
      await tap(t, 'Дальше');
      expect(t.getTopLeft(progress).dy, top);
    }
  });
  testWidgets('Закрытое достижение показывает счётчик', (t) async {
    await quests.answer(true);
    await mount(t, const AchievementsScreen());
    expect(find.text('1 из 10'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, .1);
  });
  testWidgets('Словарь сохраняет связь статуса, сортировки и редактирования', (t) async {
    const a = DictionaryEntry('z', 'zoo', 'зоопарк', '');
    await SharedPreferencesAsync().setString(
      dictionaryKey,
      jsonEncode([a, const DictionaryEntry('a', 'air', 'воздух', '')]),
    );
    await WordStore.record(a.toCard(), true);
    await mount(t, const DictionaryPage());
    expect(find.text('Учу'), findsOneWidget);
    await tap(t, 'Сначала новые');
    await tap(t, 'По алфавиту');
    expect(t.getTopLeft(find.text('air')).dy, lessThan(t.getTopLeft(find.text('zoo')).dy));
  });
  testWidgets('Отчёт на карточке только после ответа, сохраняется локально', (t) async {
    await mount(
      t,
      WordCards(
        title: 'Тест',
        personal: false,
        deck: [repository.wordById('water_n')!],
        count: 1,
        fromEnglish: true,
      ),
    );
    expect(find.byType(ReportButton), findsNothing);
    await tap(t, 'Не знаю');
    await tap(t, 'Сообщить об ошибке');
    await tap(t, 'Ошибка в примере');
    await tap(t, 'Сохранить');
    final reports = await readReports();
    expect(reports.single['reason'], 'Ошибка в примере');
    expect(reports.single['details']['pos'], 'noun');
    expect(reports.single['details']['targetRu'], ['вода']);
    final batch = [
      ...reports,
      {...reports.single, 'id': 'another'},
    ];
    expect(jsonDecode(encodeReports(batch)), batch);
    await mount(t, const ReportsScreen());
    expect(find.text('Скачать JSON'), findsOneWidget);
    expect(find.text('Скопировать всё'), findsOneWidget);
  });
  testWidgets('На узком экране у каждого слова зона нажатия не менее 48', (t) async {
    final l = course.units.firstWhere((u) => u.lessons.first.grammar).lessons.first;
    final task = l.exercises.whereType<BuildSentence>().first;
    await mount(
      t,
      LessonScreen(
        lesson: Lesson(
          id: 'test',
          unit: 'a',
          title: 'Собери предложение',
          introWords: [],
          exercises: [task],
        ),
      ),
    );
    final rect = t.getSize(find.widgetWithText(OutlinedButton, task.words.first).first);
    expect(rect.shortestSide, greaterThanOrEqualTo(48));
  });
  testWidgets('Настройки и главная на узком экране', (t) async {
    await mount(t, const SettingsScreen());
    await t.scrollUntilVisible(find.text('Политика конфиденциальности'), 240);
    await mount(t, const MainMenu());
    await t.pumpAndSettle();
  });
}
