import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/widgets/pressable.dart';

/// Les cinq boutons d'action flottent au bas de la photo, juste au-dessus de la navigation.
///
/// Les cinq actions reprennent les cercles colorés de la maquette : retour, passer, j'aime, super like et boost.
/// Le super like affiche ce qu'il en reste, le boost s'illumine tant qu'il est actif.
class SwipeActionBar extends StatelessWidget {
  const SwipeActionBar({
    super.key,
    required this.onPass,
    required this.onRewind,
    required this.onBoost,
    required this.onSuperLike,
    required this.onLike,
    this.enabled = true,
    this.superLikesRemaining,
    this.boostActive = false,
  });

  final VoidCallback onPass;
  final VoidCallback onRewind;
  final VoidCallback onBoost;
  final VoidCallback onSuperLike;
  final VoidCallback onLike;

  /// False pendant qu'une action attend le serveur, ou quand il n'y a pas de profil.
  final bool enabled;

  /// Super likes restants aujourd'hui (null = illimité, ou pas encore connu : aucun compteur n'est alors affiché).
  final int? superLikesRemaining;
  final bool boostActive;

  static const Color boostColor = Color(0xFFA855F7);

  @override
  Widget build(BuildContext context) {
    final left = superLikesRemaining;
    VoidCallback? guard(VoidCallback action) => enabled ? action : null;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _RoundButton(
          label: 'Retour : annuler mon dernier choix',
          size: 40,
          iconSize: 22,
          asset: AppAssets.swipeRewindButton,
          icon: Icons.replay_rounded,
          onPressed: guard(onRewind),
        ),
        _RoundButton(
          label: 'Passer',
          size: 40,
          iconSize: 22,
          asset: AppAssets.swipePassButton,
          icon: Icons.close_rounded,
          onPressed: guard(onPass),
        ),
        _RoundButton(
          label: 'J’aime',
          size: 56,
          iconSize: 28,
          asset: AppAssets.swipeLikeButton,
          icon: Icons.favorite_rounded,
          onPressed: guard(onLike),
        ),
        _RoundButton(
          label: left == null
              ? 'Super like'
              : 'Super like, $left restant${left > 1 ? 's' : ''} aujourd’hui',
          size: 40,
          iconSize: 22,
          asset: AppAssets.swipeSuperButton,
          icon: Icons.star_rounded,
          badge: left == null ? null : '$left',
          onPressed: guard(onSuperLike),
        ),
        _RoundButton(
          label: boostActive ? 'Boost actif' : 'Boost : pousser mon profil',
          size: 40,
          iconSize: 22,
          asset: AppAssets.swipeBoostButton,
          icon: Icons.bolt_rounded,
          glow: boostActive ? SwipeActionBar.boostColor : null,
          onPressed: guard(onBoost),
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.label,
    required this.size,
    required this.iconSize,
    required this.asset,
    required this.icon,
    required this.onPressed,
    this.badge,
    this.glow,
  });

  final String label;
  final double size;
  final double iconSize;
  final String asset;
  final IconData icon;
  final String? badge;
  final Color? glow;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disabled = onPressed == null;

    final shadow = glow != null
        ? [BoxShadow(color: glow!.withAlpha(0x99), blurRadius: 18)]
        : const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ];

    // La zone tactile fait au moins 48 px même pour les petits boutons de 46.
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: Opacity(
        opacity: disabled ? 0.4 : 1,
        child: Pressable(
          onPressed: onPressed == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                },
          semanticLabel: label,
          borderRadius: BorderRadius.circular(size),
          pressedScale: 0.9,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: shadow,
                ),
                child: Image.asset(
                  key: ValueKey<String>('swipe-action-$asset'),
                  asset,
                  width: size,
                  height: size,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    icon,
                    size: iconSize,
                    color: Colors.white,
                  ),
                ),
              ),
              if (badge != null)
                Positioned(
                  top: -2,
                  right: -2,
                  child: ExcludeSemantics(
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 18, minHeight: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Palette.superLike,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: theme.scaffoldBackgroundColor, width: 2),
                      ),
                      child: Text(
                        badge!,
                        style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.white, fontSize: 11, height: 1),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
