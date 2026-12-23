import 'dart:convert';

import 'package:flutter/services.dart';

typedef AppInfo = ({String name, String version, String contact});
typedef FaqEntry = ({String question, String answer});
typedef AppRelease = ({String version, DateTime date, List<String> changes});

class AboutRepository {
  AboutRepository({Future<String> Function(String)? reader})
    : _read = reader ?? rootBundle.loadString;

  final Future<String> Function(String) _read;
  late final Future<AppInfo> info = _loadInfo();
  late final Future<List<FaqEntry>> faq = _loadFaq();
  late final Future<List<AppRelease>> releases = _loadReleases();
  late final Future<String> privacy = _read('assets/privacy.md');

  Future<AppInfo> _loadInfo() async {
    final config = jsonDecode(await _read('assets/config.json')) as Map;
    final pubspec = await _read('pubspec.yaml');
    final version = RegExp(r'^version:\s*([^+\s#]+)', multiLine: true).firstMatch(pubspec);
    if (version == null) throw const FormatException('Нет версии приложения');
    return (
      name: 'Английские карточки',
      version: version[1]!,
      contact: config['contact'] as String,
    );
  }

  Future<List<FaqEntry>> _loadFaq() async => [
    for (final row in jsonDecode(await _read('assets/faq.json')) as List)
      (question: row['question'] as String, answer: row['answer'] as String),
  ];

  Future<List<AppRelease>> _loadReleases() async {
    final releases = [
      for (final row in jsonDecode(await _read('assets/changelog.json')) as List)
        (
          version: row['version'] as String,
          date: DateTime.parse(row['date']),
          changes: List<String>.from(row['changes']),
        ),
    ];
    return releases..sort((a, b) => b.date.compareTo(a.date));
  }
}

final aboutRepository = AboutRepository();
