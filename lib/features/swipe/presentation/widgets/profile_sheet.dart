import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/widgets/pressable.dart';
import '../../data/media_cache.dart';
import '../../domain/swipe_models.dart';
import 'card_player.dart';
import 'discovery_screen.dart' show presenceLabel;
import 'media_surface.dart';
import 'profile_badge_icon.dart';
import 'profile_headline.dart';
import 'swipe_metrics.dart';
import 'video_pool.dart';

/// Ce que la personne a choisi depuis la fiche. `null` : elle est simplement revenue en arrière.
enum ProfileSheetResult { like, pass, superLike }

/// Ouvre la fiche détaillée en plein écran.
Future<ProfileSheetResult?> showProfileSheet(BuildContext context,
    {required FeedItem item, required MediaCache cache, required VideoPool pool}) {
  return Navigator.of(context).push<ProfileSheetResult>(
    PageRouteBuilder(
      pageBuilder: (context, animation, secondaryAnimation) =>
          ProfileSheet(item: item, cache: cache, pool: pool),
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final slide = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: const Cubic(0.23, 1, 0.32, 1)));
        return FadeTransition(opacity: animation, child: SlideTransition(position: slide, child: child));
      },
    ),
  );
}

/// Fiche d'un profil, calquée sur la maquette de droite.
///
/// La photo prend tout l'écran. En haut : prénom et âge à gauche, flèche vers le bas à droite
/// (rond de 36 pt), puis les segments 20 pt plus bas. Un panneau de verre (flou, rayon 24, bord
/// clair) remonte à 59 % de la hauteur, avec 5 pt de marge de chaque côté. Trois boutons ronds
/// flottent en bas.
///
/// Les photos sont alignées à l'horizontale : on glisse, on touche le tiers gauche ou droit de
/// l'image, ou on touche une vignette dans la bande « Photos » du panneau.
class ProfileSheet extends StatefulWidget {
  const ProfileSheet({super.key, required this.item, required this.cache, required this.pool});

  final FeedItem item;
  final MediaCache cache;

  /// Le même pool que la pile de cartes : trois décodeurs au total, fiche comprise.
  final VideoPool pool;

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  final PageController _pageController = PageController();
  int _page = 0;

  SwipeProfile get profile => widget.item.profile;

  void _go(int index) {
    final last = profile.media.length - 1;
    final target = index.clamp(0, last).toInt();
    if (target == _page || !_pageController.hasClients) return;
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 260),
      curve: const Cubic(0.23, 1, 0.32, 1),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = profile.media;
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final buttonsBottom = (padding.bottom < 12 ? 12.0 : padding.bottom) + 5;

    return Scaffold(
      backgroundColor: Palette.darkBackground,
      body: Stack(
        children: [
          Positioned.fill(
            child: PageView.builder(
              controller: _pageController,
              itemCount: media.length,
              onPageChanged: (index) => setState(() => _page = index),
              itemBuilder: (context, index) => _SheetMedia(
                profile: profile,
                media: media[index],
                active: index == _page,
                pool: widget.pool,
                onPrevious: () => _go(index - 1),
                onNext: () => _go(index + 1),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: padding.top + 150,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: size.height * 0.59,
            left: 5,
            right: 5,
            bottom: -2,
            child: _GlassPanel(
              profile: profile,
              currentPhoto: _page,
              onSelectPhoto: _go,
              bottomPadding: 150 + buttonsBottom,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  SwipeMetrics.screenPadding, padding.top, SwipeMetrics.screenPadding, 0),
              child: Column(
                children: [
                  _Header(profile: profile, onClose: () => Navigator.of(context).pop()),
                  const SizedBox(height: 20),
                  if (media.length > 1) _Segments(count: media.length, current: _page),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: buttonsBottom,
            child: _FloatingActions(
              onPass: () => Navigator.of(context).pop(ProfileSheetResult.pass),
              onLike: () => Navigator.of(context).pop(ProfileSheetResult.like),
              onSuperLike: () => Navigator.of(context).pop(ProfileSheetResult.superLike),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.profile, required this.onClose});

  final SwipeProfile profile;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Flexible(
            child: Text(
              profile.headline,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: exo(25, FontWeight.w600, letterSpacing: 0.3),
            ),
          ),
          if (profile.badge != null) ...[
            const SizedBox(width: 8),
            ProfileBadgeIcon(badge: profile.badge!, size: 20),
          ],
          if (profile.isOnline) ...[
            const SizedBox(width: 9),
            Semantics(
              label: 'En ligne',
              child: ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Palette.online),
                  child: SizedBox(width: 8, height: 8),
                ),
              ),
            ),
          ],
          const Spacer(),
          Pressable(
            onPressed: onClose,
            semanticLabel: 'Fermer la fiche',
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x8C3A3A3C)),
              child: const ExcludeSemantics(
                child: Icon(Icons.arrow_downward_rounded, color: Colors.white, size: 19),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Segments extends StatelessWidget {
  const _Segments({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Photo ${current + 1} sur $count',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 2,
                decoration: BoxDecoration(
                  color: i == current ? Colors.white : const Color(0x66FFFFFF),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Panneau de verre : la photo se devine derrière, floutée, et le bas s'assombrit sous les boutons.
class _GlassPanel extends StatelessWidget {
  const _GlassPanel({
    required this.profile,
    required this.currentPhoto,
    required this.onSelectPhoto,
    required this.bottomPadding,
  });

  final SwipeProfile profile;
  final int currentPhoto;
  final ValueChanged<int> onSelectPhoto;
  final double bottomPadding;

  static const double _side = 20;

  Widget _pad(Widget child) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: _side), child: child);

  @override
  Widget build(BuildContext context) {
    final presence = presenceLabel(profile);

    final blocks = <Widget>[
      if (profile.filiereName != null)
        _pad(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Filière', style: exo(17, FontWeight.w400, color: Colors.white.withAlpha(0xB3))),
            const SizedBox(height: 6),
            Text(profile.filiereName!, style: exo(25, FontWeight.w600)),
          ],
        )),
      _pad(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('L’essentiel', style: exo(20, FontWeight.w700)),
          const SizedBox(height: 16),
          if (profile.age != null) _InfoRow(icon: Icons.cake_rounded, text: '${profile.age} ans'),
          if (presence != null) _InfoRow(icon: Icons.schedule_rounded, text: presence),
          if (profile.verified) const _InfoRow(icon: Icons.verified_rounded, text: 'Profil vérifié'),
        ],
      )),
      if (profile.media.length > 1)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _pad(Text('Photos', style: exo(20, FontWeight.w700))),
            const SizedBox(height: 14),
            _PhotoStrip(profile: profile, current: currentPhoto, onSelect: onSelectPhoto),
          ],
        ),
      if (profile.bio.isNotEmpty)
        _pad(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('À propos', style: exo(20, FontWeight.w700)),
            const SizedBox(height: 12),
            Text(
              profile.bio,
              style: exo(16, FontWeight.w400, color: Colors.white.withAlpha(0xDD), height: 1.5),
            ),
          ],
        )),
      if (profile.interests.isNotEmpty)
        _pad(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Centres d’intérêt', style: exo(20, FontWeight.w700)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final i in profile.interests) _Pill(text: i.label)],
            ),
          ],
        )),
    ];

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x80484848), Color(0xF00E0E0E)],
            ),
            border: Border.fromBorderSide(BorderSide(color: Color(0x38FFFFFF))),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(0, 24, 0, bottomPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < blocks.length; i++) ...[
                      if (i > 0)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20, horizontal: _side),
                          child: Divider(height: 1, thickness: 1, color: Color(0x1FFFFFFF)),
                        ),
                      blocks[i],
                    ],
                  ],
                ),
              ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 190,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x000B0B0C), Color(0xE60B0B0C)],
                      ),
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

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x26FFFFFF)),
            child: Icon(icon, size: 17, color: Colors.white),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Text(text, style: exo(17, FontWeight.w500, color: Colors.white.withAlpha(0xF2))),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x80C8C8C8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(text, style: exo(14, FontWeight.w400, color: Colors.white.withAlpha(0xF2), height: 1.25)),
      ),
    );
  }
}

/// Bande de vignettes alignées à l'horizontale, comme sur la capture de référence : des carrés
/// arrondis de 88 pt, 10 pt d'écart, la dernière coupée par le bord pour montrer qu'on peut faire
/// défiler. Toucher une vignette amène la grande photo sur celle-là.
class _PhotoStrip extends StatelessWidget {
  const _PhotoStrip({required this.profile, required this.current, required this.onSelect});

  final SwipeProfile profile;
  final int current;
  final ValueChanged<int> onSelect;

  static const double _thumb = 88;

  @override
  Widget build(BuildContext context) {
    final media = profile.media;
    return SizedBox(
      height: _thumb,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: _GlassPanel._side),
        itemCount: media.length,
        separatorBuilder: (context, index) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final selected = index == current;
          return Semantics(
            button: true,
            selected: selected,
            label: 'Afficher la photo ${index + 1}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(index),
              child: ExcludeSemantics(
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? Colors.white : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: _thumb,
                      height: _thumb,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          MediaSurface(profile: profile, media: media[index], player: null),
                          if (media[index].isVideo)
                            const Center(
                              child: Icon(Icons.play_circle_fill_rounded,
                                  color: Colors.white70, size: 28),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Passer, j'aime, super like : les mêmes ronds que sous la carte, aux mêmes écarts (±20,1 % de la
/// largeur), le gros au milieu.
class _FloatingActions extends StatelessWidget {
  const _FloatingActions({required this.onPass, required this.onLike, required this.onSuperLike});

  final VoidCallback onPass;
  final VoidCallback onLike;
  final VoidCallback onSuperLike;

  @override
  Widget build(BuildContext context) {
    const big = SwipeMetrics.bigButton;
    const small = SwipeMetrics.smallButton;
    return SizedBox(
      height: big,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final centers = buttonCenters(constraints.maxWidth, five: false);
          Widget place(int slot, double size, Widget child) => Positioned(
                left: centers[slot] - size / 2,
                top: (big - size) / 2,
                child: child,
              );
          return Stack(
            clipBehavior: Clip.none,
            children: [
              place(0, small,
                  _SheetButton(label: 'Passer', asset: AppAssets.swipePassButton, size: small, onPressed: onPass)),
              place(1, big,
                  _SheetButton(label: 'J’aime', asset: AppAssets.swipeLikeButton, size: big, onPressed: onLike)),
              place(2, small,
                  _SheetButton(label: 'Super like', asset: AppAssets.swipeSuperButton, size: small, onPressed: onSuperLike)),
            ],
          );
        },
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton(
      {required this.label, required this.asset, required this.size, required this.onPressed});

  final String label;
  final String asset;
  final double size;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onPressed: () {
        HapticFeedback.lightImpact();
        onPressed();
      },
      semanticLabel: label,
      borderRadius: BorderRadius.circular(size),
      pressedScale: 0.9,
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Color(0x59000000), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Image.asset(
          asset,
          key: ValueKey<String>('sheet-action-$asset'),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          errorBuilder: (context, error, stackTrace) =>
              const DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: Palette.flame)),
        ),
      ),
    );
  }
}

/// Un média de la fiche. Une vidéo ne se prépare et ne joue que quand sa page est visible, puis rend son
/// décodeur au pool dès qu'on la quitte (sauf la vidéo de tête, que la pile de cartes garde épinglée).
///
/// Un appui sur le tiers gauche revient à la photo d'avant, sur le tiers droit passe à la suivante,
/// au milieu met la vidéo en pause.
class _SheetMedia extends StatefulWidget {
  const _SheetMedia({
    required this.profile,
    required this.media,
    required this.active,
    required this.pool,
    required this.onPrevious,
    required this.onNext,
  });

  final SwipeProfile profile;
  final SwipeMedia media;
  final bool active;
  final VideoPool pool;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  State<_SheetMedia> createState() => _SheetMediaState();
}

class _SheetMediaState extends State<_SheetMedia> {
  CardPlayer? _player;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_SheetMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  void _sync() {
    if (!widget.media.isVideo) return;
    if (widget.active) {
      _player = widget.pool.playerFor(widget.media)..activate();
    } else {
      _player?.deactivate();
      widget.pool.release(widget.media);
      _player = null;
    }
  }

  @override
  void dispose() {
    // Le pool est propriétaire du lecteur : on le met en pause, on ne le libère pas ici.
    _player?.deactivate();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final share = details.localPosition.dx / constraints.maxWidth;
          if (share < 0.33) {
            widget.onPrevious();
          } else if (share > 0.67) {
            widget.onNext();
          } else {
            player?.togglePause();
          }
        },
        child: MediaSurface(profile: widget.profile, media: widget.media, player: player),
      ),
    );
  }
}
