import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

const _tileDepth = 10.0;

enum TileState { completed, current, locked }

/// Tests are an independent shape variant: a test can also be locked or completed.
class IsometricTile extends StatefulWidget {
  const IsometricTile({
    super.key,
    required this.id,
    required this.state,
    required this.icon,
    required this.width,
    required this.label,
    this.stars = 0,
    this.test = false,
    this.onTap,
    this.celebration,
    this.unlock = false,
    this.pulse = true,
  });
  final String id, label;
  final TileState state;
  final IconData icon;
  final int stars;
  final double width;
  final bool test, unlock, pulse;
  final Animation<double>? celebration;
  final VoidCallback? onTap;
  @override
  State<IsometricTile> createState() => _TileState();
}

class _TileState extends State<IsometricTile> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    final current = widget.state == TileState.current;
    final enabled = widget.state != TileState.locked && widget.onTap != null;
    final width = widget.width;
    final h = width * .56;
    final p = context.palette;
    final motion = Motion.enabled(context);
    return Semantics(
      label: widget.label,
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      onTap: enabled ? widget.onTap : null,
      child: InkWell(
        key: ValueKey('lesson-${widget.id}'),
        onTap: enabled ? widget.onTap : null,
        splashFactory: NoSplash.splashFactory,
        customBorder: const StadiumBorder(),
        onHighlightChanged: (v) {
          if (mounted && motion && down != v) setState(() => down = v);
        },
        child: SizedBox(
          width: width,
          height: h + _tileDepth,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: down && motion ? 1 : 0),
            duration: Motion.time(context, Motion.fast),
            curve: Motion.ease,
            builder: (_, press, _) => AnimatedBuilder(
              animation: widget.celebration ?? const AlwaysStoppedAnimation(1.0),
              builder: (_, _) {
                final t = motion ? widget.celebration?.value ?? 1.0 : 1.0;
                final reveal = widget.unlock
                    ? const Interval(.60, 1, curve: Curves.easeOutCubic).transform(t)
                    : 1.0;
                final locked = widget.state == TileState.locked || reveal < .48;
                final done = widget.state == TileState.completed;
                final bounce = done ? math.sin(math.pi * (t / .32).clamp(0, 1)) * 12 : 0.0;
                final depth = _tileDepth - press * 7 - (1 - reveal) * 7;
                final dy = _tileDepth - depth - bounce;
                final foreground = locked
                    ? p.onDisabled
                    : current
                    ? AppColors.light.surface
                    : p.textPrimary;
                final icon = widget.test
                    ? Icons.emoji_events_rounded
                    : locked
                    ? Icons.lock_rounded
                    : done
                    ? Icons.check_rounded
                    : widget.icon;
                return Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    if (current && !locked)
                      _Beacon(width: width, active: motion && widget.pulse, offset: dy),
                    Positioned(
                      top: dy,
                      left: 0,
                      width: width,
                      height: h,
                      child: CustomPaint(
                        painter: _Diamond(
                          p,
                          locked ? TileState.locked : widget.state,
                          depth,
                          widget.test,
                        ),
                        child: Center(
                          child: Icon(icon, color: foreground, size: h * .44),
                        ),
                      ),
                    ),
                    if (widget.test && (locked || done))
                      Positioned(
                        top: dy + h * .4,
                        left: width * .69,
                        child: Icon(
                          locked ? Icons.lock_outline : Icons.check_rounded,
                          size: h * .22,
                          color: foreground,
                        ),
                      ),
                    if (widget.unlock && reveal > .46 && reveal < 1)
                      Positioned(
                        top: -reveal * h * .45,
                        child: Opacity(
                          opacity: 1 - reveal,
                          child: Icon(Icons.lock_open_rounded, color: p.gold, size: 28),
                        ),
                      ),
                    if (done && widget.stars > 0)
                      Positioned(
                        top: dy - 10,
                        child: Row(
                          children: [
                            for (int n = 0; n < 3; n++)
                              Transform.scale(
                                scale: Interval(
                                  .14 + n * .085,
                                  .31 + n * .085,
                                  curve: Curves.easeOutBack,
                                ).transform(t),
                                child: Icon(
                                  n < widget.stars
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  size: h * .26,
                                  color: n < widget.stars ? p.gold : p.outline,
                                  shadows: [Shadow(color: p.background, blurRadius: 4)],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Beacon extends StatefulWidget {
  const _Beacon({required this.width, required this.active, required this.offset});
  final double width, offset;
  final bool active;
  @override
  State<_Beacon> createState() => _BeaconState();
}

class _BeaconState extends State<_Beacon> with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(vsync: this, duration: Motion.pulse);
  @override
  void initState() {
    super.initState();
    if (widget.active) pulse.repeat();
  }

  @override
  void didUpdateWidget(_Beacon old) {
    super.didUpdateWidget(old);
    if (widget.active == old.active) return;
    if (widget.active) {
      pulse.repeat();
    } else {
      pulse.stop();
    }
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: pulse,
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: p.gold),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                child: Text(
                  'Начать',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: ThemeData.estimateBrightnessForColor(p.gold) == Brightness.dark
                        ? AppColors.light.surface
                        : AppColors.dark.onAccent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          builder: (_, label) {
            final wave = widget.active ? .5 - .5 * math.cos(2 * math.pi * pulse.value) : .5;
            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: -widget.width * .16,
                  bottom: -widget.width * .16,
                  child: RepaintBoundary(
                    child: Opacity(
                      opacity: .55 + wave * .4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: .5,
                            colors: [
                              p.primary.withValues(alpha: .68),
                              p.primary.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: widget.width * .56 + _tileDepth + Spacing.sm + wave * 4 - widget.offset,
                  child: label!,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Path diamondPath(Size size) {
  final w = size.width, h = size.height;
  final points = [Offset(w / 2, 0), Offset(w, h / 2), Offset(w / 2, h), Offset(0, h / 2)];
  const r = .145;
  final path = Path()..moveTo(w * .5 * (1 - r), h * .5 * r);
  for (int i = 0; i < 4; i++) {
    final v = points[i], next = points[(i + 1) % 4];
    final end = Offset.lerp(v, next, r)!, before = Offset.lerp(v, next, 1 - r)!;
    path.quadraticBezierTo(v.dx, v.dy, end.dx, end.dy);
    path.lineTo(before.dx, before.dy);
  }
  return path..close();
}

class _Diamond extends CustomPainter {
  const _Diamond(this.p, this.state, this.depth, this.test);
  final AppColors p;
  final TileState state;
  final double depth;
  final bool test;
  @override
  void paint(Canvas canvas, Size size) {
    final path = diamondPath(size);
    final current = state == TileState.current;
    final locked = state == TileState.locked;
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    final base = current
        ? mix(p.primary, AppColors.light.primary, .62)
        : locked
        ? p.disabled
        : mix(p.surfaceHigh, p.primary, .40);
    final lip = mix(base, AppColors.dark.onPrimary, locked ? .20 : .50);
    final brush = Paint()..color = lip;
    // Fill the vertical gap even at the rounded tips.
    canvas.drawPath(path.shift(Offset(0, depth)), brush);
    canvas.drawRect(
      Rect.fromLTWH(size.width * .043, size.height * .5, size.width * .914, depth),
      brush,
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            mix(
              base,
              p.primary,
              current
                  ? .67
                  : locked
                  ? .10
                  : .25,
            ),
            base,
            mix(base, p.background, current ? .15 : .06),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (test ? 2.5 : 1.2)
        ..color = test
            ? p.gold.withValues(alpha: locked ? .53 : 1)
            : current
            ? AppColors.light.surface.withValues(alpha: .58)
            : p.primary.withValues(alpha: locked ? .16 : .52),
    );
  }

  @override
  bool shouldRepaint(_Diamond old) =>
      p != old.p || state != old.state || depth != old.depth || test != old.test;
}
