import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/palette.dart';
import '../../../../core/widgets/pressable.dart';
import '../../domain/swipe_models.dart';
import 'card_player.dart';
import 'media_surface.dart';
import 'profile_badge_icon.dart';

enum CardMenuAction { report, block, filters }

/// La carte d'un profil : le média plein cadre, avec par-dessus le nom, la filière, quelques intérêts et la bio.
///
/// La carte reste fixe : elle ne suit pas le doigt. Un appui sur le média met la vidéo en pause ou la relance. Les
/// informations sont posées sur un dégradé sombre qui garantit leur lisibilité quelle que soit l'image.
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
    final theme = Theme.of(context);
    final player = this.player;

    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: player?.togglePause,
          child: MediaSurface(
              profile: profile, media: profile.lead, player: player),
        ),
        const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 150,
            child: IgnorePointer(child: _Scrim(top: true))),
        const Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 320,
            child: IgnorePointer(child: _Scrim(top: false))),
        if (player != null) _PauseIndicator(player: player),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Column(
                children: [
                  if (player != null)
                    _VideoProgress(player: player)
                  else
                    _MediaProgress(count: profile.media.length),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (player != null) _MuteButton(player: player),
                      const Spacer(),
                      _MenuButton(onSelected: onMenu),
                    ],
                  ),
                  if (item.superLikedYou) ...[
                    const SizedBox(height: 8),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: _SuperLikedChip(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 96,
          child: _Info(
              profile: profile, theme: theme, onOpenProfile: onOpenProfile),
        ),
      ],
    );
  }
}

class _MediaProgress extends StatelessWidget {
  const _MediaProgress({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var index = 0; index < count; index++) ...[
          if (index > 0) const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 3,
              decoration: BoxDecoration(
                color: index == 0 ? Colors.white : Colors.white.withAlpha(0x66),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ],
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
          colors: [
            top ? Palette.scrimTop : Palette.scrimBottom,
            Palette.scrimClear
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(
      {required this.profile,
      required this.theme,
      required this.onOpenProfile});

  final SwipeProfile profile;
  final ThemeData theme;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    final interests = profile.interests;
    final shown = interests.take(3).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                profile.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium
                    ?.copyWith(color: white, fontWeight: FontWeight.w700),
              ),
            ),
            if (profile.badge != null) ...[
              const SizedBox(width: 8),
              ProfileBadgeIcon(badge: profile.badge!, size: 24),
            ],
            const Spacer(),
            Pressable(
              onPressed: onOpenProfile,
              semanticLabel: 'Voir le profil complet de ${profile.firstName}',
              borderRadius: BorderRadius.circular(24),
              child: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                    shape: BoxShape.circle, color: Colors.black38),
                child: const ExcludeSemantics(
                    child: Icon(Icons.keyboard_arrow_up_rounded,
                        color: white, size: 28)),
              ),
            ),
          ],
        ),
        if (profile.filiereName != null) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.school_outlined,
                  size: 16, color: Colors.white70),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  profile.filiereName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: Colors.white70),
                ),
              ),
            ],
          ),
        ],
        if (shown.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final interest in shown) _Chip(text: interest.label),
              if (interests.length > shown.length)
                _Chip(text: '+${interests.length - shown.length}'),
            ],
          ),
        ],
        if (profile.bio.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            profile.bio,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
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
        color: Colors.white.withAlpha(0x2E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withAlpha(0x40)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: Colors.white)),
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
          decoration: BoxDecoration(
              color: Palette.superLike,
              borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star_rounded, size: 16, color: Colors.white),
                const SizedBox(width: 4),
                Text('T’a envoyé un super like',
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: Colors.white)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VideoProgress extends StatelessWidget {
  const _VideoProgress({required this.player});

  final CardPlayer player;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final controller = player.controller;
        if (!player.ready || controller == null)
          return const SizedBox(height: 3);
        return ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final total = value.duration.inMilliseconds;
            final progress = total <= 0
                ? 0.0
                : (value.position.inMilliseconds / total)
                    .clamp(0.0, 1.0)
                    .toDouble();
            return ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 3,
                backgroundColor: Colors.white24,
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            );
          },
        );
      },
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
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle, color: Colors.black45),
                  child: const Icon(Icons.play_arrow_rounded,
                      size: 48, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MuteButton extends StatelessWidget {
  const _MuteButton({required this.player});

  final CardPlayer player;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => DecoratedBox(
        decoration:
            const BoxDecoration(shape: BoxShape.circle, color: Colors.black38),
        child: IconButton(
          tooltip: player.muted ? 'Activer le son' : 'Couper le son',
          onPressed: player.toggleMute,
          icon: Icon(
              player.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              color: Colors.white),
        ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.onSelected});

  final ValueChanged<CardMenuAction> onSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration:
          const BoxDecoration(shape: BoxShape.circle, color: Colors.black38),
      child: PopupMenuButton<CardMenuAction>(
        tooltip: 'Plus d’options',
        icon: const Icon(Icons.more_horiz_rounded, color: Colors.white),
        onSelected: onSelected,
        itemBuilder: (context) => const [
          PopupMenuItem(value: CardMenuAction.filters, child: Text('Filtres')),
          PopupMenuItem(value: CardMenuAction.report, child: Text('Signaler')),
          PopupMenuItem(value: CardMenuAction.block, child: Text('Bloquer')),
        ],
      ),
    );
  }
}
