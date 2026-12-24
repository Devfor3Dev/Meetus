import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/theme/loveline_colors.dart';
import '../../../../core/widgets/confetti_burst.dart';
import '../../../../core/widgets/lottie_asset.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../application/swipe_controller.dart';
import 'media_surface.dart';
import 'profile_placeholder.dart';

/// « C'est un match ! » : par-dessus le fil, avec des confettis et le lottie `match` s'il existe.
class MatchOverlay extends StatelessWidget {
  const MatchOverlay({super.key, required this.info, required this.onContinue});

  final MatchInfo info;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<LovelineColors>()!;
    final profile = info.profile;

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'C’est un match avec ${profile.firstName}',
      child: Material(
        color: Colors.black.withAlpha(0xE0),
        child: Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          LottieAsset(
                            name: AppAssets.lottieMatch,
                            height: 160,
                            repeat: false,
                            fallback: DecoratedBox(
                              decoration: BoxDecoration(shape: BoxShape.circle, gradient: colors.cta),
                              child: const Padding(padding: EdgeInsets.all(26), child: Icon(Icons.favorite, size: 48, color: Colors.white)),
                            ),
                          ),
                          const SizedBox(height: 24),
                          ClipOval(
                            child: SizedBox(
                              width: 112,
                              height: 112,
                              child: profile.lead.posterUrl == null
                                  ? ProfilePlaceholder(profileId: profile.id, initial: profile.firstName)
                                  : MediaSurface(profile: profile, media: profile.lead),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Semantics(header: true, child: Text('C’est un match !', textAlign: TextAlign.center, style: theme.textTheme.displayLarge)),
                          const SizedBox(height: 12),
                          Text(
                            'Toi et ${profile.firstName}, vous vous êtes plu.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                    PrimaryButton(label: 'Continuer', onPressed: onContinue),
                  ],
                ),
              ),
            ),
            const ConfettiBurst(),
          ],
        ),
      ),
    );
  }
}
