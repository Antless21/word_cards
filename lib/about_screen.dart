part of 'main.dart';

Future<void> _openAboutPage(BuildContext context, Widget page) async {
  final restored = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => page));
  if (restored == true && context.mounted) Navigator.pop(context, true);
}

class _InfoPage<T extends Object> extends StatelessWidget {
  const _InfoPage(this.title, this.data, this.content);
  final String title;
  final Future<T> data;
  final List<Widget> Function(T) content;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 384),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
    ),
    body: SafeArea(
      child: PageWidth(
        child: FutureBuilder<T>(
          future: data,
          builder: (_, snapshot) {
            if (snapshot.hasError) return const Center(child: Text('Не удалось загрузить раздел.'));
            final value = snapshot.data;
            if (value == null) return const Center(child: CircularProgressIndicator());
            return ListView(padding: Spacing.inset, children: content(value));
          },
        ),
      ),
    ),
  );
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget link(IconData icon, String title, VoidCallback onTap) => ListTile(
      leading: Icon(icon, color: theme.colorScheme.primary),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
    void open(Widget page) => _openAboutPage(context, page);
    return _InfoPage<AppInfo>(
      'О приложении',
      aboutRepository.info,
      (info) => [
        Card(
          child: Padding(
            padding: Spacing.inset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.menu_book_rounded, color: theme.colorScheme.primary, size: 40),
                Spacing.medium,
                Text(info.name, style: theme.textTheme.headlineSmall),
                Spacing.small,
                Text('Версия ${info.version}', style: theme.textTheme.bodySmall),
                Spacing.medium,
                const Text(
                  'Учи английские слова по карточкам, проходи короткие уроки, играй и повторяй слова из личного словаря. Прогресс хранится на твоём устройстве.',
                ),
              ],
            ),
          ),
        ),
        Spacing.medium,
        link(Icons.help_outline, 'Как это работает', () => open(const _FaqScreen())),
        link(Icons.save_outlined, 'Данные и резервная копия', () => open(const _BackupScreen())),
        link(Icons.copyright, 'Источники и лицензии', () => showSources(context)),
        link(
          Icons.privacy_tip_outlined,
          'Политика конфиденциальности',
          () => open(const _PrivacyScreen()),
        ),
        link(Icons.history_rounded, 'Что нового', () => open(const _ChangesScreen())),
        link(Icons.mail_outline, 'Обратная связь', () => open(const _FeedbackScreen())),
      ],
    );
  }
}

class _FaqScreen extends StatelessWidget {
  const _FaqScreen();
  @override
  Widget build(BuildContext context) => _InfoPage<List<FaqEntry>>(
    'Как это работает',
    aboutRepository.faq,
    (entries) => [
      for (final entry in entries) ...[
        Card(
          child: ExpansionTile(
            shape: const Border(),
            title: Text(entry.question, style: Theme.of(context).textTheme.titleMedium),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            childrenPadding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.sm,
              Spacing.md,
              Spacing.md,
            ),
            children: [Text(entry.answer)],
          ),
        ),
        Spacing.small,
      ],
    ],
  );
}

class _BackupScreen extends StatefulWidget {
  const _BackupScreen();
  @override
  State<_BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<_BackupScreen> with _BackupActions<_BackupScreen> {
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('Резервная копия')),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: Spacing.inset,
            children: [
              Text('Данные на устройстве', style: Theme.of(context).textTheme.titleLarge),
              Spacing.small,
              Text(
                kIsWeb
                    ? 'Прогресс и словарь хранятся в этом браузере. Перед очисткой данных сайта или переходом в другой браузер сохрани копию.'
                    : 'Прогресс и словарь хранятся на этом устройстве. Перед удалением приложения или сменой устройства сохрани копию.',
              ),
              Spacing.large,
              const Text(
                'Файл JSON содержит прогресс, настройки, личные слова, заметки и отчёты без шифрования. Храни файл в безопасном месте.',
              ),
              Spacing.medium,
              ChunkyButton(
                onPressed: saving ? null : () => backup(false),
                child: const Text('Экспорт прогресса'),
              ),
              Spacing.large,
              const Text(
                'Выбери ранее сохранённый файл. После проверки можно объединить записи или заменить текущие данные.',
              ),
              Spacing.medium,
              OutlinedButton(
                onPressed: saving ? null : () => backup(true),
                child: const Text('Импорт прогресса'),
              ),
              if (saving) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PrivacyScreen extends StatelessWidget {
  const _PrivacyScreen();

  // Our policy uses headings, paragraphs, bullet lists and standalone HTTPS links.
  static final _link = RegExp(r'^\[([^\]]+)\]\((https://[^\s]+)\)$');

  @override
  Widget build(BuildContext context) =>
      _InfoPage<String>('Политика конфиденциальности', aboutRepository.privacy, (source) {
        final blocks = source.trim().replaceAll('\r\n', '\n').split(RegExp(r'\n\s*\n'));
        return [
          for (final block in blocks)
            if (!block.startsWith('# ')) ...[
              if (block.startsWith('## '))
                Text(block.substring(3), style: Theme.of(context).textTheme.titleLarge)
              else if (block.startsWith('- '))
                for (final line in block.split('\n')) _Bullet(line.substring(2))
              else if (_link.firstMatch(block) case final match?)
                SourceLink(match[1]!, match[2]!)
              else
                SelectableText(block),
              Spacing.medium,
            ],
          OutlinedButton(
            onPressed: () => sendFeedback(context),
            child: const Text('Написать разработчику'),
          ),
        ];
      });
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Spacing.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('•', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        const SizedBox(width: Spacing.sm),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _ChangesScreen extends StatelessWidget {
  const _ChangesScreen();
  @override
  Widget build(BuildContext context) => _InfoPage<List<AppRelease>>(
    'Что нового',
    aboutRepository.releases,
    (releases) => [
      for (final release in releases) ...[
        Card(
          child: Padding(
            padding: Spacing.inset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Версия ${release.version}', style: Theme.of(context).textTheme.titleLarge),
                Spacing.small,
                Text(
                  release.date.toIso8601String().substring(0, 10).split('-').reversed.join('.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Spacing.medium,
                for (final change in release.changes) _Bullet(change),
              ],
            ),
          ),
        ),
        Spacing.medium,
      ],
    ],
  );
}

class _FeedbackScreen extends StatelessWidget {
  const _FeedbackScreen();
  @override
  Widget build(BuildContext context) => _InfoPage<AppInfo>(
    'Обратная связь',
    aboutRepository.info,
    (info) => [
      Text('Отзывы и предложения', style: Theme.of(context).textTheme.titleLarge),
      Spacing.small,
      const Text(
        'В черновик письма попадут версия приложения и платформа. Допиши свой отзыв и отправь письмо в почтовом приложении.',
      ),
      Spacing.small,
      SelectableText(info.contact),
      Spacing.medium,
      ChunkyButton(onPressed: () => sendFeedback(context), child: const Text('Написать нам')),
      Spacing.large,
      Text('Ошибка в переводе', style: Theme.of(context).textTheme.titleLarge),
      Spacing.small,
      const Text(
        'Укажи слово и свой вариант перевода в комментарии. На карточке или в задании слово добавится к отчёту автоматически.',
      ),
      Spacing.small,
      const ReportButton('Обратная связь', {'source': 'about'}),
      Spacing.medium,
      const Text(
        'Отчёты сохраняются на устройстве. Чтобы передать их разработчику, скопируй их из «Моих отчётов» и вставь в письмо.',
      ),
      TextButton(
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ReportsScreen())),
        child: const Text('Мои отчёты'),
      ),
    ],
  );
}
