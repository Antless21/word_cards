import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:word_cards/main.dart';
import 'package:word_cards/reminders.dart';
import 'package:word_cards/repository.dart';
import 'package:word_cards/settings_service.dart';
import 'package:word_cards/theme.dart';
import 'package:word_cards/training.dart';
import 'package:word_cards/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repository.load);
  final spoken = <Object?>[];
  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async {
        if (call.method == 'getVoices') {
          return [
            {'locale': 'en-GB'},
            {'locale': 'en-US'},
          ];
        }
        if (call.method == 'speak') spoken.add(call.arguments);
        return 1;
      },
    );
    await settings.load();
    await tts.refresh();
    spoken.clear();
  });

  Future<void> show(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(theme: AppTheme.dark, home: page));
    await t.pumpAndSettle();
  }

  testWidgets('Русская сторона скрывает звук и IPA до ответа, затем учитывает акцент', (t) async {
    await settings.update(autoSpeak: true, accent: 'en-US');
    final word = repository.wordById('water_n')!;
    await show(
      t,
      WordCards(title: 'Перевод', personal: false, deck: [word], count: 1, fromEnglish: false),
    );
    expect(find.text('вода'), findsOneWidget);
    expect(find.text(word.ipa!), findsNothing);
    expect(find.text(word.ipaUS!), findsNothing);
    expect(find.byTooltip('Озвучить слово'), findsNothing);
    expect(spoken, isEmpty);
    await t.tap(find.text('Не знаю'));
    await t.pumpAndSettle();
    expect(find.text(word.ipaUS!), findsOneWidget);
    expect(find.byTooltip('Озвучить слово'), findsOneWidget);
    expect(spoken, ['water']);
  });

  test('Обе транскрипции доступны и в личном словаре', () {
    for (final en in ['morning', 'water', 'coffee']) {
      final w = repository.words().firstWhere((w) => w.en.first == en);
      final saved = DictionaryEntry('id', en, w.ru.first, '').toCard();
      expect(saved.ipaFor('en-GB'), w.ipa);
      expect(saved.ipaFor('en-US'), w.ipaUS);
      expect(w.ipaUS, isNot(w.ipa));
    }
  });

  test('Русская подсказка скрывает формы, варианты и повторы, сохраняя границы', () {
    expect(
      sentenceHint(repository.wordById('water_n')!, fromEnglish: true),
      'Можно мне стакан ____?',
    );
    expect(
      sentenceHint(repository.wordById('coffee_n')!, fromEnglish: true),
      'Я пью ____ без сахара.',
    );
    const w = Word(
      en: ['fir'],
      ru: ['ёлка', 'ель'],
      examples: [Example(en: 'A fir.', ru: 'Елка, ёлка и ель у отеля.')],
    );
    expect(sentenceHint(w, fromEnglish: true), '____, ____ и ____ у отеля.');
    expect(sentenceHint(w), 'A ____.');
  });

  testWidgets('После удаления можно вернуть исходную запись на прежнее место', (t) async {
    final prefs = SharedPreferencesAsync();
    const entries = [
      DictionaryEntry('1', 'rain', 'дождь', ''),
      DictionaryEntry('2', 'sky', 'небо', 'blue'),
    ];
    await prefs.setString(dictionaryKey, jsonEncode(entries));
    await show(t, const DictionaryPage());
    await t.tap(find.byTooltip('Удалить').last);
    await t.pumpAndSettle();
    expect(t.widget<ChunkyButton>(find.widgetWithText(ChunkyButton, 'Удалить')).error, isTrue);
    await t.tap(find.text('Удалить'));
    await t.pumpAndSettle();
    expect((await readDictionary(prefs)).length, 1);
    await t.tap(find.text('Отменить'));
    await t.pumpAndSettle();
    expect(jsonEncode(await readDictionary(prefs)), jsonEncode(entries));
    expect(find.text('sky'), findsOneWidget);
  });

  testWidgets('Для остатка дневной цели выделен отдельный размер раунда', (t) async {
    await show(t, const RoundSetup(mode: PracticeMode.levels, daily: true, initialCount: 6));
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '6')).selected, isTrue);
    await t.tap(find.text('15'));
    await t.pumpAndSettle();
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '6')).selected, isFalse);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '15')).selected, isTrue);
  });

  testWidgets('Напоминания используют 24 часа даже при системном AM/PM', (t) async {
    await show(t, const ReminderScreen());
    expect(find.text('18:00'), findsOneWidget);
    await t.tap(find.text('18:00'));
    await t.pumpAndSettle();
    expect(find.text('PM'), findsNothing);
    expect(find.text('Готово'), findsOneWidget);
  });
}
