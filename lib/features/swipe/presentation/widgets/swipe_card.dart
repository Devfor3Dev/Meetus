import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/palette.dart';
import '../../../../core/widgets/pressable.dart';
import '../../domain/swipe_models.dart';
import 'card_player.dart';
import 'media_surface.dart';
import 'profile_badge_icon.dart';
import 'profile_headline.dart';
import 'swipe_metrics.dart';

enum CardMenuAction { report, block, filters, sound }

/// La carte d'un profil, calquée sur la maquette de gauche.
///
/// De haut en bas : le menu (rond de 40 pt, trois points), les segments de progression (2 pt), puis,
/// tout en bas, le prénom et l'âge (Exo 2, 40 pt), le point vert, trois pastilles, la bio sur trois
/// lignes et la flèche qui ouvre la fiche. Les boutons ronds ne sont pas dedans : ils restent
/// fixes pendant que la carte s'incline.
///
/// Un appui sur le média met la vidéo en pause ou la relance. Le son se coupe depuis le menu.
class SwipeCard extends StatelessWidget {
  const SwipeCard({
    super.key,
    required this.item,
    required this.player,
    required this.onOpenProfile,
    required this.onMenu,
  });

  final FeedItem item;
  final CardPlayer? player;
  final VoidCallback onOpenProfile;
  final ValueChanged<CardMenuAction> onMenu;

  SwipeProfile get profile => item.profile;

  @override
  Widget build(BuildContext context) {
    final player = this.player;
    final safeTop = MediaQuery.paddingOf(context).top;

    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: player?.togglePause,
          child: MediaSurface(profile: profile, media: profile.lead, player: player),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: safeTop + 150,
          child: const IgnorePointer(child: _Scrim(top: true)),
        ),
        const Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 380,
          child: IgnorePointer(child: _Scrim(top: false)),
        ),
        if (player != null) _PauseIndicator(player: player),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                SwipeMetrics.screenPadding, safeTop + 2, SwipeMetrics.screenPadding, 0),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: _MenuButton(onSelected: onMenu, player: player),
                ),
                const SizedBox(height: 22),
                _Segments(count: profile.media.length, player: player),
                if (item.superLikedYou) ...[
                  const SizedBox(height: 12),
                  const Align(alignment: Alignment.centerLeft, child: _SuperLikedChip()),
                ],
              ],
            ),
          ),
        ),
        Positioned(
          left: SwipeMetrics.screenPadding,
          right: SwipeMetrics.screenPadding,
          bottom: SwipeMetrics.infoBottom,
          child: _Info(profile: profile, onOpenProfile: onOpenProfile),
        ),
      ],
    );
  }
}

/// Segments du haut : un par média, le premier est celui qu'on regarde. Sur une vidéo il se remplit
/// avec la lecture.
class _Segments extends StatelessWidget {
  const _Segments({required this.count, required this.player});

  final int count;
  final CardPlayer? player;

  @override
  Widget build(BuildContext context) {
    final total = count < 1 ? 1 : count;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var index = 0; index < total; index++) ...[
            if (index > 0) const SizedBox(width: 5),
            Expanded(
              child: index == 0 && player != null
                  ? _VideoSegment(player: player!)
                  : _Segment(fill: index == 0 ? 1 : 0),
            ),
          ],
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.fill});

  final double fill;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(1),
      child: SizedBox(
        height: 2,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0x66FFFFFF)),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: fill.clamp(0.0, 1.0).toDouble(),
              child: const ColoredBox(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoSegment extends StatelessWidget {
  const _VideoSegment({required this.player});

  final CardPlayer player;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final controller = player.controller;
        if (!player.ready || controller == null) return const _Segment(fill: 0);
        return ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final total = value.duration.inMilliseconds;
            final progress =
                total <= 0 ? 0.0 : (value.position.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
            return _Segment(fill: progress);
          },
        );
      },
    );
  }
}

class _Scrim extends StatelessWidget {
  const _Scrim({required this.top});

  final bool top;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: top ? Alignment.topCenter : Alignment.bottomCenter,
          end: top ? Alignment.bottomCenter : Alignment.topCenter,
          colors: top
              ? const [Color(0x99000000), Color(0x00000000)]
              : const [Color(0xB8000000), Color(0x80000000), Color(0x00000000)],
          stops: top ? null : const [0, 0.5, 1],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.profile, required this.onOpenProfile});

  final SwipeProfile profile;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    // Trois pastilles, comme sur la maquette : la filière d'abord, puis les centres d'intérêt.
    final chips = <String>[
      if (profile.filiereName != null) profile.filiereName!,
      ...profile.interests.map((i) => i.label),
    ].take(3).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                profile.headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: exo(40, FontWeight.w400, height: 1.1, letterSpacing: 1.4),
              ),
            ),
            if (profile.badge != null) ...[
              const SizedBox(width: 8),
              ProfileBadgeIcon(badge: profile.badge!, size: 22),
            ],
            if (profile.isOnline) ...[
              const SizedBox(width: 11),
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
              onPressed: onOpenProfile,
              semanticLabel: 'Voir le profil complet de ${profile.firstName}',
              borderRadius: BorderRadius.circular(24),
              child: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xA62A2A2C)),
                child: const ExcludeSemantics(
                  child: Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 19),
                ),
              ),
            ),
          ],
        ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final label in chips) _Chip(text: label)],
          ),
        ],
        if (profile.bio.isNotEmpty) ...[
          const SizedBox(height: 17),
          Text(
            profile.bio,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: exo(15, FontWeight.w300, color: Colors.white.withAlpha(0xBF), height: 1.47),
          ),
        ],
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x80C8C8C8),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Text(
          text,
          style: exo(13, FontWeight.w400, color: Colors.white.withAlpha(0xF2), height: 1.25),
        ),
      ),
    );
  }
}

class _SuperLikedChip extends StatelessWidget {
  const _SuperLikedChip();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Cette personne t’a envoyé un super like',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(color: Palette.superLike, borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star_rounded, size: 15, color: Colors.white),
                const SizedBox(width: 4),
                Text('T’a envoyé un super like', style: exo(12.5, FontWeight.w500)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PauseIndicator extends StatelessWidget {
  const _PauseIndicator({required this.player});

  final CardPlayer player;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: ListenableBuilder(
          listenable: player,
          builder: (context, _) => AnimatedOpacity(
            opacity: player.userPaused ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            child: Center(
              child: ExcludeSemantics(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black45),
                  child: const Icon(Icons.play_arrow_rounded, size: 48, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rond de 40 pt avec trois points à la verticale. Le son vidéo se coupe depuis ce menu : la
/// maquette n'a pas de bouton de son sur la carte.
class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.onSelected, required this.player});

  final ValueChanged<CardMenuAction> onSelected;
  final CardPlayer? player;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: DecoratedBox(
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x8C3A3A3C)),
        child: PopupMenuButton<CardMenuAction>(
          tooltip: 'Plus d’options',
          padding: EdgeInsets.zero,
          iconSize: 20,
          color: const Color(0xFF1C1C1E),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
          onSelected: onSelected,
          itemBuilder: (context) {
            final style = exo(15, FontWeight.w500);
            final player = this.player;
            return [
              PopupMenuItem(
                  value: CardMenuAction.filters, child: Text('Filtres', style: style)),
              if (player != null)
                PopupMenuItem(
                  value: CardMenuAction.sound,
                  child: Text(player.muted ? 'Activer le son' : 'Couper le son', style: style),
                ),
              PopupMenuItem(
                  value: CardMenuAction.report, child: Text('Signaler', style: style)),
              PopupMenuItem(value: CardMenuAction.block, child: Text('Bloquer', style: style)),
            ];
          },
        ),
      ),
    );
  }
}
