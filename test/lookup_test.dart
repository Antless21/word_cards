import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/lookup.dart';
import 'package:word_cards/main.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/training.dart';
import 'package:word_cards/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repository.load);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => [],
    );
  });

  test('Читаются только индексы нужных букв и одна часть словаря', () async {
    final reads = <String>[];
    final repo = LookupRepository(
      reader: (path) async {
        reads.add(path);
        return rootBundle.loadString(path);
      },
    );
    expect(reads, isEmpty);
    expect((await repo.search('  HOME ')).first.en, 'home');
    await repo.search('hom');
    expect(reads, hasLength(1));
    expect((await repo.search('жилье')).map((h) => h.en), contains('home'));
    expect((await repo.article('Home')).first.enSynonyms, contains('dwelling'));
    await repo.article('home');
    expect(reads, hasLength(3));
    expect(await repo.search('!'), isEmpty);
    expect(await repo.search(''), isEmpty);
  });

  test('После ошибки загрузку можно повторить, одновременные запросы объединяются', () async {
    var count = 0;
    final repo = LookupRepository(
      reader: (path) async {
        if (++count == 1) throw StateError('offline');
        return rootBundle.loadString(path);
      },
    );
    await expectLater(repo.article('work'), throwsStateError);
    final replies = await Future.wait([repo.article('work'), repo.article('Work')]);
    expect(replies.every((s) => s.isNotEmpty), isTrue);
    expect(count, 2);
  });

  test('20 000 заголовков, все учебные слова, лимиты и основной перевод', () async {
    final keys = <String>{};
    for (var i = 0; i < 128; i++) {
      final map = jsonDecode(await rootBundle.loadString('assets/lookup/a$i.json')) as Map;
      for (final entry in map.entries) {
        expect(keys.add(entry.key), isTrue);
        for (final row in entry.value) {
          expect((row[1] as List).length, inInclusiveRange(1, 5));
          expect((row[2] as List).length, lessThanOrEqualTo(4));
        }
      }
    }
    expect(keys, hasLength(20000));
    expect(repository.words().every((w) => keys.contains(normalize(w.en.first))), isTrue);
    expect(repository.wordById('home_n')!.ru.first, 'дом');
    expect(repository.wordById('home_adv')!.ru.first, 'домой');
    expect((await lookup.search('pal')).first.ru, 'приятель');
  });

  test('По части речи с повтором без ошибки и сохранением ключа прогресса', () async {
    final w = repository.wordById('home_n')!;
    final stats = <String, WordStats>{};
    final r = TrainingRound([w], stats, count: 1, translations: repository.translations);
    final extra = await lookup.forCard((word: w, sense: r.target, fromEnglish: true));
    expect(r.submit('домой', extra: extra), isFalse);
    expect(stats, isEmpty);
    expect(r.submit(' СРЕДА   ОБИТАНИЯ ', extra: extra), isTrue);
    expect(r.result!.alternative, isTrue);
    expect(r.result!.mainAnswer, 'дом');
    expect(stats.keys, [w.statsKey(true)]);
    expect(stats.values.single.correct, 1);
  });

  test('Обратный поиск проверяет часть речи и конкретное значение', () async {
    final w = repository.wordById('light_n')!;
    final sense = w.senses.firstWhere((s) => s.ru.contains('лёгкий'));
    final extra = await lookup.forCard((word: w, sense: sense, fromEnglish: false));
    final answers = repository.translations.answers(w, false, target: sense, extra: extra);
    expect(answers, isNot(contains('bright')));
    expect(answers, isNot(contains('ignite')));
    final work = repository.wordById('work_n')!;
    final options = await lookup.forCard((
      word: work,
      sense: work.senses.first,
      fromEnglish: false,
    ));
    expect(repository.translations.answers(work, false, extra: options), contains('occupation'));
  });

  testWidgets('Словарь находит русское значение и сохраняет именно его', (t) async {
    await t.pumpWidget(MaterialApp(theme: AppTheme.light, home: const DictionaryPage()));
    await t.pumpAndSettle();
    await t.tap(find.text('Поиск слов'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'среда обитания');
    await t.pumpAndSettle();
    await t.tap(find.text('home').first);
    await t.pumpAndSettle();
    expect(find.text('среда обитания, естественная среда'), findsOneWidget);
    await t.tap(find.text('В мои слова').first);
    await t.pumpAndSettle();
    final saved = (await readDictionary(SharedPreferencesAsync())).single;
    expect(saved.word, 'home');
    expect(saved.displayTranslations, ['среда обитания', 'естественная среда']);
    expect(saved.toCard().ru.first, 'среда обитания');
    expect(saved.toCard().pos, 'noun');
    expect(saved.toCard().personalId, saved.id);
  });

  testWidgets('Перевод из Kaikki виден только после проверки', (t) async {
    final word = repository.wordById('home_n')!;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: WordCards(title: 'Тест', personal: false, deck: [word], count: 1, fromEnglish: true),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('среда обитания'), findsNothing);
    expect(find.textContaining('dwelling'), findsNothing);
    await t.enterText(find.byType(TextField), 'среда обитания');
    await t.tap(find.text('Проверить'));
    await t.pumpAndSettle();
    expect(find.text('Верно! Основной вариант: дом'), findsOneWidget);
    expect(find.text('среда обитания, естественная среда'), findsOneWidget);
    expect(find.textContaining('dwelling'), findsOneWidget);
  });
}
