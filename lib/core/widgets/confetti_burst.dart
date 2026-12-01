import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../animation/motion.dart';

/// Pluie de confettis, jouée une seule fois. Sert de repli tant que le lottie de
/// bienvenue n'est pas là, et peut aussi l'accompagner. Rien n'est dessiné avec
/// « réduire les animations ».
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key, this.pieces = 72, this.seed = 7});

  final int pieces;
  final int seed;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  static const List<Color> _palette = [
    Color(0xFFFF436F),
    Color(0xFFFFFFFF),
    Color(0xFFE11D52),
    Color(0xFF0595EC),
    Color(0xFFFFC857),
    Color(0xFF52FF8E),
  ];

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  late final List<_Piece> _pieces;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final random = math.Random(widget.seed);
    _pieces = List<_Piece>.generate(widget.pieces, (_) {
      return _Piece(
        x: random.nextDouble(),
        drift: (random.nextDouble() - 0.5) * 0.35,
        speed: 0.55 + random.nextDouble() * 0.7,
        delay: random.nextDouble() * 0.25,
        size: 6 + random.nextDouble() * 7,
        spin: (random.nextDouble() - 0.5) * 14,
        color: _palette[random.nextInt(_palette.length)],
        round: random.nextBool(),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!Motion.reduced(context)) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.infinite,
          painter: _ConfettiPainter(pieces: _pieces, animation: _controller),
        ),
      ),
    );
  }
}

class _Piece {
  const _Piece({
    required this.x,
    required this.drift,
    required this.speed,
    required this.delay,
    required this.size,
    required this.spin,
    required this.color,
    required this.round,
  });

  final double x;
  final double drift;
  final double speed;
  final double delay;
  final double size;
  final double spin;
  final Color color;
  final bool round;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.pieces, required this.animation}) : super(repaint: animation);

  final List<_Piece> pieces;
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    final paint = Paint();
    for (final piece in pieces) {
      final local = ((t - piece.delay) / (1 - piece.delay)).clamp(0.0, 1.0).toDouble();
      if (local <= 0) continue;
      final eased = local * local * (0.6 + 0.4 * local);
      final dx = (piece.x + piece.drift * local) * size.width +
          math.sin(local * 9 + piece.x * 20) * 12;
      final dy = -piece.size * 2 + eased * (size.height * 0.95) * piece.speed;
      final fade = local < 0.8 ? 1.0 : (1 - local) / 0.2;
      paint.color = piece.color.withAlpha((255 * fade).round());

      canvas
        ..save()
        ..translate(dx, dy)
        ..rotate(piece.spin * local);
      if (piece.round) {
        canvas.drawCircle(Offset.zero, piece.size / 2.4, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: piece.size, height: piece.size * 0.5),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.pieces != pieces;
}
