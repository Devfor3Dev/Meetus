import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/widgets/pressable.dart';
import 'swipe_metrics.dart';

/// Les cinq boutons sous la carte, dans l'ordre des maquettes : retour, passer, j'aime (le gros),
/// super like, boost. Les ronds sont les PNG découpés dans la planche de référence : on ne
/// redessine ni dégradé ni pictogramme.
///
/// Positions relevées sur la maquette : le gros bouton (62 pt) au centre, les quatre autres (52 pt)
/// à ±20,1 % et ±37,5 % de la largeur. Le bas du gros bouton est à 9 pt au-dessus de la barre du bas.
/// Le parent la place avec `Positioned(left: 0, right: 0, bottom: SwipeMetrics.buttonsBottom)`.
///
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

  static const double bigSize = SwipeMetrics.bigButton;
  static const double smallSize = SwipeMetrics.smallButton;

  final VoidCallback onPass;
  final VoidCallback onRewind;
  final VoidCallback onBoost;
  final VoidCallback onSuperLike;
  final VoidCallback onLike;

  /// False pendant qu'une action attend le serveur, ou quand il n'y a pas de profil.
  final bool enabled;

  /// Super likes restants aujourd'hui (null = illimité, ou pas encore connu : aucun compteur).
  final int? superLikesRemaining;
  final bool boostActive;

  static const Color boostColor = Color(0xFFA855F7);

  @override
  Widget build(BuildContext context) {
    final left = superLikesRemaining;
    VoidCallback? guard(VoidCallback action) => enabled ? action : null;

    return SizedBox(
      height: bigSize,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final centers = buttonCenters(constraints.maxWidth, five: true);

          Widget place(int slot, double size, Widget button) => Positioned(
                left: centers[slot] - size / 2,
                top: (bigSize - size) / 2,
                child: button,
              );

          return Stack(
            clipBehavior: Clip.none,
            children: [
              place(
                0,
                smallSize,
                _RoundButton(
                  label: 'Retour : annuler mon dernier choix',
                  size: smallSize,
                  asset: AppAssets.swipeRewindButton,
                  onPressed: guard(onRewind),
                ),
              ),
              place(
                1,
                smallSize,
                _RoundButton(
                  label: 'Passer',
                  size: smallSize,
                  asset: AppAssets.swipePassButton,
                  onPressed: guard(onPass),
                ),
              ),
              place(
                2,
                bigSize,
                _RoundButton(
                  label: 'J’aime',
                  size: bigSize,
                  asset: AppAssets.swipeLikeButton,
                  onPressed: guard(onLike),
                ),
              ),
              place(
                3,
                smallSize,
                _RoundButton(
                  label: left == null
                      ? 'Super like'
                      : 'Super like, $left restant${left > 1 ? 's' : ''} aujourd’hui',
                  size: smallSize,
                  asset: AppAssets.swipeSuperButton,
                  badge: left == null ? null : '$left',
                  onPressed: guard(onSuperLike),
                ),
              ),
              place(
                4,
                smallSize,
                _RoundButton(
                  label: boostActive ? 'Boost actif' : 'Boost : pousser mon profil',
                  size: smallSize,
                  asset: AppAssets.swipeBoostButton,
                  glow: boostActive ? boostColor : null,
                  onPressed: guard(onBoost),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.label,
    required this.size,
    required this.asset,
    required this.onPressed,
    this.badge,
    this.glow,
  });

  final String label;
  final double size;
  final String asset;
  final String? badge;
  final Color? glow;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disabled = onPressed == null;

    final shadow = glow != null
        ? [BoxShadow(color: glow!.withAlpha(0x99), blurRadius: 18)]
        : const [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(0, 3))];

    return Opacity(
      opacity: disabled ? 0.45 : 1,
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
          alignment: Alignment.center,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: shadow),
              child: Image.asset(
                key: ValueKey<String>('swipe-action-$asset'),
                asset,
                width: size,
                height: size,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                errorBuilder: (context, error, stackTrace) => DecoratedBox(
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Palette.flame),
                  child: SizedBox(width: size, height: size),
                ),
              ),
            ),
            if (badge != null)
              Positioned(
                top: -2,
                right: -2,
                child: ExcludeSemantics(
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Palette.superLike,
                      shape: BoxShape.circle,
                      border: Border.all(color: theme.scaffoldBackgroundColor, width: 2),
                    ),
                    child: Text(badge!, style: exo(11, FontWeight.w600, height: 1)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
