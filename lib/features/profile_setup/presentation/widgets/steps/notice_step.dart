import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/widgets/primary_button.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/profile_step.dart';
import '../notice_banner.dart';
import '../setup_scaffold.dart';

/// Premier écran : on prévient que tout sera vérifié avant que la personne ne saisisse
/// quoi que ce soit.
class NoticeStep extends ConsumerWidget {
  const NoticeStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(profileSetupControllerProvider.notifier);

    return SetupScaffold(
      step: ProfileStep.notice,
      title: 'Avant de commencer,\nune règle.',
      subtitle: 'Loveline est réservé aux étudiants de l’université. Donc on se reserve le droit de tout vérifier',
      footer: PrimaryButton(label: 'J’ai compris', onPressed: controller.acknowledgeNotice),
      child: const NoticeBanner(
        title: 'Tout ce que tu renseignes sera vérifié.',
        lines: [
          'On te demandera un document : carte d’étudiant, fiche d’inscription, '
              'fiche d’UE ou tout autre document valable.',
          'Entre uniquement des informations vraies. Un profil qui ne correspond pas '
              'à ton document sera refusé.',
        ],
      ),
    );
  }
}
