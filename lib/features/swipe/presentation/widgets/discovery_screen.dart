import 'package:flutter/material.dart';

import '../../../../core/theme/palette.dart';
import '../../domain/swipe_models.dart';
import 'media_surface.dart';
import 'profile_headline.dart';
import 'swipe_metrics.dart';

/// Libellé de présence : « En ligne », ou depuis quand la personne est passée. `null` quand on ne
/// sait pas ou que c'est trop vieux pour être utile.
String? presenceLabel(SwipeProfile profile, {DateTime? now}) {
  if (profile.isOnline) return 'En ligne';
  final last = profile.lastActiveAt;
  if (last == null) return null;
  final ago = (now ?? DateTime.now()).difference(last);
  if (ago.isNegative || ago.inMinutes < 1) return 'En ligne';
  if (ago.inMinutes < 60) return 'Actif il y a ${ago.inMinutes} min';
  if (ago.inHours < 24) return 'Actif il y a ${ago.inHours} h';
  if (ago.inDays < 7) return 'Actif il y a ${ago.inDays} j';
  return null;
}

/// Vrai pour les profils en ligne ou passés dans les dernières 24 h.
bool isRecentlyActive(SwipeProfile profile, {DateTime? now}) {
  if (profile.isOnline) return true;
  final last = profile.lastActiveAt;
  if (last == null) return false;
  return (now ?? DateTime.now()).difference(last).inHours < 24;
}

/// L'onglet Explorer, calqué sur la maquette du milieu (celle qui avait l'étincelle).
///
/// En haut, deux pastilles accolées : « Likes reçus » et « Top Picks » (la sélectionnée est blanche).
/// Dessous, « Recently Active » puis « Recommended » en grille de deux colonnes (cartes de
/// 170 × 222 pt, rayon 18, bord clair), prénom et âge en bas, point vert et présence au-dessus.
class DiscoveryScreen extends StatefulWidget {
  const DiscoveryScreen({
    super.key,
    required this.recommendations,
    required this.givenLikes,
    required this.canViewLikes,
  });

  final List<FeedItem> recommendations;
  final List<SwipeProfile> givenLikes;
  final bool canViewLikes;

  @override
  State<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends State<DiscoveryScreen> {
  static const int _collapsedCount = 4;

  bool _showLikes = false;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final profiles = [for (final item in widget.recommendations) item.profile];
    final recent = profiles.where(isRecentlyActive).take(4).toList();
    final canExpand = profiles.length > _collapsedCount;
    final recommended = _expanded ? profiles : profiles.take(_collapsedCount).toList();
    final likes = widget.givenLikes;

    return ColoredBox(
      color: Palette.darkBackground,
      child: CustomScrollView(
        physics: const ClampingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: top),
              child: Center(
                child: _Toggle(
                  likesSelected: _showLikes,
                  onChanged: (likesSelected) => setState(() => _showLikes = likesSelected),
                ),
              ),
            ),
          ),
          if (_showLikes) ...[
            if (!widget.canViewLikes)
              const SliverFillRemaining(hasScrollBody: false, child: _LockedLikes())
            else ...[
              const SliverToBoxAdapter(child: _SectionTitle('Tes likes', topGap: 25)),
              _Grid(profiles: likes),
            ],
          ] else ...[
            if (recent.isNotEmpty) ...[
              const SliverToBoxAdapter(child: _SectionTitle('Recently Active', topGap: 25)),
              _Grid(profiles: recent),
            ],
            if (recommended.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: _SectionTitle(
                  'Recommended',
                  topGap: recent.isEmpty ? 25 : 34,
                  trailing: canExpand
                      ? _TextAction(
                          label: _expanded ? 'See Less' : 'See More',
                          onTap: () => setState(() => _expanded = !_expanded),
                        )
                      : null,
                ),
              ),
              _Grid(profiles: recommended),
            ],
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }
}

/// Deux pastilles accolées de 32 pt. Celle qui est choisie est blanche, texte noir.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.likesSelected, required this.onChanged});

  final bool likesSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TogglePill(label: 'Likes reçus', selected: likesSelected, onTap: () => onChanged(true)),
        _TogglePill(label: 'Top Picks', selected: !likesSelected, onTap: () => onChanged(false)),
      ],
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ExcludeSemantics(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? Colors.white : const Color(0xFF262626),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              label,
              style: exo(14.5, FontWeight.w500, color: selected ? Colors.black : Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {required this.topGap, this.trailing});

  final String text;
  final double topGap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(SwipeMetrics.screenPadding, topGap, SwipeMetrics.screenPadding, 17),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: Text(text, style: exo(20.5, FontWeight.w700, height: 1.2))),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(label, style: exo(13, FontWeight.w400)),
          ),
        ),
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.profiles});

  final List<SwipeProfile> profiles;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: SwipeMetrics.screenPadding),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 19,
          crossAxisSpacing: 17,
          childAspectRatio: 170.5 / 222,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => _ProfileTile(
            key: ValueKey<int>(profiles[index].id),
            profile: profiles[index],
          ),
          childCount: profiles.length,
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({super.key, required this.profile});

  final SwipeProfile profile;

  @override
  Widget build(BuildContext context) {
    final presence = presenceLabel(profile);
    final online = profile.isOnline;

    return Semantics(
      label: [profile.headline, if (presence != null) presence].join(', '),
      child: ExcludeSemantics(
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x1AFFFFFF)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              fit: StackFit.expand,
              children: [
                MediaSurface(profile: profile, media: profile.lead, player: null),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 130,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xD9000000), Color(0x00000000)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 48,
                  bottom: 12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (presence != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Row(
                            children: [
                              if (online) ...[
                                const DecoratedBox(
                                  decoration:
                                      BoxDecoration(shape: BoxShape.circle, color: Palette.online),
                                  child: SizedBox(width: 7, height: 7),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  presence,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: exo(10.5, FontWeight.w400,
                                      color: Colors.white.withAlpha(0xB3), height: 1.2),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Text(
                        profile.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: exo(17.5, FontWeight.w600, height: 1.2),
                      ),
                    ],
                  ),
                ),
                const Positioned(
                  right: 14,
                  bottom: 13,
                  child: DecoratedBox(
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Color(0x8C3A3A3C)),
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: Icon(Icons.star_rounded, size: 17, color: Color(0xFF2AA9F0)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LockedLikes extends StatelessWidget {
  const _LockedLikes();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF1C1C1E)),
            child: const Icon(Icons.lock_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 20),
          Text('Découvre qui t’a liké',
              textAlign: TextAlign.center, style: exo(20.5, FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            'Cette liste est réservée aux abonnés.',
            textAlign: TextAlign.center,
            style: exo(15, FontWeight.w400, color: Colors.white.withAlpha(0xB3), height: 1.4),
          ),
        ],
      ),
    );
  }
}
