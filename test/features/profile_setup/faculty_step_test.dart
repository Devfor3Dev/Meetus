import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/theme/loveline_colors.dart';
import 'package:loveline/core/widgets/pressable.dart';
import 'package:loveline/features/profile_setup/application/profile_setup_controller.dart';
import 'package:loveline/features/profile_setup/presentation/widgets/steps/faculty_step.dart';

void main() {
  testWidgets('la feuille de faculté affiche ses filières', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            SystemChannels.platform, (call) async => null);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileSetupControllerProvider
              .overrideWith(_TestProfileSetupController.new),
        ],
        child: MaterialApp(
          theme: ThemeData.dark().copyWith(extensions: [LovelineColors.dark]),
          home: const Scaffold(body: FacultyStep()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final facultyTile = find.ancestor(
      of: find.text('FLESH').first,
      matching: find.byType(Pressable),
    );
    await tester.tap(facultyTile);
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Anglais'), findsOneWidget);
  });
}

class _TestProfileSetupController extends ProfileSetupController {
  @override
  ProfileSetupState build() => const ProfileSetupState(ready: true);

  @override
  Future<void> selectFiliere(String filiereId) async {}
}
