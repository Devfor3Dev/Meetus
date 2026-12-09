import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/theme/loveline_colors.dart';
import '../../../../core/widgets/lottie_asset.dart';
import '../../../../core/widgets/pressable.dart';
import '../../application/media_upload_controller.dart';
import '../../domain/media_rules.dart';

/// Une case de la grille de médias : vide (on touche pour ajouter), en cours d'envoi,
/// envoyée (vignette, croix pour retirer) ou en échec (on touche pour réessayer).
class MediaSlot extends StatelessWidget {
  const MediaSlot({
    super.key,
    required this.kind,
    required this.index,
    required this.item,
    required this.enabled,
    required this.onAdd,
    required this.onRemove,
    required this.onRetry,
  });

  final MediaKind kind;

  /// Position dans la grille, à partir de zéro. La première case est la principale.
  final int index;
  final MediaItem? item;

  /// False quand on ne peut pas encore ajouter (les documents attendent le choix du type).
  final bool enabled;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final VoidCallback onRetry;

  static String _noun(MediaKind kind) => switch (kind) {
        MediaKind.video => 'vidéo',
        MediaKind.photo => 'photo',
        MediaKind.document => 'document',
      };

  @override
  Widget build(BuildContext context) {
    final current = item;
    if (current == null) return _Empty(kind: kind, index: index, enabled: enabled, onAdd: onAdd);
    return _Filled(
      kind: kind,
      index: index,
      item: current,
      onRemove: onRemove,
      onRetry: onRetry,
      noun: _noun(kind),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.kind, required this.index, required this.enabled, required this.onAdd});

  final MediaKind kind;
  final int index;
  final bool enabled;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = theme.extension<LovelineColors>()!;
    final (lottie, icon) = switch (kind) {
      MediaKind.video => (AppAssets.lottieVideoIcon, Icons.videocam_outlined),
      MediaKind.photo => (AppAssets.lottiePhotoIcon, Icons.add_a_photo_outlined),
      MediaKind.document => (AppAssets.lottieDocumentIcon, Icons.description_outlined),
    };

    final label = index == 0 && kind != MediaKind.document
        ? (kind == MediaKind.photo ? 'Ajouter la photo de profil' : 'Ajouter la vidéo d’accroche')
        : 'Ajouter';

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Pressable(
        onPressed: enabled ? onAdd : null,
        semanticLabel: label,
        borderRadius: BorderRadius.circular(18),
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.glass,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: index == 0 ? Colors.white70 : scheme.outline.withAlpha(0xA0),
                width: index == 0 ? 2 : 1.5,
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LottieAsset(
                    name: lottie,
                    width: index == 0 ? 64 : 52,
                    height: index == 0 ? 64 : 52,
                    fallback: Icon(icon, size: index == 0 ? 40 : 32, color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: index == 0 ? Colors.white : scheme.onSurface,
                      fontWeight: index == 0 ? FontWeight.bold : FontWeight.normal,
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

class _Filled extends StatelessWidget {
  const _Filled({
    required this.kind,
    required this.index,
    required this.item,
    required this.onRemove,
    required this.onRetry,
    required this.noun,
  });

  final MediaKind kind;
  final int index;
  final MediaItem item;
  final VoidCallback onRemove;
  final VoidCallback onRetry;
  final String noun;

  static String _clock(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<LovelineColors>()!;
    final imagePath = item.thumbPath ?? (kind == MediaKind.video ? null : item.path);
    final label = item.status == UploadStatus.failed
        ? 'Échec de l’envoi, réessayer. $noun ${index + 1}'
        : '$noun ${index + 1}${index == 0 && kind != MediaKind.document ? ', principale' : ''}';

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: colors.glass),
          if (imagePath != null)
            Image.file(
              File(imagePath),
              fit: BoxFit.cover,
              cacheWidth: 360,
              semanticLabel: label,
              errorBuilder: (context, error, stackTrace) => Center(
                child: Icon(Icons.check_circle_outline, color: theme.colorScheme.primary, size: 32),
              ),
            )
          else
            Center(child: Icon(Icons.movie_outlined, color: theme.colorScheme.outline, size: 32)),
          if (kind == MediaKind.video && item.duration != null)
            Positioned(
              left: 8,
              bottom: 8,
              child: _Badge(text: _clock(item.duration!)),
            ),
          if (index == 0 && kind != MediaKind.document)
            Positioned(
              left: 8,
              top: 8,
              child: _Badge(text: kind == MediaKind.video ? 'Accroche' : 'Principale'),
            ),
          if (item.status == UploadStatus.uploading)
            _UploadingOverlay(progress: item.progress),
          if (item.status == UploadStatus.failed)
            Positioned.fill(
              child: Pressable(
                onPressed: onRetry,
                semanticLabel: label,
                borderRadius: BorderRadius.circular(18),
                child: ExcludeSemantics(
                  child: ColoredBox(
                    color: const Color(0xB3000000),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.refresh, color: Colors.white, size: 30),
                        const SizedBox(height: 6),
                        Text(
                          'Réessayer',
                          style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            right: 0,
            top: 0,
            child: Pressable(
              onPressed: onRemove,
              semanticLabel: 'Retirer $noun ${index + 1}',
              borderRadius: BorderRadius.circular(24),
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x99000000)),
                    child: const Icon(Icons.close, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x99000000),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }
}

class _UploadingOverlay extends StatelessWidget {
  const _UploadingOverlay({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final percent = (progress * 100).clamp(0, 100).round();
    return Semantics(
      liveRegion: true,
      label: 'Envoi en cours, $percent pour cent',
      child: ExcludeSemantics(
        child: ColoredBox(
          color: const Color(0x99000000),
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: CircularProgressIndicator(
                    value: progress <= 0 ? null : progress,
                    strokeWidth: 4,
                    color: Colors.white,
                    backgroundColor: Colors.white24,
                  ),
                ),
                Text(
                  '$percent %',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                        fontSize: 11,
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
