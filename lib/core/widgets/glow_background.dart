import 'package:flutter/material.dart';

import '../animation/motion.dart';
import '../theme/loveline_colors.dart';

/// Lueur d'ambiance derrière les écrans, comme sur PyCharm, la barre de recherche de
/// Windows 11 ou le profil YouTube : une tache de couleur qui part du bord haut et
/// s'éteint avant le milieu de l'écran, sur un fond presque noir.
///
/// Géométrie, relevée sur les captures de référence :
/// * la tache principale est une ellipse centrée juste au-dessus du bord haut
///   (`-4 %` de la hauteur). Elle fait 100 % de la largeur en horizontal et 55 % de
///   la hauteur en vertical. L'intensité tombe en courbe douce (smoothstep) et vaut
///   zéro au bord de l'ellipse. À 40 % de la hauteur, il reste environ le tiers de
///   l'intensité de départ, comme sur PyCharm ;
/// * un reflet plus clair, 62 % de large et 30 % de haut, se déplace en sens inverse.
///   C'est lui qui donne l'impression de deux teintes voisines, bleu-vert puis vert
///   sur PyCharm, bordeaux puis rose flamme ici ;
/// * [progress] (0 à 1) fait glisser les deux taches l'une vers l'autre au fil des
///   étapes. Le déplacement est le seul mouvement de la lueur, et il montre où en est
///   la personne. Avec « réduire les animations », il saute sans transition.
///
/// Le dessin est isolé dans un RepaintBoundary : l'apparition du clavier ou une
/// transition d'étape ne le redessine pas.
class GlowBackground extends StatelessWidget {
  const GlowBackground({super.key, required this.child, this.progress = 0});

  final Widget child;

  /// Avancement dans le parcours, entre 0 et 1.
  final double progress;

  static const Duration _drift = Duration(milliseconds: 900);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<LovelineColors>()!;
    final target = progress.clamp(0.0, 1.0).toDouble();

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: theme.scaffoldBackgroundColor),
        RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: target),
            duration: Motion.reduced(context) ? Duration.zero : _drift,
            curve: Motion.out,
            builder: (context, value, _) => CustomPaint(
              size: Size.infinite,
              painter: GlowPainter(
                progress: value,
                primary: colors.glowPrimary,
                primaryAlpha: colors.glowPrimaryAlpha,
                secondary: colors.glowSecondary,
                secondaryAlpha: colors.glowSecondaryAlpha,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class GlowPainter extends CustomPainter {
  const GlowPainter({
    required this.progress,
    required this.primary,
    required this.primaryAlpha,
    required this.secondary,
    required this.secondaryAlpha,
  });

  final double progress;
  final Color primary;
  final double primaryAlpha;
  final Color secondary;
  final double secondaryAlpha;

  static const List<double> _stops = [0, 0.14, 0.28, 0.42, 0.56, 0.7, 0.85, 1];

  /// Intensité relative à la distance normalisée du centre : 1 au centre, 0 au bord.
  static double falloff(double distance) {
    final x = distance.clamp(0.0, 1.0).toDouble();
    return 1 - x * x * (3 - 2 * x);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;

    _blob(
      canvas,
      center: Offset(w * _lerp(0.28, 0.72, progress), -h * 0.04),
      radiusX: w,
      radiusY: h * 0.55,
      color: primary,
      alpha: primaryAlpha,
    );
    _blob(
      canvas,
      center: Offset(w * _lerp(0.78, 0.30, progress), -h * 0.02),
      radiusX: w * 0.62,
      radiusY: h * 0.30,
      color: secondary,
      alpha: secondaryAlpha,
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  void _blob(
    Canvas canvas, {
    required Offset center,
    required double radiusX,
    required double radiusY,
    required Color color,
    required double alpha,
  }) {
    final colors = <Color>[
      for (final stop in _stops) color.withAlpha((255 * alpha * falloff(stop)).round()),
    ];
    final paint = Paint()
      ..shader = RadialGradient(colors: colors, stops: _stops)
          .createShader(Rect.fromCircle(center: Offset.zero, radius: radiusX));

    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(1, radiusY / radiusX)
      ..drawCircle(Offset.zero, radiusX, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(GlowPainter old) {
    return old.progress != progress ||
        old.primary != primary ||
        old.primaryAlpha != primaryAlpha ||
        old.secondary != secondary ||
        old.secondaryAlpha != secondaryAlpha;
  }
}
