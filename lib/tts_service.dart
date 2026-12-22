import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'settings_service.dart';

final tts = TtsService._();

class TtsService extends ChangeNotifier {
  TtsService._() {
    settings.addListener(_settingsChanged);
  }
  FlutterTts? _engine;
  int _request = 0;
  List<String> _accents = const [];
  List<String> get accents => _accents;
  bool get available => settings.sound && _accents.isNotEmpty;
  String? get accent => accents.contains(settings.accent) ? settings.accent : accents.firstOrNull;
  Future<bool>? _probe;
  void _settingsChanged() {
    if (!settings.sound) {
      stop();
    } else if (accents.isEmpty) {
      refresh();
    }
    notifyListeners();
  }

  Future<bool> refresh() => _probe ??= _discover().whenComplete(() => _probe = null);
  Future<bool> _discover() async {
    final found = <String>[];
    try {
      final engine = _engine ??= FlutterTts()
        ..setErrorHandler((message) {
          if (![
            'interrupted',
            'canceled',
            'cancelled',
          ].contains(message.toString().toLowerCase())) {
            _disable();
          }
        });
      // Browser voices can arrive after the initial page load.
      dynamic voices = await engine.getVoices.timeout(const Duration(seconds: 3));
      if (kIsWeb && voices is List && voices.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 450));
        voices = await engine.getVoices.timeout(const Duration(seconds: 2));
      }
      final locales = voices is List
          ? voices
                .whereType<Map>()
                .map((v) => v['locale'].toString().replaceAll('_', '-').toLowerCase())
                .toSet()
          : null;
      for (final code in ['en-GB', 'en-US']) {
        if (locales != null && !locales.contains(code.toLowerCase())) continue;
        final ok = await engine.isLanguageAvailable(code).timeout(const Duration(seconds: 2));
        if (ok == true || ok == 1) found.add(code);
      }
    } catch (_) {
      /* No plugin or no speech engine on this device. */
    }
    if (!listEquals(found, accents)) {
      _accents = List.unmodifiable(found);
      notifyListeners();
    }
    return available;
  }

  void _disable() {
    if (accents.isEmpty) return;
    _accents = const [];
    notifyListeners();
  }

  Future<void> stop() async {
    _request++;
    try {
      await _engine?.stop();
    } catch (_) {}
  }

  void autoSpeak(String text) {
    if (settings.autoSpeak && settings.sound) speak(text);
  }

  Future<void> speak(String text, {bool? slow}) async {
    if (!settings.sound || text.trim().isEmpty) return;
    final id = ++_request;
    if (!available && !await refresh()) return;
    if (id != _request || !available) return;
    final engine = _engine!;
    try {
      await engine.stop();
      // The web plugin clears its playing state in the browser's cancel event.
      if (kIsWeb) await Future<void>.delayed(const Duration(milliseconds: 45));
      if (id != _request || !available) return;
      final lang = await engine.setLanguage(accent!);
      if (id != _request) return;
      if (lang == 0 || lang == false) {
        _disable();
        return;
      }
      final reduced = slow ?? settings.slow;
      await engine.setSpeechRate(kIsWeb ? (reduced ? 0.65 : 1.0) : (reduced ? 0.32 : 0.5));
      if (id != _request || !available) return;
      final started = await engine.speak(text.trim());
      if (id == _request && (started == 0 || started == false)) _disable();
    } catch (_) {
      if (id == _request) _disable();
    }
  }
}
