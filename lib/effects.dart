import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

import 'settings_service.dart';
import 'theme.dart';

final effects = Effects();

class Effects {
  AudioPlayer? _player;
  bool enabled = false;
  void answer(bool right) => play(right ? 'correct' : 'wrong');
  Future<void> play(String name) async {
    if (!enabled || !settings.sound) return;
    try {
      final p = _player ??= AudioPlayer();
      await p.stop();
      if (settings.sound) await p.play(AssetSource('sounds/$name.wav'), volume: .65);
    } catch (e) {
      debugPrint('Sound: $e');
    }
  }
}

class Celebration extends StatelessWidget {
  const Celebration({super.key, required this.child, required this.active});
  final Widget child;
  final bool active;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: active ? 1 : 0),
      duration: const Duration(milliseconds: 1500),
      child: child,
      builder: (context, t, content) => CustomPaint(
        foregroundPainter: active ? _Confetti(t, context.palette) : null,
        child: content,
      ),
    );
  }
}

class _Confetti extends CustomPainter {
  final double t;
  final AppColors c;
  _Confetti(this.t, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final rng = Random(72), p = Paint();
    for (int i = 0; i < 54; i++) {
      final x = size.width * (.5 + (rng.nextDouble() - .5) * t * 1.3);
      final y = size.height * (.65 - (1.4 + rng.nextDouble() * 2) * t + 3.4 * t * t);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * (5 + rng.nextDouble() * 12));
      p.color = [c.success, c.primary, c.accent, c.textPrimary][i % 4].withValues(alpha: 1 - t * t);
      canvas.drawRect(const Rect.fromLTWH(-3, -5, 6, 10), p);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.t != t;
}
