import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about_repository.dart';
import 'backup.dart';
import 'theme.dart';

const reasons = ['Неверный перевод', 'Два верных ответа', 'Ошибка в примере', 'Другое'];

Uri feedbackUri(AppInfo info, String platform) {
  final subject = Uri.encodeComponent('${info.name} — отзыв');
  final body = Uri.encodeComponent(
    'Здравствуйте!\r\n\r\nХочу рассказать о приложении.\r\n\r\n'
    'Версия приложения: ${info.version}\r\nПлатформа: $platform',
  );
  return Uri(scheme: 'mailto', path: info.contact, query: 'subject=$subject&body=$body');
}

Future<void> sendFeedback(BuildContext context) async {
  final AppInfo info;
  try {
    info = await aboutRepository.info;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Не удалось загрузить адрес для связи.')));
    }
    return;
  }
  if (!context.mounted) return;
  final contact = info.contact;
  final name = defaultTargetPlatform.name;
  final platform = switch (name) {
    'iOS' || 'macOS' => name,
    _ => '${name[0].toUpperCase()}${name.substring(1)}',
  };
  final uri = feedbackUri(info, kIsWeb ? 'Веб ($platform)' : platform);
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Отправить отзыв'),
      content: SelectableText('Напиши нам на $contact'),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: contact));
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Скопировать адрес'),
        ),
      ],
    ),
  );
}

Future<List<Map<String, dynamic>>> readReports() async =>
    (jsonDecode(await SharedPreferencesAsync().getString(reportKey) ?? '[]') as List)
        .cast<Map<String, dynamic>>();

class ReportButton extends StatelessWidget {
  const ReportButton(this.item, this.details, {super.key, this.compact = false});
  final bool compact;
  final String item;
  final Map<String, dynamic> details;
  @override
  Widget build(BuildContext context) {
    Future<void> report() async {
      final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _ReportForm(item, details),
      );
      if (saved == true && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Отчёт сохранён в «Моих отчётах»')));
      }
    }

    if (compact) {
      return IconButton(
        tooltip: 'Сообщить об ошибке',
        icon: const Icon(Icons.flag_outlined),
        onPressed: report,
      );
    }
    return TextButton.icon(
      onPressed: report,
      icon: const Icon(Icons.flag_outlined),
      label: const Text('Сообщить об ошибке'),
    );
  }
}

class _ReportForm extends StatefulWidget {
  const _ReportForm(this.item, this.details);
  final String item;
  final Map<String, dynamic> details;
  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  String? reason;
  String comment = '';
  bool busy = false, failed = false;
  Future<void> save() async {
    if (busy || reason == null) return;
    setState(() => busy = true);
    try {
      final now = DateTime.now().toUtc();
      final reports = await readReports();
      reports.insert(0, {
        'id': 'report_${now.microsecondsSinceEpoch}',
        'createdAt': now.toIso8601String(),
        'item': widget.item,
        'details': widget.details,
        'reason': reason,
        'comment': comment.trim(),
      });
      await SharedPreferencesAsync().setString(reportKey, jsonEncode(reports));
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Сообщить об ошибке'),
    insetPadding: Spacing.inset,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in reasons)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r),
            leading: Icon(reason == r ? Icons.radio_button_checked : Icons.radio_button_unchecked),
            selected: reason == r,
            onTap: busy ? null : () => setState(() => reason = r),
          ),
        Spacing.small,
        TextField(
          maxLength: 1000,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Комментарий', hintText: 'Необязательно'),
          onChanged: (v) => comment = v,
        ),
        const Text('Отчёт останется на устройстве.'),
        if (failed) const Text('Не удалось сохранить отчёт.'),
      ],
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      ChunkyButton(onPressed: reason == null || busy ? null : save, child: const Text('Сохранить')),
    ],
  );
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late Future<List<Map<String, dynamic>>> data = readReports();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Мои отчёты')),
    body: SafeArea(
      child: PageWidth(
        child: FutureBuilder(
          future: data,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Center(child: Text('Не удалось открыть отчёты.'));
            final rows = snapshot.data;
            if (rows == null) return const Center(child: CircularProgressIndicator());
            if (rows.isEmpty) return const Center(child: Text('Пока нет отчётов'));
            return ListView(
              padding: Spacing.inset,
              children: [
                const Text(
                  'Отчёты хранятся здесь. Чтобы передать их разработчику, скопируй JSON и вставь в письмо.',
                ),
                Spacing.medium,
                ChunkyButton(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: const JsonEncoder.withIndent('  ').convert(rows)),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('JSON скопирован')));
                    }
                  },
                  child: const Text('Скопировать всё'),
                ),
                TextButton(
                  onPressed: () => sendFeedback(context),
                  child: const Text('Отправить отзыв'),
                ),
                for (final row in rows)
                  Card(
                    child: ListTile(
                      title: Text(row['item']),
                      subtitle: Text(
                        [row['reason'], row['comment']].where((s) => s != '').join('\n'),
                      ),
                      trailing: IconButton(
                        tooltip: 'Удалить отчёт',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final updated = await readReports()
                            ..removeWhere((r) => r['id'] == row['id']);
                          await SharedPreferencesAsync().setString(reportKey, jsonEncode(updated));
                          if (mounted) setState(() => data = readReports());
                        },
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
