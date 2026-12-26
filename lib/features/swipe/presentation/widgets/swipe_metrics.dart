import 'package:flutter/material.dart';

import '../../../../core/theme/typography.dart';

/// Mesures relevées sur les maquettes, ramenées à un écran de 393 pt de large.
///
/// Si une valeur change ici, elle change partout : la carte, la fiche, la barre de boutons et
/// l'écran Explorer s'appuient sur les mêmes nombres.
abstract final class SwipeMetrics {
  /// Marge gauche et droite des segments, du menu, du nom.
  static const double screenPadding = 16;

  /// Hauteur utile de la barre du bas (la zone du geste système s'ajoute dessous).
  static const double navHeight = 56;

  static const double smallButton = 52;
  static const double bigButton = 62;

  /// Distance du centre de l'écran au centre des boutons, en part de la largeur.
  /// Relevé : ±79 pt et ±147,5 pt sur 393 pt.
  static const double innerButtonOffset = 0.201;
  static const double outerButtonOffset = 0.375;

  /// Le bas du gros bouton se trouve à 9 pt au-dessus de la barre du bas.
  static const double buttonsBottom = 9;

  /// Le bas de la bio se trouve à 95 pt au-dessus de la barre du bas.
  static const double infoBottom = 95;

  /// Rose du liseré de l'onglet actif, mesuré sur la maquette.
  static const Color tabLine = Color(0xFFFF3376);
}

/// Exo 2 avec les graisses statiques du projet. Blanc par défaut.
TextStyle exo(
  double size,
  FontWeight weight, {
  Color color = Colors.white,
  double? height,
  double letterSpacing = 0,
}) =>
    TextStyle(
      fontFamily: AppTypography.family,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

/// Centres des cinq (ou trois) boutons ronds pour une largeur donnée.
List<double> buttonCenters(double width, {required bool five}) {
  final middle = width / 2;
  final inner = width * SwipeMetrics.innerButtonOffset;
  final outer = width * SwipeMetrics.outerButtonOffset;
  return five
      ? [middle - outer, middle - inner, middle, middle + inner, middle + outer]
      : [middle - inner, middle, middle + inner];
}
