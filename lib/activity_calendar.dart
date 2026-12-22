import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'training.dart';

/// Twelve full columns of seven local dates, ending today (bottom right).
class ActivityCalendar extends StatelessWidget {
  const ActivityCalendar({super.key, required this.activity, this.now});

  final Map<int, int> activity;
  final DateTime? now;
  static const _week = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
  static const _months = [
    'янв',
    'фев',
    'мар',
    'апр',
    'май',
    'июн',
    'июл',
    'авг',
    'сен',
    'окт',
    'ноя',
    'дек',
  ];
  static const _legend = ['0', '1–4', '5–14', '15–29', '30+'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final today = calendarDay(now ?? DateTime.now());
    final first = today - 83;
    DateTime date(int day) =>
        DateTime.fromMillisecondsSinceEpoch(day * Duration.millisecondsPerDay, isUtc: true);
    String label(int day) => '${date(day).day} ${_months[date(day).month - 1]}';
    final colors = [
      c.surfaceContainerHighest,
      for (final amount in [.27, .52, .76, 1.0])
        Color.lerp(c.surfaceContainerHighest, context.palette.success, amount)!,
    ];
    Widget square(int level, double size, {bool current = false}) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        color: colors[level],
        border: current ? Border.all(color: c.onSurface, width: 1.5) : null,
      ),
    );
    Widget cell(int day, double size) {
      final count = activity[day] ?? 0;
      final level = switch (count) {
        0 => 0,
        < 5 => 1,
        < 15 => 2,
        < 30 => 3,
        _ => 4,
      };
      return Tooltip(
        triggerMode: TooltipTriggerMode.tap,
        message: '${label(day)} · Слов за день — $count',
        child: square(level, size, current: day == today),
      );
    }

    Widget legendEntry(int index) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        square(index, 12),
        const SizedBox(width: 6),
        Text(_legend[index], style: theme.textTheme.labelMedium),
      ],
    );
    final legend = List.generate(_legend.length, legendEntry);
    Widget grid(double width) {
      final size = min(21.0, (width - 32) / 12 - 3);
      return Column(
        children: [
          for (int row = 0; row < 7; row++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    child: Text(
                      _week[date(first + row).weekday - 1],
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (int col = 0; col < 12; col++) cell(first + col * 7 + row, size),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return Card(
      child: Padding(
        padding: Spacing.inset,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final wide = bounds.maxWidth >= 440 && MediaQuery.textScalerOf(context).scale(14) < 18;
            final days = '${label(first)} — ${label(today)}';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Spacing.sm,
                  runSpacing: 4,
                  children: [
                    Text('Активность за 12 недель', style: theme.textTheme.titleMedium),
                    Text(wide ? days : '$days  ·  Слов за день', style: theme.textTheme.bodySmall),
                  ],
                ),
                Spacing.medium,
                if (wide)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SizedBox(width: bounds.maxWidth * .71, child: grid(bounds.maxWidth * .71)),
                      const SizedBox(width: Spacing.md),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Слов за день', style: theme.textTheme.bodySmall),
                            for (final entry in legend) ...[Spacing.small, entry],
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  grid(bounds.maxWidth),
                  Spacing.medium,
                  Wrap(spacing: 12, runSpacing: Spacing.sm, children: legend),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
