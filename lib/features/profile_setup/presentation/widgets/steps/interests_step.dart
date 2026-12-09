import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/constants/app_assets.dart';
import '../../../../../core/widgets/dotlottie_asset.dart';
import '../../../../../core/widgets/primary_button.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/interest_catalog.dart';
import '../../../domain/profile_step.dart';
import '../interest_widgets.dart';
import '../setup_scaffold.dart';

class InterestsStep extends ConsumerWidget {
  const InterestsStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profileSetupControllerProvider);
    final controller = ref.read(profileSetupControllerProvider.notifier);
    final theme = Theme.of(context);
    final selected = state.draft.interests;
    final canAdd = selected.length < InterestCatalog.maxSelected;

    final note = selected.length < InterestCatalog.minSelected
        ? '${selected.length} choisi${selected.length > 1 ? 's' : ''}, '
            '${InterestCatalog.minSelected} au minimum'
        : canAdd
            ? '${selected.length} choisis sur ${InterestCatalog.maxSelected}'
            : '${InterestCatalog.maxSelected} sur ${InterestCatalog.maxSelected}, c’est le maximum';

    return SetupScaffold(
      step: ProfileStep.interests,
      title: 'Qu’est-ce qui\nte ressemble ?',
      subtitle:
          'Entre ${InterestCatalog.minSelected} et ${InterestCatalog.maxSelected}. '
          'Pas de bonne réponse, juste les tiennes.',
      onBack: controller.back,
      errorMessage: state.errorMessage,
      footerNote: note,
      footer: PrimaryButton(
        label: 'Continuer',
        onPressed: controller.canContinue(ProfileStep.interests)
            ? controller.next
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(
            child: DotLottieAsset(
              name: AppAssets.lottieInterests,
              fallback: Icon(Icons.interests_outlined, size: 56),
              height: 140,
            ),
          ),
          const SizedBox(height: 20),
          Text('Choisis ton camp', style: theme.textTheme.titleLarge),
          const SizedBox(height: 14),
          for (final duel in InterestCatalog.duels) ...[
            DuelRow(
              duel: duel,
              selected: selected,
              canAdd: canAdd,
              onToggle: controller.toggleInterest,
            ),
            const SizedBox(height: 10),
          ],
          for (final group in InterestCatalog.groups) ...[
            const SizedBox(height: 22),
            Text(group.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final interest in group.interests)
                  InterestChip(
                    interest: interest,
                    selected: selected.contains(interest.id),
                    enabled: canAdd,
                    onPressed: () => controller.toggleInterest(interest.id),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
