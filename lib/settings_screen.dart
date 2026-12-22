part of 'main.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool saving = false;
  @override
  void initState() {
    super.initState();
    tts.refresh();
  }

  Future<void> save(Future<void> Function() action, {bool reset = false}) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await action();
      if (reset && settings.reminders) reminders.sync();
      if (mounted && reset) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              reset
                  ? 'Не удалось сбросить прогресс.'
                  : 'Настройки не сохранились. Попробуй ещё раз.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<bool> confirm({required bool last}) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(last ? 'Точно удалить прогресс?' : 'Сбросить прогресс?'),
          content: Text(
            last ? 'Отменить это действие будет невозможно.' : 'Удалятся статистика слов, серия, XP, результаты уроков, активность и игровые рекорды. Словарь, свои темы и настройки сохранятся.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              child: Text(last ? 'Удалить прогресс' : 'Продолжить'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> backup(bool importing) async {
    if (saving) return;
    setState(() => saving = true);
    void message(String text) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }

    try {
      if (!importing) {
        final snapshot = await UserBackup.capture();
        final bytes = utf8.encode(snapshot.encode());
        if (bytes.length > UserBackup.maxBytes) {
          throw const FormatException('Копия превышает 20 МБ.');
        }
        final file = await FilePicker.saveFile(
          fileName: 'word-cards-${snapshot.date.toIso8601String().substring(0, 10)}.json',
          bytes: bytes,
          mimeType: 'application/json',
        );
        if (file != null || kIsWeb) message('Файл экспорта подготовлен.');
        return;
      }
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
      if (files.isEmpty || !mounted) return;
      if ((await files.single.length() ?? 0) > UserBackup.maxBytes) {
        throw const FormatException('Размер файла превышает 20 МБ.');
      }
      final bytes = await files.single.readAsBytes();
      if (bytes.length > UserBackup.maxBytes) {
        throw const FormatException('Размер файла превышает 20 МБ.');
      }
      final snapshot = UserBackup.parse(utf8.decode(bytes));
      if (!mounted) return;
      final merge = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('Импорт прогресса'),
          content: Text(
            'Своих слов — ${snapshot.count}\nЗаписей прогресса — ${snapshot.words}\n${snapshot.xp} XP · ${dayCount(snapshot.streak)}\n\nПри объединении сохранятся новые записи и лучшие результаты. Замена удалит текущие данные, которых нет в файле.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
              child: const Text('Заменить'),
            ),
            ChunkyButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Объединить'),
            ),
          ],
        ),
      );
      if (merge == null || !mounted) return;
      final next = merge ? (await UserBackup.capture()).merge(snapshot) : snapshot;
      await next.restore();
      await settings.load();
      await quests.initialize(achievements: quests.rules);
      await reminders.sync();
      message('Прогресс восстановлен.');
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      message(e.message);
    } catch (_) {
      message(
        importing
            ? 'Не удалось завершить импорт. Проверь файл и свободное место.'
            : 'Не удалось сохранить файл.',
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> reset() async {
    if (!await confirm(last: false) || !mounted) return;
    if (!await confirm(last: true) || !mounted) return;
    await save(settings.resetProgress, reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    Widget title(String label) => Text(label, style: theme.textTheme.titleMedium);
    Widget options<T>(Map<T, String> labels, T selected, Future<void> Function(T) update) => Wrap(
      spacing: Spacing.sm,
      runSpacing: 4,
      children: [
        for (final item in labels.entries)
          ChoiceChip(
            showCheckmark: false,
            label: Text(item.value),
            selected: item.key == selected,
            selectedColor: c.primary,
            labelStyle: theme.textTheme.labelLarge?.copyWith(
              color: item.key == selected ? c.onPrimary : c.onSurface,
            ),
            onSelected: (_) => save(() => update(item.key)),
          ),
      ],
    );
    Widget toggle(
      String label,
      bool value,
      Future<void> Function(bool) update, {
      bool enabled = true,
    }) => SwitchListTile(
      title: Text(label),
      value: enabled && value,
      onChanged: enabled ? (v) => save(() => update(v)) : null,
    );
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Настройки')),
        body: SafeArea(
          child: PageWidth(
            child: AbsorbPointer(
              absorbing: saving,
              child: ListView(
                padding: Spacing.inset,
                children: [
                  title('Направление перевода'),
                  Spacing.small,
                  options(
                    {true: 'Английский → Русский', false: 'Русский → Английский'},
                    settings.fromEnglish,
                    (v) => settings.update(fromEnglish: v),
                  ),
                  Spacing.medium,
                  title('Слов за раунд'),
                  Spacing.small,
                  options(
                    {for (final n in SettingsService.counts) n: '$n'},
                    settings.count,
                    (n) => settings.update(count: n),
                  ),
                  Spacing.medium,
                  Card(
                    child: Column(
                      children: [
                        toggle('Звук', settings.sound, (v) => settings.update(sound: v)),
                        toggle(
                          'Вибрация',
                          settings.vibration,
                          (v) => settings.update(vibration: v),
                        ),
                        toggle(
                          'Автопроизношение слов',
                          settings.autoSpeak,
                          (v) => settings.update(autoSpeak: v),
                          enabled: settings.sound,
                        ),
                      ],
                    ),
                  ),
                  Spacing.medium,
                  title('Скорость речи'),
                  Spacing.small,
                  options(
                    {false: 'Обычная', true: 'Медленная'},
                    settings.slow,
                    (v) => settings.update(slow: v),
                  ),
                  Spacing.medium,
                  ListenableBuilder(
                    listenable: tts,
                    builder: (context, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        title('Акцент'),
                        Spacing.small,
                        options(
                          const {'en-GB': 'Великобритания', 'en-US': 'США'},
                          settings.accent,
                          (v) => settings.update(accent: v),
                        ),
                        if (tts.accents.isEmpty)
                          const Text('Доступна только транскрипция. Проверь голоса устройства.')
                        else if (tts.accent != settings.accent)
                          Text(
                            'Для озвучки доступен только ${tts.accent == "en-US" ? "американский" : "британский"} голос.',
                          ),
                      ],
                    ),
                  ),
                  Spacing.medium,
                  title('Тема'),
                  Spacing.small,
                  options(
                    {
                      ThemeMode.system: 'Системная',
                      ThemeMode.dark: 'Тёмная',
                      ThemeMode.light: 'Светлая',
                    },
                    settings.theme,
                    (v) => settings.update(theme: v),
                  ),
                  Spacing.medium,
                  title('Данные и поддержка'),
                  ListTile(
                    leading: const Icon(Icons.file_upload_outlined),
                    title: const Text('Экспорт прогресса'),
                    subtitle: const Text('JSON содержит личные слова, отчёты и настройки'),
                    onTap: () => backup(false),
                  ),
                  ListTile(
                    leading: const Icon(Icons.file_download_outlined),
                    title: const Text('Импорт прогресса'),
                    onTap: () => backup(true),
                  ),
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Мои отчёты'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => const ReportsScreen()),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.mail_outline),
                    title: const Text('Отправить отзыв'),
                    subtitle: const Text(contact),
                    onTap: () => sendFeedback(context),
                  ),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text('Политика конфиденциальности'),
                    onTap: () => showPrivacy(context),
                  ),
                  ListTile(
                    leading: const Icon(Icons.copyright),
                    onTap: () => showSources(context),
                    title: const Text('Источники и лицензии'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                  ),
                  Spacing.small,
                  if (reminders.supported)
                    ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: const Text('Напоминания'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(builder: (_) => const ReminderScreen()),
                      ),
                    ),
                  ListTile(
                    title: const Text('Пройти онбординг заново'),
                    leading: const Icon(Icons.restart_alt),
                    onTap: () async {
                      final done = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => const Onboarding(replay: true)),
                      );
                      if (done == true && settings.reminders) reminders.sync();
                      if (done == true && context.mounted) Navigator.pop(context, true);
                    },
                  ),
                  TextButton.icon(
                    onPressed: reset,
                    style: TextButton.styleFrom(foregroundColor: c.error),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Сбросить прогресс'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
