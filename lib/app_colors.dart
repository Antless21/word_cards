import 'package:material_ui/material_ui.dart';

/// Indigo and amber. Material widgets and custom controls share these roles.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.gold,
    required this.onAccent,
    required this.success,
    required this.error,
    required this.textPrimary,
    required this.textSecondary,
    required this.outline,
    required this.border,
    required this.selected,
    required this.successSurface,
    required this.errorSurface,
    required this.accentSurface,
    required this.disabled,
    required this.onDisabled,
  });

  final Color background;
  final Color surface;
  final Color surfaceHigh;
  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color gold;
  final Color onAccent;
  final Color success;
  final Color error;
  final Color textPrimary;
  final Color textSecondary;
  final Color outline;
  final Color border;
  final Color selected;
  final Color successSurface;
  final Color errorSurface;
  final Color accentSurface;
  final Color disabled;
  final Color onDisabled;

  Color get warning => accent;
  Color get onError => onPrimary;
  Color get onSuccess => onPrimary;

  static const dark = AppColors(
    background: Color(0xFF14151C),
    surface: Color(0xFF1E2029),
    surfaceHigh: Color(0xFF282B39),
    primary: Color(0xFF8B93FF),
    onPrimary: Color(0xFF101125),
    accent: Color(0xFFFFC857),
    gold: Color(0xFFFFC857),
    onAccent: Color(0xFF291B00),
    success: Color(0xFF4FD1B5),
    error: Color(0xFFFF7A7A),
    textPrimary: Color(0xFFF5F5FF),
    textSecondary: Color(0xFFBCC0D4),
    outline: Color(0xFF747B99),
    border: Color(0xFF383B4D),
    selected: Color(0xFF282C4A),
    successSurface: Color(0xFF15332F),
    errorSurface: Color(0xFF3B202C),
    accentSurface: Color(0xFF382D20),
    disabled: Color(0xFF303345),
    onDisabled: Color(0xFFB8BCD1),
  );

  static const light = AppColors(
    background: Color(0xFFF5F6FC),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFECEEF8),
    primary: Color(0xFF454BBA),
    onPrimary: Color(0xFFFFFFFF),
    accent: Color(0xFFA33800),
    gold: Color(0xFFCD7000),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF006456),
    error: Color(0xFFAC2036),
    textPrimary: Color(0xFF171829),
    textSecondary: Color(0xFF50556D),
    outline: Color(0xFF70748B),
    border: Color(0xFFD8DBEA),
    selected: Color(0xFFE6E8FF),
    successSurface: Color(0xFFD9F6ED),
    errorSurface: Color(0xFFFFE6EA),
    accentSurface: Color(0xFFFFF1D4),
    disabled: Color(0xFFE5E6EE),
    onDisabled: Color(0xFF565B70),
  );

  ColorScheme scheme(Brightness brightness) => ColorScheme.fromSeed(
    seedColor: primary,
    brightness: brightness,
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: selected,
    onPrimaryContainer: primary,
    secondary: accent,
    onSecondary: onAccent,
    secondaryContainer: selected,
    onSecondaryContainer: primary,
    tertiary: success,
    onTertiary: onSuccess,
    tertiaryContainer: successSurface,
    onTertiaryContainer: success,
    error: error,
    onError: onError,
    errorContainer: errorSurface,
    onErrorContainer: error,
    surface: background,
    onSurface: textPrimary,
    onSurfaceVariant: textSecondary,
    surfaceDim: background,
    surfaceBright: surfaceHigh,
    surfaceContainerLowest: surface,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: surfaceHigh,
    surfaceContainerHighest: surfaceHigh,
    outline: outline,
    outlineVariant: border,
    surfaceTint: primary,
    inverseSurface: textPrimary,
    onInverseSurface: background,
    inversePrimary: onPrimary,
  );

  @override
  AppColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceHigh,
    Color? primary,
    Color? onPrimary,
    Color? accent,
    Color? gold,
    Color? onAccent,
    Color? success,
    Color? error,
    Color? textPrimary,
    Color? textSecondary,
    Color? outline,
    Color? border,
    Color? selected,
    Color? successSurface,
    Color? errorSurface,
    Color? accentSurface,
    Color? disabled,
    Color? onDisabled,
  }) => AppColors(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceHigh: surfaceHigh ?? this.surfaceHigh,
    primary: primary ?? this.primary,
    onPrimary: onPrimary ?? this.onPrimary,
    accent: accent ?? this.accent,
    gold: gold ?? this.gold,
    onAccent: onAccent ?? this.onAccent,
    success: success ?? this.success,
    error: error ?? this.error,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    outline: outline ?? this.outline,
    border: border ?? this.border,
    selected: selected ?? this.selected,
    successSurface: successSurface ?? this.successSurface,
    errorSurface: errorSurface ?? this.errorSurface,
    accentSurface: accentSurface ?? this.accentSurface,
    disabled: disabled ?? this.disabled,
    onDisabled: onDisabled ?? this.onDisabled,
  );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    return AppColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      success: Color.lerp(success, other.success, t)!,
      error: Color.lerp(error, other.error, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      border: Color.lerp(border, other.border, t)!,
      selected: Color.lerp(selected, other.selected, t)!,
      successSurface: Color.lerp(successSurface, other.successSurface, t)!,
      errorSurface: Color.lerp(errorSurface, other.errorSurface, t)!,
      accentSurface: Color.lerp(accentSurface, other.accentSurface, t)!,
      disabled: Color.lerp(disabled, other.disabled, t)!,
      onDisabled: Color.lerp(onDisabled, other.onDisabled, t)!,
    );
  }
}

extension PaletteContext on BuildContext {
  AppColors get palette {
    final theme = Theme.of(this);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark ? AppColors.dark : AppColors.light);
  }
}
