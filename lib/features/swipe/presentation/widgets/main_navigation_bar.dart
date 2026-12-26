import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/theme/palette.dart';
import 'swipe_metrics.dart';

/// Barre du bas : quatre onglets (Swipe, Explorer, Messages, Profil). L'onglet étincelle des
/// maquettes n'existe plus.
///
/// Fond #090909, onglet actif sur un carré de 56 pt avec un liseré rose en haut qui s'estompe vers le
/// bas, icônes SVG blanches (roses pour l'actif).
///
/// Hauteur fixe. Ne remettez jamais un `Center` ou un `Expanded` vertical ici sans `SizedBox` autour :
/// il prendrait toute la hauteur du Scaffold et les icônes se retrouveraient au milieu de l'écran.
class MainNavigationBar extends StatelessWidget {
  const MainNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.badges = const {},
  });

  static const double height = SwipeMetrics.navHeight;
  static const Color background = Color(0xFF090909);

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  /// Nombre à afficher en pastille sur un onglet (index → compteur). 0 ou absent : rien.
  final Map<int, int> badges;

  static final List<({String label, String asset, double size})> _destinations = [
    (label: 'Swipe', asset: AppAssets.navSwipe, size: 26),
    (label: 'Explorer', asset: AppAssets.navExplore, size: 24),
    (label: 'Messages', asset: AppAssets.navMessages, size: 26),
    (label: 'Profil', asset: AppAssets.navProfile, size: 26),
  ];

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: background,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              for (var index = 0; index < _destinations.length; index++)
                Expanded(
                  child: _Destination(
                    label: _destinations[index].label,
                    asset: _destinations[index].asset,
                    size: _destinations[index].size,
                    selected: selectedIndex == index,
                    badge: badges[index] ?? 0,
                    onTap: () => onDestinationSelected(index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.label,
    required this.asset,
    required this.size,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final String label;
  final String asset;
  final double size;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ExcludeSemantics(
            child: SizedBox(
              height: MainNavigationBar.height,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (selected)
                    const SizedBox(
                      width: 56,
                      height: MainNavigationBar.height,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x59FF3376), Color(0x00FF3376)],
                          ),
                          border: Border(top: BorderSide(color: SwipeMetrics.tabLine, width: 2)),
                        ),
                      ),
                    ),
                  SvgPicture.asset(
                    asset,
                    width: size,
                    height: size,
                    colorFilter: ColorFilter.mode(selected ? Palette.flame : Colors.white, BlendMode.srcIn),
                  ),
                  if (badge > 0)
                    Positioned(
                      top: 7,
                      right: 14,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Palette.flame,
                          shape: BoxShape.circle,
                          border: Border.all(color: MainNavigationBar.background, width: 2),
                        ),
                        child: Text(badge > 99 ? '99+' : '$badge', style: exo(10, FontWeight.w700, height: 1)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
