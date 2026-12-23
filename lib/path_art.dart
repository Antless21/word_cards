import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

IconData lessonIcon(String id, int i) {
  if (i == 1) return Icons.forum_rounded;
  if (i == 2) return Icons.restaurant_rounded;
  return switch (id) {
    'food_drinks' => Icons.local_cafe_rounded,
    'family' => Icons.people_alt_rounded,
    'travel' => Icons.flight_takeoff_rounded,
    'work' => Icons.work_rounded,
    'study' => Icons.school_rounded,
    'home' => Icons.home_rounded,
    'shopping' => Icons.shopping_bag_rounded,
    'health' => Icons.favorite_rounded,
    'city' => Icons.location_city_rounded,
    _ => Icons.translate_rounded,
  };
}

class PathGrid extends CustomPainter {
  const PathGrid(this.p, this.step, this.top);
  final AppColors p;
  final double step, top;
  @override
  void paint(Canvas canvas, Size size) {
    final dx = size.width * .275;
    final brush = Paint()..color = p.primary.withValues(alpha: .052);
    canvas.clipRect(Offset.zero & size);
    for (int y = -1; top + step * (y - 1) < size.height; y++) {
      for (int x = -2; x <= 2; x++) {
        if ((x + y).isEven) continue;
        final center = Offset(size.width / 2 + x * dx, top + y * step);
        final diamond = Path()
          ..moveTo(center.dx, center.dy - step + 1)
          ..relativeLineTo(dx - 1, step - 1)
          ..relativeLineTo(1 - dx, step - 1)
          ..relativeLineTo(1 - dx, 1 - step)
          ..close();
        canvas.drawPath(diamond, brush);
      }
    }
  }

  @override
  bool shouldRepaint(PathGrid old) => p != old.p || step != old.step || top != old.top;
}

class PathLinks extends CustomPainter {
  PathLinks(this.p, this.points, this.completed, this.changing, this.reward)
    : super(repaint: reward);
  final AppColors p;
  final List<Offset> points;
  final int completed;
  final int? changing;
  final Animation<double>? reward;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < points.length - 1; i++) {
      final a = points[i], b = points[i + 1];
      canvas.drawLine(a, b, pen..color = p.border);
      if (i < completed) {
        final amount = i == changing
            ? const Interval(.36, .75, curve: Motion.smooth).transform(reward!.value)
            : 1.0;
        canvas.drawLine(a, Offset.lerp(a, b, amount)!, pen..color = p.primary);
      }
    }
  }

  @override
  bool shouldRepaint(PathLinks old) =>
      p != old.p ||
      completed != old.completed ||
      changing != old.changing ||
      points.length != old.points.length ||
      points.first != old.points.first ||
      points.last != old.points.last;
}

class PathDecoration extends StatelessWidget {
  const PathDecoration({
    super.key,
    required this.kind,
    required this.size,
    required this.scroll,
    required this.center,
    required this.animate,
  });
  final int kind;
  final double size, center;
  final ScrollController scroll;
  final bool animate;
  @override
  Widget build(BuildContext context) {
    final art = IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(size: Size.square(size), painter: _StillLife(context.palette, kind)),
      ),
    );
    if (!animate) return art;
    return AnimatedBuilder(
      animation: scroll,
      child: art,
      builder: (_, child) {
        final dy = scroll.hasClients && scroll.position.hasContentDimensions
            ? (center - scroll.offset - scroll.position.viewportDimension / 2) * .034
            : 0.0;
        return Transform.translate(offset: Offset(0, dy.clamp(-9.0, 9.0)), child: child);
      },
    );
  }
}

/// All objects are drawn in the same 100-unit space, with light from upper left.
class _StillLife extends CustomPainter {
  const _StillLife(this.p, this.kind);
  final AppColors p;
  final int kind;
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 100);
    final ink = p.primary, gold = p.gold, white = AppColors.light.surface;
    Color shade(Color v, [double k = .3]) => Color.lerp(v, AppColors.dark.onPrimary, k)!;
    Color tint(Color v, [double k = .4]) => Color.lerp(v, white, k)!;
    final lilac = tint(ink, .52), cream = tint(gold, .71);
    Paint fill(Color v) => Paint()..color = v;
    void oval(double x, double y, double w, double h, Color v) =>
        c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h), fill(v));
    void rect(double x, double y, double w, double h, double r, Color v) => c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
      fill(v),
    );
    void poly(List<double> coordinates, Color color) {
      c.drawPath(
        Path()..addPolygon([
          for (int i = 0; i < coordinates.length; i += 2)
            Offset(coordinates[i], coordinates[i + 1]),
        ], true),
        fill(color),
      );
    }

    void stroke(Path path, Color v, double width) => c.drawPath(
      path,
      Paint()
        ..color = v
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    oval(51, 86, 78, 15, p.primary.withValues(alpha: .14));
    switch (kind) {
      case 0:
        for (int i = 0; i < 3; i++) {
          final y = 65 - i * 16.0, x = i == 1 ? 14.0 : 8.0;
          final color = [ink, gold, lilac][i];
          poly([
            x,
            y,
            x + 46,
            y + 13,
            x + 78,
            y - 2,
            x + 78,
            y + 10,
            x + 46,
            y + 26,
            x,
            y + 12,
          ], shade(color));
          poly([x + 46, y + 15, x + 76, y + 1, x + 76, y + 8, x + 46, y + 23], cream);
          poly([x, y, x + 32, y - 15, x + 78, y - 2, x + 46, y + 13], color);
          poly([x + 6, y + 5, x + 11, y + 6, x + 11, y + 15, x + 6, y + 14], tint(color));
        }
        poly([31, 32, 49, 24, 70, 30, 53, 38], white);
        poly([65, 47, 70, 45, 70, 61, 67, 59, 65, 63], ink);
      case 1:
        c.save();
        c.translate(50, 50);
        c.rotate(.68);
        rect(-12, -48, 24, 27, 6, lilac);
        rect(-12, -31, 24, 59, 1, gold);
        rect(4, -31, 8, 59, 1, shade(gold, .16));
        rect(-10, -31, 6, 59, 1, tint(gold, .6));
        rect(-13, -36, 26, 10, 2, ink);
        rect(-13, -35, 26, 3, 1, lilac);
        poly([-12, 28, 12, 28, 0, 50], cream);
        poly([-5, 41, 5, 41, 0, 50], shade(ink));
        c.restore();
      case 2:
        void block(double x, double y, Color v, String letter) {
          rect(x, y, 31, 31, 4, v);
          poly([x + 30, y, x + 40, y - 6, x + 40, y + 24, x + 30, y + 31], shade(v));
          poly([x, y, x + 10, y - 6, x + 40, y - 6, x + 30, y], tint(v));
          final text = TextPainter(
            text: TextSpan(
              text: letter,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 21,
                color: shade(ink, .66),
                fontWeight: FontWeight.w900,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          text.paint(c, Offset(x + 15 - text.width / 2, y + 15 - text.height / 2));
          text.dispose();
        }
        block(9, 53, lilac, 'B');
        block(49, 53, tint(ink, .25), 'C');
        block(27, 18, tint(gold, .2), 'A');
      case 3:
        for (int i = -2; i <= 2; i++) {
          final v = Offset(math.sin(i * .83), -math.cos(i * .83));
          c.drawLine(
            const Offset(50, 43) + v * 33,
            const Offset(50, 43) + v * 40,
            fill(gold)
              ..strokeWidth = 4
              ..strokeCap = StrokeCap.round,
          );
        }
        oval(50, 82, 18, 14, ink);
        c.drawPath(
          Path()
            ..moveTo(37, 71)
            ..cubicTo(37, 58, 25, 60, 25, 41)
            ..cubicTo(25, 7, 75, 7, 75, 41)
            ..cubicTo(75, 58, 63, 59, 63, 71)
            ..close(),
          fill(gold),
        );
        oval(45, 37, 35, 38, tint(gold, .34));
        oval(38, 32, 9, 13, cream);
        stroke(
          Path()
            ..moveTo(46, 70)
            ..lineTo(42, 49)
            ..lineTo(50, 55)
            ..lineTo(58, 49)
            ..lineTo(54, 70),
          shade(gold, .23),
          3,
        );
        rect(35, 68, 30, 8, 4, lilac);
        rect(36, 77, 28, 6, 3, tint(ink));
      case 4:
        oval(48, 77, 83, 22, ink);
        oval(48, 73, 83, 21, lilac);
        stroke(
          Path()
            ..moveTo(72, 40)
            ..cubicTo(100, 31, 98, 68, 66, 65),
          tint(ink),
          8,
        );
        c.drawPath(
          Path()
            ..moveTo(15, 35)
            ..lineTo(20, 66)
            ..cubicTo(24, 80, 66, 80, 70, 65)
            ..lineTo(76, 35)
            ..close(),
          fill(tint(ink, .75)),
        );
        oval(45.5, 35, 61, 19, white);
        oval(45.5, 37, 51, 13, shade(gold, .50));
        rect(56, 48, 9, 17, 5, lilac);
        stroke(
          Path()
            ..moveTo(40, 23)
            ..cubicTo(50, 16, 30, 14, 42, 6),
          lilac,
          4,
        );
      default:
        oval(50, 73, 18, 20, shade(gold));
        oval(50, 19, 16, 18, tint(gold));
        c.drawPath(
          Path()
            ..moveTo(14, 71)
            ..cubicTo(38, 54, 10, 19, 50, 19)
            ..cubicTo(90, 19, 62, 54, 86, 71)
            ..close(),
          fill(gold),
        );
        rect(12, 65, 76, 10, 5, shade(gold, .17));
        rect(13, 64, 74, 6, 3, tint(gold, .45));
        stroke(
          Path()
            ..moveTo(34, 49)
            ..quadraticBezierTo(34, 33, 44, 31),
          cream,
          6,
        );
        oval(78, 23, 21, 21, ink);
        oval(78, 23, 9, 9, white);
    }
  }

  @override
  bool shouldRepaint(_StillLife old) => kind != old.kind || p != old.p;
}
