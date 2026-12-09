import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/constants/app_assets.dart';
import '../../../../../core/theme/loveline_colors.dart';
import '../../../../../core/widgets/dotlottie_asset.dart';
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
        onPressed:
            controller.canContinue(ProfileStep.gender) ? controller.next : null,
      ),
      child: Column(
        children: [
          const Center(
            child: DotLottieAsset(
              name: AppAssets.lottieGender,
              fallback: Icon(Icons.people_outline, size: 80),
              width: 210,
              height: 210,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _GenderCard(
                  label: 'Une fille',
                  imageAsset: AppAssets.girlAvatar,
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
                  imageAsset: AppAssets.boyAvatar,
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
    required this.imageAsset,
    required this.fallbackIcon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final String imageAsset;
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
          height: 140,
          decoration: BoxDecoration(
            color: selected ? const Color(0x22FFFFFF) : colors.glass,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? Colors.white : colors.glassBorder,
              width: selected ? 2 : 1,
            ),
          ),
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  imageAsset,
                  height: 64,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    fallbackIcon,
                    size: 48,
                    color: selected ? Colors.white : scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  label,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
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
