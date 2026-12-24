import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/animation/motion.dart';
import '../../../../core/widgets/glow_background.dart';
import '../../application/profile_setup_controller.dart';
import '../../domain/media_rules.dart';
import '../../domain/profile_step.dart';
import '../widgets/steps/bio_step.dart';
import '../widgets/steps/birth_date_step.dart';
import '../widgets/steps/faculty_step.dart';
import '../widgets/steps/gender_step.dart';
import '../widgets/steps/interests_step.dart';
import '../widgets/steps/media_step.dart';
import '../widgets/steps/notice_step.dart';
import '../widgets/steps/verification_step.dart';
import '../widgets/steps/welcome_step.dart';

/// Une seule route héberge toutes les étapes de création du profil, comme le flux
/// d'authentification : le bouton retour système recule d'une étape, et la lueur
/// d'arrière-plan glisse au fil de l'avancement.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  ProfileStep _previous = ProfileStep.notice;
  bool _forward = true;

  Widget _stepFor(ProfileStep step) {
    return switch (step) {
      ProfileStep.notice => const NoticeStep(),
      ProfileStep.gender => const GenderStep(),
      ProfileStep.birthDate => const BirthDateStep(),
      ProfileStep.faculty => const FacultyStep(),
      ProfileStep.interests => const InterestsStep(),
      ProfileStep.videos => const MediaStep(kind: MediaKind.video),
      ProfileStep.photos => const MediaStep(kind: MediaKind.photo),
      ProfileStep.bio => const BioStep(),
      ProfileStep.verification => const VerificationStep(),
      ProfileStep.welcome => const WelcomeStep(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(profileSetupControllerProvider.select((s) => s.ready));
    final step = ref.watch(profileSetupControllerProvider.select((s) => s.step));

    if (step != _previous) {
      _forward = step.index >= _previous.index;
      _previous = step;
    }
    final direction = _forward ? 1.0 : -1.0;

    return PopScope(
      canPop: step == ProfileStep.notice || !ready,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(profileSetupControllerProvider.notifier).back();
      },
      child: Scaffold(
        body: GlowBackground(
          progress: step.glowProgress,
          child: !ready
              ? const SizedBox.shrink()
              : AnimatedSwitcher(
                  duration:
                      Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 260),
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: [...previous, if (current != null) current],
                  ),
                  transitionBuilder: (child, animation) {
                    final incoming = child.key == ValueKey<ProfileStep>(step);
                    final eased = animation.drive(CurveTween(curve: Motion.out));
                    final slide = eased.drive(
                      Tween<Offset>(
                        begin: Offset((incoming ? direction : -direction) * 0.06, 0),
                        end: Offset.zero,
                      ),
                    );
                    return IgnorePointer(
                      ignoring: !incoming,
                      child: FadeTransition(
                        opacity: eased,
                        child: SlideTransition(position: slide, child: child),
                      ),
                    );
                  },
                  child: KeyedSubtree(key: ValueKey<ProfileStep>(step), child: _stepFor(step)),
                ),
        ),
      ),
    );
  }
}
