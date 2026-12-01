import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/theme/loveline_colors.dart';
import '../../../../../core/widgets/pressable.dart';
import '../../../../../core/widgets/primary_button.dart';
import '../../../../../core/widgets/text_link_button.dart';
import '../../../application/media_upload_controller.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/media_rules.dart';
import '../../../domain/profile_step.dart';
import '../../../domain/verification_document.dart';
import '../media_slot.dart';
import '../notice_banner.dart';
import '../setup_scaffold.dart';

/// Envoi d'un document qui prouve que la personne est étudiante. Elle peut le reporter,
/// mais on lui dit clairement ce que cette personne risque : le compte est supprimé au bout de sept
/// jours. Le délai est appliqué par le serveur.
class VerificationStep extends ConsumerWidget {
  const VerificationStep({super.key});

  Future<void> _chooseSource(BuildContext context, WidgetRef ref) async {
    final fromCamera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Photographier le document'),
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
    await ref.read(mediaUploadControllerProvider.notifier).addDocument(fromCamera: fromCamera);
  }

  Future<void> _confirmSkip(BuildContext context, WidgetRef ref) async {
    final skip = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tu veux vraiment passer ?'),
        content: const Text(
          'Sans vérification, ton compte sera banni puis supprimé dans '
          '$kVerificationDeadlineDays jours. Tu pourras envoyer ton document à tout '
          'moment depuis la section Profil.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Envoyer mon document'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Passer quand même'),
          ),
        ],
      ),
    );
    if (skip == true) {
      await ref.read(profileSetupControllerProvider.notifier).submit(deferVerification: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(profileSetupControllerProvider);
    final setup = ref.read(profileSetupControllerProvider.notifier);
    final media = ref.watch(mediaUploadControllerProvider);
    final mediaController = ref.read(mediaUploadControllerProvider.notifier);
    final docType = state.draft.docType;
    final items = media.of(MediaKind.document);
    final canSend = docType != null &&
        media.isSatisfied(MediaKind.document) &&
        !state.isLoading;

    return SetupScaffold(
      step: ProfileStep.verification,
      title: 'Prouve que\nc’est bien toi.',
      onBack: state.isLoading ? null : setup.back,
      errorMessage: state.errorMessage ?? media.notice,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PrimaryButton(
            label: state.isLoading ? 'Envoi du profil…' : 'Envoyer et terminer',
            onPressed: canSend ? () => setup.submit(deferVerification: false) : null,
          ),
          const SizedBox(height: 4),
          TextLinkButton(
            label: 'Je le ferai plus tard',
            color: theme.colorScheme.primary,
            onPressed: state.isLoading ? null : () => _confirmSkip(context, ref),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NoticeBanner(
            title: 'Ton profil doit être vérifié.',
            lines: [
              'Envoie un document au nom de la personne que tu dis être : carte '
                  'd’étudiant, fiche d’inscription, fiche d’UE ou tout autre document valable.',
              'Sans vérification dans les $kVerificationDeadlineDays jours, ton compte est '
                  'supprimé.',
            ],
          ),
          const SizedBox(height: 24),
          Text('Quel document ?', style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          for (final type in VerificationDocType.values)
            _DocTypeRow(
              type: type,
              selected: type == docType,
              onPressed: () => setup.selectDocType(type),
            ),
          const SizedBox(height: 24),
          Text('Une photo bien lisible', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Jusqu’à ${MediaRules.maxDocuments} photos (recto et verso), '
            '${MediaRules.maxDocumentBytes ~/ (1024 * 1024)} Mo chacune. JPG ou PNG.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 4 / 3,
            children: [
              for (var i = 0; i < MediaRules.maxDocuments; i++)
                MediaSlot(
                  kind: MediaKind.document,
                  index: i,
                  item: i < items.length ? items[i] : null,
                  enabled: docType != null,
                  onAdd: () => _chooseSource(context, ref),
                  onRemove: () => mediaController.remove(items[i].localId),
                  onRetry: () => mediaController.retry(items[i].localId),
                ),
            ],
          ),
          if (docType == null) ...[
            const SizedBox(height: 10),
            Text('Choisis d’abord le type de document.', style: theme.textTheme.labelMedium),
          ],
        ],
      ),
    );
  }
}

class _DocTypeRow extends StatelessWidget {
  const _DocTypeRow({required this.type, required this.selected, required this.onPressed});

  final VerificationDocType type;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = theme.extension<LovelineColors>()!;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: Pressable(
          onPressed: onPressed,
          semanticLabel: type.label,
          borderRadius: BorderRadius.circular(16),
          child: ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: selected ? scheme.primary.withAlpha(0x26) : colors.glass,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? scheme.primary : colors.glassBorder,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      type.label,
                      style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurface),
                    ),
                  ),
                  Icon(
                    selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: selected ? scheme.primary : scheme.outline,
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
