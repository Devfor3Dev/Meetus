import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/widgets/primary_button.dart';
import '../../../application/media_upload_controller.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/media_rules.dart';
import '../../../domain/profile_step.dart';
import '../media_slot.dart';
import '../setup_scaffold.dart';

/// Étape des vidéos ou des photos : même mise en page, seules les limites changent.
/// Les vidéos passent en premier : de courtes vidéos laissent le temps d'admirer une
/// personne, là où des photos font vite défiler les profils.
class MediaStep extends ConsumerWidget {
  const MediaStep({super.key, required this.kind})
      : assert(kind == MediaKind.video || kind == MediaKind.photo);

  final MediaKind kind;

  bool get _isVideo => kind == MediaKind.video;

  Future<void> _chooseSource(BuildContext context, WidgetRef ref) async {
    final media = ref.read(mediaUploadControllerProvider.notifier);
    final fromCamera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(_isVideo ? Icons.videocam_outlined : Icons.photo_camera_outlined),
              title: Text(_isVideo ? 'Filmer maintenant' : 'Prendre une photo'),
              onTap: () => Navigator.of(context).pop(true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir dans la galerie'),
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
    if (fromCamera == null) return;
    if (_isVideo) {
      await media.addVideo(fromCamera: fromCamera);
    } else if (fromCamera) {
      await media.takePhoto();
    } else {
      await media.addPhotos();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setup = ref.read(profileSetupControllerProvider.notifier);
    final media = ref.watch(mediaUploadControllerProvider);
    final mediaController = ref.read(mediaUploadControllerProvider.notifier);
    final items = media.of(kind);
    final max = MediaRules.maxCount(kind);
    final uploading = media.isUploading(kind);
    final ready = media.isSatisfied(kind);

    final String hint = uploading
        ? 'Traitement en cours…'
        : media.hasFailed(kind)
            ? 'Un fichier n’est pas parti. Touche-le pour réessayer.'
            : items.length < MediaRules.minCount(kind)
                ? 'Ajoute au moins ${MediaRules.minCount(kind)} ${_isVideo ? 'vidéo' : 'photo'}.'
                : '${items.length} sur $max';

    return SetupScaffold(
      step: _isVideo ? ProfileStep.videos : ProfileStep.photos,
      title: _isVideo ? 'Montre-toi\nen vidéo.' : 'Ajoute tes\nmeilleures photos.',
      subtitle: _isVideo
          ? 'De courtes vidéos, c’est ce qui fait qu’on s’arrête sur un profil. '
              '$max au maximum, ${MediaRules.maxVideoDuration.inSeconds} secondes et '
              '${MediaRules.maxVideoBytes ~/ (1024 * 1024)} Mo chacune. MP4, MOV ou M4V.'
          : '$max au maximum, ${MediaRules.maxPhotoBytes ~/ (1024 * 1024)} Mo chacune. '
              'JPG, PNG ou GIF.',
      onBack: setup.back,
      errorMessage: media.notice,
      footerNote: hint,
      footer: PrimaryButton(
        label: uploading ? 'Envoi en cours…' : 'Continuer',
        onPressed: ready ? setup.next : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Case principale (Photo de profil / Vidéo d'accroche)
          SizedBox(
            height: _isVideo ? 210 : 190,
            width: double.infinity,
            child: MediaSlot(
              kind: kind,
              index: 0,
              item: items.isNotEmpty ? items[0] : null,
              enabled: true,
              onAdd: () => _chooseSource(context, ref),
              onRemove: () => mediaController.remove(items[0].localId),
              onRetry: () => mediaController.retry(items[0].localId),
            ),
          ),
          const SizedBox(height: 14),
          if (max > 1) ...[
            Text(
              _isVideo ? 'Vidéos complémentaires' : 'Photos complémentaires',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: _isVideo ? 16 / 10 : 4 / 3,
              children: [
                for (var i = 1; i < max; i++)
                  MediaSlot(
                    kind: kind,
                    index: i,
                    item: i < items.length ? items[i] : null,
                    enabled: true,
                    onAdd: () => _chooseSource(context, ref),
                    onRemove: () => mediaController.remove(items[i].localId),
                    onRetry: () => mediaController.retry(items[i].localId),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
