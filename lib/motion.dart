import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'settings_service.dart';

abstract final class Motion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const pulse = Duration(seconds: 2);
  static const celebrate = Duration(milliseconds: 1350);
  static const ease = Curves.easeOutCubic;
  static const smooth = Curves.easeInOut;
  static bool enabled(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context) && settings.animations;
  static Duration time(BuildContext context, [Duration duration = normal]) =>
      enabled(context) ? duration : Duration.zero;
}

class MotionTransitions extends PageTransitionsBuilder {
  const MotionTransitions();
  @override
  Duration get transitionDuration => Motion.normal;
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!Motion.enabled(context)) return child;
    final t = animation.drive(CurveTween(curve: Motion.ease));
    return FadeTransition(
      opacity: t,
      child: SlideTransition(
        position: Tween(begin: const Offset(.035, .015), end: Offset.zero).animate(t),
        child: child,
      ),
    );
  }
}

/// One short effect on insertion or key change. Never creates a ticker in reduced motion.
class MotionEvent extends StatelessWidget {
  const MotionEvent({
    super.key,
    required this.child,
    required this.builder,
    this.duration = Motion.normal,
    this.play = true,
  });
  final Widget child;
  final Widget Function(double, Widget) builder;
  final Duration duration;
  final bool play;
  @override
  Widget build(BuildContext context) {
    if (!play || !Motion.enabled(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      child: child,
      builder: (_, t, c) => t == 1 ? c! : builder(t, c!),
    );
  }
}

class PopIn extends StatelessWidget {
  const PopIn(this.child, {super.key, this.play = true, this.amount = .18});
  final Widget child;
  final bool play;
  final double amount;
  @override
  Widget build(BuildContext context) => MotionEvent(
    play: play,
    child: child,
    builder: (t, c) => Transform.scale(scale: 1 + amount * math.sin(math.pi * t), child: c),
  );
}

class FlashStatus extends StatelessWidget {
  const FlashStatus(this.status, {super.key, required this.changed});
  final bool changed;
  final String status;
  @override
  Widget build(BuildContext context) => MotionEvent(
    play: changed,
    key: ValueKey(status),
    duration: Motion.slow,
    builder: (t, child) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.primary
                .withValues(alpha: .5 * math.sin(math.pi * t)),
            blurRadius: 14,
          ),
        ],
      ),
      child: child,
    ),
    child: Text(status),
  );
}

class XpText extends StatelessWidget {
  const XpText(this.value, {super.key, this.start, this.prefix = '', this.style});
  final int value;
  final int? start;
  final String prefix;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    Widget label(int n) => Text('$prefix$n XP', style: style);
    if (!Motion.enabled(context)) return label(value);
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: start ?? value, end: value),
      duration: Motion.slow,
      curve: Motion.ease,
      builder: (_, v, _) => label(v),
    );
  }
}

class SmoothProgress extends StatelessWidget {
  const SmoothProgress({
    super.key,
    required this.value,
    this.color,
    this.backgroundColor,
    this.minHeight,
    this.semanticsLabel,
  });
  final double value;
  final Color? color, backgroundColor;
  final double? minHeight;
  final String? semanticsLabel;
  @override
  Widget build(BuildContext context) {
    Widget bar(double n) => LinearProgressIndicator(
      value: n,
      color: color,
      backgroundColor: backgroundColor,
      minHeight: minHeight,
      semanticsLabel: semanticsLabel,
    );
    if (!Motion.enabled(context)) return bar(value);
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: Motion.normal,
        curve: Motion.ease,
        builder: (_, v, _) => bar(v),
      ),
    );
  }
}
