import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/constants/app_assets.dart';
import '../../../../../core/theme/loveline_colors.dart';
import '../../../../../core/widgets/asset_icon.dart';
import '../../../../../core/widgets/lottie_asset.dart';
import '../../../../../core/widgets/pressable.dart';
import '../../../../../core/widgets/primary_button.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/gender.dart';
import '../../../domain/profile_step.dart';
import '../setup_scaffold.dart';

class GenderStep extends ConsumerWidget {
  const GenderStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profileSetupControllerProvider);
    final controller = ref.read(profileSetupControllerProvider.notifier);
    final selected = state.draft.gender;

    return SetupScaffold(
      step: ProfileStep.gender,
      title: 'Tu es…',
      subtitle: 'Ça sert à te proposer les bonnes personnes.',
      onBack: controller.back,
      errorMessage: state.errorMessage,
      footer: PrimaryButton(
        label: 'Continuer',
        onPressed: controller.canContinue(ProfileStep.gender) ? controller.next : null,
      ),
      child: Column(
        children: const [
          Center(
            child: LottieAsset(
              name: AppAssets.lottieGender,
              height: 210,
              fallback: SizedBox(height: 210),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _GenderCard(
                  label: 'Une fille',
                  iconName: AppAssets.iconGenderFemale,
                  fallbackIcon: Icons.female,
                  selected: selected == Gender.female,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    controller.selectGender(Gender.female);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _GenderCard(
                  label: 'Un garçon',
                  iconName: AppAssets.iconGenderMale,
                  fallbackIcon: Icons.male,
                  selected: selected == Gender.male,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    controller.selectGender(Gender.male);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GenderCard extends StatelessWidget {
  const _GenderCard({
    required this.label,
    required this.iconName,
    required this.fallbackIcon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final String iconName;
  final IconData fallbackIcon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = theme.extension<LovelineColors>()!;

    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: label,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          height: 132,
          decoration: BoxDecoration(
            color: selected ? scheme.primary.withAlpha(0x26) : colors.glass,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? scheme.primary : colors.glassBorder,
              width: selected ? 2 : 1,
            ),
            boxShadow: selected
                ? [BoxShadow(color: scheme.primary.withAlpha(0x59), blurRadius: 26)]
                : null,
          ),
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AssetIcon(
                  name: iconName,
                  size: 52,
                  fallback: Icon(
                    fallbackIcon,
                    size: 46,
                    color: selected ? scheme.primary : scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Text(label, style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurface)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
