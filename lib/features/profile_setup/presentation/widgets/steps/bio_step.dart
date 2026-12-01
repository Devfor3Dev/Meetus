import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/widgets/app_text_field.dart';
import '../../../../../core/widgets/primary_button.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/profile_step.dart';
import '../setup_scaffold.dart';

class BioStep extends ConsumerStatefulWidget {
  const BioStep({super.key});

  @override
  ConsumerState<BioStep> createState() => _BioStepState();
}

class _BioStepState extends ConsumerState<BioStep> {
  late final TextEditingController _bio;

  @override
  void initState() {
    super.initState();
    _bio = TextEditingController(text: ref.read(profileSetupControllerProvider).draft.bio);
    // Recopie le texte dans le brouillon à chaque frappe. Ce listener est ajouté avant
    // celui du bouton : quand le bouton se redessine, le brouillon est déjà à jour.
    _bio.addListener(_sync);
  }

  void _sync() => ref.read(profileSetupControllerProvider.notifier).setBio(_bio.text);

  @override
  void dispose() {
    _bio.removeListener(_sync);
    _bio.dispose();
    super.dispose();
  }

  String? _validate(String value) {
    final length = value.trim().length;
    if (length < kBioMinLength) return 'Écris au moins $kBioMinLength caractères.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = ref.read(profileSetupControllerProvider.notifier);

    return SetupScaffold(
      step: ProfileStep.bio,
      title: 'Parle un peu\nde toi.',
      subtitle: 'Quelques lignes sont suffisantes. C’est la première chose qu’on lira.',
      onBack: controller.back,
      footer: ListenableBuilder(
        listenable: _bio,
        builder: (context, _) => PrimaryButton(
          label: 'Continuer',
          onPressed: controller.canContinue(ProfileStep.bio) ? controller.next : null,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            controller: _bio,
            label: 'Ta bio',
            hintText: 'Ce que tu aimes, ce qui te fait rire, ce que tu cherches.bref!!!',
            autofocus: true,
            minLines: 5,
            maxLines: 8,
            maxLength: kBioMaxLength,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            textCapitalization: TextCapitalization.sentences,
            validator: _validate,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: ListenableBuilder(
              listenable: _bio,
              builder: (context, _) =>
                  Text('${_bio.text.length} / $kBioMaxLength', style: theme.textTheme.labelMedium),
            ),
          ),
        ],
      ),
    );
  }
}
