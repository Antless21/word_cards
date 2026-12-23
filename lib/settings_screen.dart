part of 'main.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with _BackupActions<SettingsScreen> {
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
                          'Анимации',
                          settings.animations,
                          (v) => settings.update(animations: v),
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
                    leading: const Icon(Icons.info_outline),
                    title: const Text('О приложении'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      final restored = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => const AboutScreen()),
                      );
                      if (restored == true && context.mounted) Navigator.pop(context, true);
                    },
                  ),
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
                    onTap: () => sendFeedback(context),
                  ),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text('Политика конфиденциальности'),
                    onTap: () => _openAboutPage(context, const _PrivacyScreen()),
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
