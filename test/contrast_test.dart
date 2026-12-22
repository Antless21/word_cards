import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:word_cards/theme.dart';

double contrast(Color ink, Color surface) {
  final a = Color.alphaBlend(ink, surface).computeLuminance();
  final b = surface.computeLuminance();
  return (max(a, b) + .05) / (min(a, b) + .05);
}

void main() {
  for (final theme in [AppTheme.dark, AppTheme.light]) {
    final colors = theme.extension<AppColors>()!;
    final mode = theme.brightness.name;
    test('$mode — контраст текста и состояний не ниже 4.5:1', () {
      void check(String name, Color ink, Color bg) {
        expect(contrast(ink, bg), greaterThanOrEqualTo(4.5), reason: name);
      }

      final backgrounds = {
        'background': colors.background,
        'surface': colors.surface,
        'surfaceHigh': colors.surfaceHigh,
        'selected': colors.selected,
        'successSurface': colors.successSurface,
        'errorSurface': colors.errorSurface,
        'accentSurface': colors.accentSurface,
      };
      final text = {
        'textPrimary': colors.textPrimary,
        'textSecondary': colors.textSecondary,
        'primary': colors.primary,
        'success': colors.success,
        'error': colors.error,
        'accent': colors.accent,
      };
      for (final bg in backgrounds.entries) {
        for (final fg in text.entries) {
          check('${fg.key} / ${bg.key}', fg.value, bg.value);
        }
      }
      for (final bg in [colors.surface, colors.background, colors.accentSurface]) {
        expect(contrast(colors.gold, bg), greaterThanOrEqualTo(3), reason: 'gold icon');
      }
      check('primary', colors.onPrimary, colors.primary);
      check('error', colors.onError, colors.error);
      check('success', colors.onSuccess, colors.success);
      check('accent', colors.onAccent, colors.accent);
      check('disabled', colors.onDisabled, colors.disabled);
      final style = theme.filledButtonTheme.style!;
      for (final state in [
        <WidgetState>{},
        {WidgetState.disabled},
      ]) {
        check(
          'FilledButton $state',
          style.foregroundColor!.resolve(state)!,
          style.backgroundColor!.resolve(state)!,
        );
      }
    });

    test('$mode — общая форма кнопок и карточек', () {
      for (final style in [theme.filledButtonTheme.style!, theme.outlinedButtonTheme.style!]) {
        final shape = style.shape!.resolve({})! as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.circular(12));
      }
      final card = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(card.borderRadius, BorderRadius.circular(16));
      expect(card.side.width, 1);
      expect(theme.cardTheme.elevation, 0);
      expect(theme.textTheme.titleLarge!.fontFamily, 'Inter');
    });
  }
}
