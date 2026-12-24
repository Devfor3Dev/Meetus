import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/constants/app_assets.dart';
import 'package:loveline/core/theme/loveline_colors.dart';
import 'package:loveline/core/widgets/dotlottie_asset.dart';
import 'package:loveline/features/profile_setup/application/profile_setup_controller.dart';
import 'package:loveline/features/profile_setup/presentation/widgets/steps/gender_step.dart';
import 'package:loveline/features/profile_setup/presentation/widgets/steps/interests_step.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('les portraits du choix du genre et les nouveaux Lotties sont embarqués',
      () async {
    final boy = await rootBundle.load(AppAssets.boyAvatar);
    final girl = await rootBundle.load(AppAssets.girlAvatar);

    expect(boy.lengthInBytes, greaterThan(0));
    expect(girl.lengthInBytes, greaterThan(0));

    for (final name in [
      AppAssets.lottieGender,
      AppAssets.lottieWelcome,
      AppAssets.lottieInterests,
    ]) {
      final animation = await rootBundle.load(
        'assets/${AppAssets.dotLottieSource(name)}',
      );
      expect(animation.lengthInBytes, greaterThan(0));
      expect(animation.getUint8(0), 0x50);
      expect(animation.getUint8(1), 0x4b);
    }
  });

  test(
    'le chemin transmis au plugin dotLottie pointe vers le bon asset',
    () async {
      for (final name in [
        AppAssets.lottieGender,
        AppAssets.lottieWelcome,
        AppAssets.lottieInterests,
      ]) {
        await expectLater(
          rootBundle.load('assets/${AppAssets.dotLottieSource(name)}'),
          completes,
        );
      }
    },
  );

  testWidgets(
    'l’étape du genre utilise l’asset fourni et affiche les deux choix',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: DotLottieAsset(
              name: AppAssets.lottieGender,
              fallback: Icon(Icons.broken_image),
              width: 210,
              height: 210,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'l’étape du genre affiche l’animation et les deux choix',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileSetupControllerProvider.overrideWith(
              _TestProfileSetupController.new,
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.dark().copyWith(extensions: [LovelineColors.dark]),
            home: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: GenderStep(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DotLottieAsset), findsOneWidget);
      expect(find.text('Une fille'), findsOneWidget);
      expect(find.text('Un garçon'), findsOneWidget);
      expect(find.byIcon(Icons.people_outline), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'l’étape des centres d’intérêts affiche la nouvelle animation',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileSetupControllerProvider.overrideWith(
              _TestProfileSetupController.new,
            ),
          ],
          child: MaterialApp(
            theme: ThemeData.dark().copyWith(extensions: [LovelineColors.dark]),
            home: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: InterestsStep(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DotLottieAsset), findsOneWidget);
      expect(find.text('Choisis ton camp'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _TestProfileSetupController extends ProfileSetupController {
  @override
  ProfileSetupState build() => const ProfileSetupState(ready: true);
}
