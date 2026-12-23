import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

class SourceLink extends StatelessWidget {
  const SourceLink(this.label, this.address, {super.key});
  final String label, address;

  Future<void> open(BuildContext context) async {
    try {
      if (await launchUrl(Uri.parse(address), mode: LaunchMode.externalApplication)) return;
    } catch (error) {
      debugPrint('Source link: ${error.runtimeType}');
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Не удалось открыть ссылку'),
        content: SelectableText(address),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: address));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Скопировать'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => open(context),
    style: TextButton.styleFrom(alignment: Alignment.centerLeft),
    child: Row(
      children: [
        const Icon(Icons.open_in_new_rounded, size: 18),
        const SizedBox(width: Spacing.sm),
        Flexible(child: Text(label)),
      ],
    ),
  );
}

Future<void> showSources(BuildContext context) async {
  final sections = (jsonDecode(await rootBundle.loadString('assets/sources.json')) as List)
      .cast<Map<String, dynamic>>();
  for (final section in sections) {
    if (section['licenseFile'] case final String file) {
      section['license'] = await rootBundle.loadString(file);
    }
  }
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Источники и лицензии')),
        body: SafeArea(
          child: PageWidth(
            child: ListView.separated(
              padding: Spacing.inset,
              itemCount: sections.length,
              separatorBuilder: (_, _) => Spacing.medium,
              itemBuilder: (context, index) {
                final section = sections[index];
                final links = (section['links'] as Map).cast<String, String>();
                return Card(
                  child: Padding(
                    padding: Spacing.inset,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(section['title'], style: Theme.of(context).textTheme.titleLarge),
                        if (section['text'] case final String text) ...[Spacing.small, Text(text)],
                        Spacing.small,
                        for (final link in links.entries) SourceLink(link.key, link.value),
                        if (section['license'] case final String license)
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: const Text('Текст лицензии'),
                            children: [SelectableText(license)],
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
