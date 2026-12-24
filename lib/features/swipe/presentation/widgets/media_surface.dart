import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../domain/swipe_models.dart';
import 'card_player.dart';
import 'profile_placeholder.dart';

/// Ce qu'on voit derrière les informations d'un profil : la vidéo qui joue, ou la photo, ou le fond de repli.
/// Une vignette s'affiche pendant que la vidéo se prépare, pour que la carte ne soit jamais vide.
class MediaSurface extends StatelessWidget {
  const MediaSurface({super.key, required this.profile, required this.media, this.player});

  final SwipeProfile profile;
  final SwipeMedia media;

  /// Lecteur de la vidéo, null pour une photo.
  final CardPlayer? player;

  Widget _placeholder() => ProfilePlaceholder(profileId: profile.id, initial: profile.firstName);

  Widget _image(String? url) {
    if (url == null || url.isEmpty) return _placeholder();
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (context, _) => _placeholder(),
      errorWidget: (context, _, __) => _placeholder(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = this.player;
    if (!media.isVideo || player == null) return SizedBox.expand(child: _image(media.posterUrl));

    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final controller = player.controller;
        if (player.ready && controller != null) {
          final size = controller.value.size;
          return ClipRect(
            child: SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(width: size.width, height: size.height, child: VideoPlayer(controller)),
              ),
            ),
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            _image(media.posterUrl),
            if (player.initializing)
              const Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white70))),
            if (player.failed)
              Positioned(
                bottom: 200,
                left: 0,
                right: 0,
                child: Center(
                  child: Text(
                    'Vidéo indisponible',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.white70),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
