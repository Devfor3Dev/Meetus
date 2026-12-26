import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// L'effet « glitch » de la vidéo de référence : l'écran se découpe en bandes décalées, les couleurs se
/// séparent, des blocs blancs et gris claquent, puis tout passe au noir. C'est un calcul sur une capture
/// de l'écran (rien n'est dessiné à la main), la même durée que la vidéo, environ 0,55 s.
class GlitchTransition extends StatelessWidget {
  const GlitchTransition({super.key, required this.progress, required this.snapshot});

  /// 0 → 1
  final Animation<double> progress;

  /// Capture de l'écran avant le match. Sans elle, l'effet joue sur fond noir.
  final ui.Image? snapshot;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _GlitchPainter(progress, snapshot),
        size: Size.infinite,
      ),
    );
  }
}

class _GlitchPainter extends CustomPainter {
  _GlitchPainter(this.progress, this.image) : super(repaint: progress);

  final Animation<double> progress;
  final ui.Image? image;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value.clamp(0.0, 1.0);
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = Colors.black);

    // Une « image » du glitch change toutes les ~55 ms : les bandes sautent au lieu de glisser.
    final step = (t * 10).floor();
    final random = math.Random(step * 7919 + 13);
    final intensity = math.sin(t * math.pi).clamp(0.0, 1.0);
    final img = image;

    if (img != null) {
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      final base = Paint()..filterQuality = FilterQuality.low;

      // Séparation des couches rouge, verte et bleue.
      final split = 3 + 16 * intensity;
      canvas.saveLayer(rect, Paint());
      for (final (color, dx) in [
        (const Color(0xFFFF0000), -split),
        (const Color(0xFF00FF00), 0.0),
        (const Color(0xFF0000FF), split),
      ]) {
        canvas.drawImageRect(
          img,
          src,
          rect.shift(Offset(dx, 0)),
          Paint()
            ..filterQuality = FilterQuality.low
            ..colorFilter = ColorFilter.mode(color, BlendMode.modulate)
            ..blendMode = BlendMode.plus,
        );
      }
      canvas.restore();

      // Bandes horizontales décalées.
      final bands = 4 + (intensity * 9).round();
      for (var i = 0; i < bands; i++) {
        final h = size.height * (0.02 + random.nextDouble() * 0.12);
        final y = random.nextDouble() * (size.height - h);
        final shift = (random.nextDouble() - 0.5) * size.width * 0.5 * intensity;
        final from = Rect.fromLTWH(0, y / size.height * img.height, img.width.toDouble(), h / size.height * img.height);
        canvas.drawImageRect(img, from, Rect.fromLTWH(shift, y, size.width, h), base);
      }
    }

    // Blocs blancs et gris clair, comme les carrés qui claquent dans la vidéo.
    final blocks = (intensity * 7).round();
    for (var i = 0; i < blocks; i++) {
      final w = size.width * (0.08 + random.nextDouble() * 0.7);
      final h = size.height * (0.012 + random.nextDouble() * 0.09);
      final x = random.nextDouble() * (size.width - w);
      final y = random.nextDouble() * (size.height - h);
      final gray = 200 + random.nextInt(56);
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), Paint()..color = Color.fromARGB(235, gray, gray, gray));
    }

    // Fondu vers le noir sur la fin.
    if (t > 0.7) {
      canvas.drawRect(rect, Paint()..color = Colors.black.withAlpha(((t - 0.7) / 0.3 * 255).round().clamp(0, 255)));
    }
  }

  @override
  bool shouldRepaint(_GlitchPainter old) => old.image != image;
}
