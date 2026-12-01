import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/constants/app_assets.dart';
import '../../../../../core/di/injection.dart';
import '../../../../../core/storage/auth_session_store.dart';
import '../../../../../core/theme/loveline_colors.dart';
import '../../../../../core/widgets/confetti_burst.dart';
import '../../../../../core/widgets/lottie_asset.dart';
import '../../../../../core/widgets/primary_button.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/verification_document.dart';

/// Dernier écran : la bienvenue, avec le lottie `welcome` (ou un cœur et des confettis
/// tant qu'il n'est pas là), puis l'accès à l'application.
class WelcomeStep extends ConsumerWidget {
  const WelcomeStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.extension<LovelineColors>()!;
    final state = ref.watch(profileSetupControllerProvider);
    final controller = ref.read(profileSetupControllerProvider.notifier);
    final name = (getIt<AuthSessionStore>().currentUser.value?.firstName ?? '').trim();
    final deferred = state.draft.verificationDeferred;

    return Stack(
      fit: StackFit.expand,
      children: [
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Column(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      LottieAsset(
                        name: AppAssets.lottieWelcome,
                        height: 240,
                        repeat: false,
                        fallback: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: colors.cta,
                            boxShadow: [
                              BoxShadow(
                                color: theme.colorScheme.primary.withAlpha(0x80),
                                blurRadius: 48,
                              ),
                            ],
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(34),
                            child: Icon(Icons.favorite, color: Colors.white, size: 56),
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                      Semantics(
                        header: true,
                        child: Text(
                          name.isEmpty ? 'Bienvenue.' : 'Bienvenue,\n$name.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.displayLarge,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        deferred
                            ? 'Ton profil est prêt. Envoie ton document depuis la section Profil '
                                'dans les $kVerificationDeadlineDays jours, sinon ton compte sera supprimé.'
                            : 'Ton profil est prêt. On vérifie ton document de notre côté.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
                PrimaryButton(label: 'C’est parti', onPressed: controller.enterApp),
              ],
            ),
          ),
        ),
        const ConfettiBurst(),
      ],
    );
  }
}
