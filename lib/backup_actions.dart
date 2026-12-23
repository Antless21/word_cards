part of 'main.dart';

mixin _BackupActions<T extends StatefulWidget> on State<T> {
  bool saving = false;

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
}
