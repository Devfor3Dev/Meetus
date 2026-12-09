import 'package:flutter/material.dart';

import '../../../../core/theme/palette.dart';
import '../../domain/swipe_models.dart';

/// Coche à côté du nom, comme sur TikTok ou Facebook, avec une couleur par statut :
/// vérifié (bleu), premium (argent), gold (or), équipe Loveline (rose flamme).
/// Le libellé est lu par les lecteurs d'écran et affiché en appui long : la couleur n'est jamais le seul indice.
class ProfileBadgeIcon extends StatelessWidget {
  const ProfileBadgeIcon({super.key, required this.badge, this.size = 22});

  final ProfileBadge badge;
  final double size;

  static Color colorOf(BadgeKind kind) => switch (kind) {
        BadgeKind.verified => const Color(0xFF1D9BF0),
        BadgeKind.premium => const Color(0xFFC9D3E0),
        BadgeKind.gold => const Color(0xFFF5B301),
        BadgeKind.team => Palette.flame,
      };

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: badge.label,
      child: Semantics(
        label: badge.label,
        child: ExcludeSemantics(
          child: Icon(Icons.verified, size: size, color: colorOf(badge.kind)),
        ),
      ),
    );
  }
}
