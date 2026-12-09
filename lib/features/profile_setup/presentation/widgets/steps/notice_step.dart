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
      subtitle: 'Loveline est strictement réservé aux étudiants. Tout profil fait l’objet de vérifications rigoureuses.',
      footer: PrimaryButton(label: 'J’ai compris et j’accepte', onPressed: controller.acknowledgeNotice),
      child: const NoticeBanner(
        title: 'CONTRÔLE ET BANNISSEMENT DÉFINITIF',
        lines: [
          'Toute tentative d’usurpation ou de fausse déclaration entraînera le BANNISSEMENT DÉFINITIF de ton compte.',
          'Un document officiel (Carte d’étudiant, Fiche d’inscription ou d’UE) sera obligatoirement exigé.',
          'Renseigne uniquement tes vraies informations. Tout profil suspect sera supprimé sans préavis.',
        ],
      ),
    );
  }
}
