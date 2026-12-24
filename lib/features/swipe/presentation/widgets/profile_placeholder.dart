import 'package:flutter/material.dart';

import '../../../../core/theme/palette.dart';

/// Fond d'une carte tant que le média charge, ou quand il est indisponible : un dégradé propre à chaque profil,
/// avec son initiale. Les teintes restent dans la gamme bordeaux de l'application.
class ProfilePlaceholder extends StatelessWidget {
  const ProfilePlaceholder({super.key, required this.profileId, required this.initial});

  final int profileId;
  final String initial;

  static const List<List<Color>> _gradients = [
    [Palette.wine, Palette.wineDeep],
    [Color(0xFFC2184A), Color(0xFF3A0A19)],
    [Color(0xFF8E2A55), Color(0xFF1F0A14)],
    [Color(0xFFB5367A), Color(0xFF2A0712)],
    [Color(0xFF7A1F3D), Color(0xFF120508)],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = _gradients[profileId.abs() % _gradients.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
      ),
      child: Center(
        child: ExcludeSemantics(
          child: Text(
            initial.isEmpty ? '' : String.fromCharCode(initial.runes.first).toUpperCase(),
            style: Theme.of(context).textTheme.displayLarge?.copyWith(
                  color: Colors.white24,
                  fontSize: 160,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ),
    );
  }
}
