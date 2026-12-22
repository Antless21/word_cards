import 'dart:convert';

import 'package:flutter/services.dart';

import 'course.dart';

class CourseRepository {
  CourseRepository({Future<String> Function(String)? reader})
    : _read = reader ?? rootBundle.loadString;

  static const path = 'assets/course/course.json';
  final Future<String> Function(String) _read;
  Future<Course>? _pending;

  Future<Course> load() => _pending ??= _load().onError((Object error, StackTrace stack) {
    _pending = null;
    Error.throwWithStackTrace(error, stack);
  });

  Future<Course> _load() async {
    final json = jsonDecode(await _read(path));
    if (json is! Json) throw const FormatException('Ожидается объект курса');
    return Course.fromJson(json);
  }
}
