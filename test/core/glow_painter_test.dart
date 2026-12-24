import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/widgets/glow_background.dart';

void main() {
  test('la lueur vaut 1 au centre et 0 au bord', () {
    expect(GlowPainter.falloff(0), 1);
    expect(GlowPainter.falloff(1), 0);
  });

  test('la lueur ne fait que décroître avec la distance', () {
    var previous = GlowPainter.falloff(0);
    for (var d = 0.05; d <= 1.0; d += 0.05) {
      final current = GlowPainter.falloff(d);
      expect(current, lessThanOrEqualTo(previous), reason: 'd=$d');
      previous = current;
    }
  });

  test('au tiers de la hauteur de l’ellipse, il reste moins de la moitié', () {
    // Mesuré sur PyCharm : à 40 % de la hauteur de la fenêtre, il reste environ le tiers.
    expect(GlowPainter.falloff(0.65), inInclusiveRange(0.2, 0.4));
  });

  test('les valeurs hors de 0 à 1 sont ramenées dans l’intervalle', () {
    expect(GlowPainter.falloff(-1), 1);
    expect(GlowPainter.falloff(5), 0);
  });
}
