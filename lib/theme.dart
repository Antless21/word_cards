import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'motion.dart';
export 'motion.dart';
export 'app_colors.dart';

abstract final class Spacing {
  static const sm = 8.0, md = 16.0, lg = 24.0;
  static const small = SizedBox(height: sm);
  static const medium = SizedBox(height: md);
  static const large = SizedBox(height: lg);
  static const inset = EdgeInsets.all(md);
  static const buttonCorners = BorderRadius.all(Radius.circular(12));
  static const corners = BorderRadius.all(Radius.circular(md));
  static const round = BorderRadius.all(Radius.circular(lg));
  static const pageWidth = 600.0;
}

abstract final class AppTheme {
  static final light = build(Brightness.light);
  static final dark = build(Brightness.dark);

  static ThemeData build(Brightness brightness) {
    final colors = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
    final scheme = colors.scheme(brightness);
    final base = ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values) platform: const MotionTransitions(),
        },
      ),
      colorScheme: scheme,
      fontFamily: 'Inter',
      extensions: [colors],
    );
    final text = base.textTheme;
    const shape = RoundedRectangleBorder(borderRadius: Spacing.buttonCorners);
    return base.copyWith(
      scaffoldBackgroundColor: colors.background,
      disabledColor: colors.onDisabled,
      hintColor: colors.textSecondary,
      dividerColor: colors.border,
      textTheme: text.copyWith(
        headlineLarge: text.headlineLarge!.copyWith(
          fontSize: 34,
          fontWeight: FontWeight.w900,
          letterSpacing: -1,
        ),
        headlineMedium: text.headlineMedium!.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -.6,
        ),
        headlineSmall: text.headlineSmall!.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -.5,
        ),
        displaySmall: text.displaySmall!.copyWith(
          fontSize: 40,
          fontWeight: FontWeight.w700,
          letterSpacing: -1,
          height: 1.15,
        ),
        titleLarge: text.titleLarge!.copyWith(fontWeight: FontWeight.w800),
        titleMedium: text.titleMedium!.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
        bodySmall: text.bodySmall!.copyWith(fontSize: 13, color: scheme.onSurfaceVariant),
        labelLarge: text.labelLarge!.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarThemeData(
        centerTitle: true,
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleLarge!.copyWith(fontSize: 21, fontWeight: FontWeight.w800),
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: Spacing.corners,
          side: BorderSide(color: colors.border),
        ),
        surfaceTintColor: scheme.surfaceContainerLowest,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colors.surface,
        hintStyle: text.bodyLarge!.copyWith(color: colors.textSecondary),
        labelStyle: text.bodyLarge!.copyWith(color: colors.textSecondary),
        contentPadding: Spacing.inset,
        border: const OutlineInputBorder(borderRadius: Spacing.corners),
        enabledBorder: OutlineInputBorder(
          borderRadius: Spacing.corners,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          disabledBackgroundColor: colors.disabled,
          disabledForegroundColor: colors.onDisabled,
          minimumSize: const Size(48, 56),
          padding: Spacing.inset,
          shape: shape,
          textStyle: text.titleMedium!.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          disabledBackgroundColor: colors.disabled,
          disabledForegroundColor: colors.onDisabled,
          minimumSize: const Size(48, 56),
          padding: Spacing.inset,
          shape: shape,
          textStyle: text.titleMedium!.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: shape, disabledForegroundColor: colors.onDisabled),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(shape),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? colors.selected : colors.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? colors.primary : colors.textPrimary,
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        linearTrackColor: scheme.surfaceContainerHighest,
        linearMinHeight: 6,
        borderRadius: Spacing.corners,
        trackGap: 0,
      ),
    );
  }
}

class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child});

  // Keep the entire navigator, including route headers and footers, in one column.
  static Widget appBuilder(BuildContext context, Widget? navigator) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: PageWidth(child: ClipRect(child: navigator!)),
  );

  final Widget child;
  @override
  Widget build(BuildContext context) => Align(
    heightFactor: 1,
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Spacing.pageWidth),
      child: child,
    ),
  );
}

class ChunkyButton extends StatelessWidget {
  const ChunkyButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.error = false,
    this.padding,
  });
  final VoidCallback? onPressed;
  final Widget child;
  final bool error;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      padding: padding,
      backgroundColor: error ? context.palette.error : null,
      foregroundColor: error ? context.palette.onError : null,
    ),
    child: child,
  );
}

class StatusIcon extends StatelessWidget {
  const StatusIcon(this.icon, {super.key, this.color, this.size = 56});
  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Spacing.md),
    child: Icon(icon, size: size, color: color ?? context.palette.primary),
  );
}
