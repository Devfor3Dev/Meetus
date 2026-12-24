import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/profile_setup/application/profile_setup_controller.dart';
import 'package:loveline/features/profile_setup/domain/gender.dart';
import 'package:loveline/features/profile_setup/domain/interest_catalog.dart';
import 'package:loveline/features/profile_setup/domain/profile_draft.dart';
import 'package:loveline/features/profile_setup/domain/profile_exception.dart';
import 'package:loveline/features/profile_setup/domain/profile_step.dart';

import '../../support/test_di.dart';

Future<(ProviderContainer, TestDependencies)> _setUp({ProfileDraft? saved}) async {
  final deps = await setUpTestDependencies(seenOnboarding: true);
  await deps.sessionStore.setSession(accessToken: 'jeton', needsIdentity: false);
  if (saved != null) await deps.drafts.save(saved);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(profileSetupControllerProvider);
  await _ready(container);
  return (container, deps);
}

Future<void> _ready(ProviderContainer container) async {
  for (var i = 0; i < 20 && !container.read(profileSetupControllerProvider).ready; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

ProfileSetupController _ctl(ProviderContainer c) => c.read(profileSetupControllerProvider.notifier);
ProfileSetupState _state(ProviderContainer c) => c.read(profileSetupControllerProvider);

/// Remplit toutes les réponses du profil.
Future<void> _fillAll(ProviderContainer container) async {
  final controller = _ctl(container)..clock = () => DateTime(2026, 11, 30);
  await controller.selectGender(Gender.female);
  await controller.setBirthDate(DateTime(2003, 4, 2));
  await controller.selectFiliere('fast-physique');
  for (final id in ['foot-barca', 'plat-pate', 'musique-togo']) {
    await controller.toggleInterest(id);
  }
  controller.setBio('Je suis en physique et je rigole fort.');
  await controller.next();
}

void main() {
  test('un nouveau parcours commence par l’avertissement', () async {
    final (container, _) = await _setUp();
    expect(_state(container).step, ProfileStep.notice);
    expect(_state(container).ready, isTrue);
  });

  test('avancer et reculer suivent l’ordre des étapes', () async {
    final (container, _) = await _setUp();
    final controller = _ctl(container);

    await controller.acknowledgeNotice();
    expect(_state(container).step, ProfileStep.gender);

    await controller.back();
    expect(_state(container).step, ProfileStep.notice);

    await controller.back();
    expect(_state(container).step, ProfileStep.notice);
  });

  test('on ne passe pas le genre sans l’avoir choisi', () async {
    final (container, _) = await _setUp();
    final controller = _ctl(container);
    await controller.acknowledgeNotice();

    await controller.next();
    expect(_state(container).step, ProfileStep.gender);

    await controller.selectGender(Gender.male);
    await controller.next();
    expect(_state(container).step, ProfileStep.birthDate);
  });

  test('une date de naissance de mineur bloque l’étape', () async {
    final (container, _) = await _setUp();
    final controller = _ctl(container)..clock = () => DateTime(2026, 11, 30);

    await controller.setBirthDate(DateTime(2012, 1, 1));
    expect(controller.canContinue(ProfileStep.birthDate), isFalse);

    await controller.setBirthDate(DateTime(2003, 1, 1));
    expect(controller.canContinue(ProfileStep.birthDate), isTrue);
  });

  test('la date de naissance est gardée dans le stockage sécurisé, pas dans les préférences', () async {
    final (container, deps) = await _setUp();

    await _ctl(container).setBirthDate(DateTime(2003, 4, 2));

    expect(await deps.drafts.loadBirthDate(), DateTime(2003, 4, 2));
    expect(deps.preferences.profileDraft, isNot(contains('2003')));
  });

  group('centres d’intérêt', () {
    test('le maximum est respecté', () async {
      final (container, _) = await _setUp();
      final controller = _ctl(container);
      final ids = InterestCatalog.allIds.take(InterestCatalog.maxSelected + 3).toList();

      for (final id in ids) {
        await controller.toggleInterest(id);
      }

      expect(_state(container).draft.interests, hasLength(InterestCatalog.maxSelected));
    });

    test('retoucher un intérêt le retire', () async {
      final (container, _) = await _setUp();
      final controller = _ctl(container);

      await controller.toggleInterest('foot-barca');
      await controller.toggleInterest('foot-barca');

      expect(_state(container).draft.interests, isEmpty);
    });

    test('il en faut au moins trois pour continuer', () async {
      final (container, _) = await _setUp();
      final controller = _ctl(container);

      await controller.toggleInterest('foot-barca');
      await controller.toggleInterest('plat-pate');
      expect(controller.canContinue(ProfileStep.interests), isFalse);

      await controller.toggleInterest('musique-togo');
      expect(controller.canContinue(ProfileStep.interests), isTrue);
    });
  });

  test('la bio demande dix caractères', () async {
    final (container, _) = await _setUp();
    final controller = _ctl(container);

    controller.setBio('court');
    expect(controller.canContinue(ProfileStep.bio), isFalse);

    controller.setBio('   assez long pour passer   ');
    expect(controller.canContinue(ProfileStep.bio), isTrue);
  });

  test('on reprend à l’étape où on s’était arrêté, réponses comprises', () async {
    final (container, _) = await _setUp(
      saved: ProfileDraft(
        step: ProfileStep.interests,
        gender: Gender.male,
        birthDate: DateTime(2002, 8, 9),
        filiereId: 'fdsp-droit-public',
      ),
    );

    expect(_state(container).step, ProfileStep.interests);
    expect(_state(container).draft.gender, Gender.male);
    expect(_state(container).draft.birthDate, DateTime(2002, 8, 9));
    expect(_state(container).draft.filiereId, 'fdsp-droit-public');
  });

  group('envoi du profil', () {
    test('envoie l’âge et l’identifiant de filière, jamais la date de naissance', () async {
      final (container, deps) = await _setUp();
      await _fillAll(container);

      await _ctl(container).submit(deferVerification: false);

      final sent = deps.profileRepository.savedProfiles.single;
      expect(sent['age'], 23);
      expect(sent['filiere'], 'fast-physique');
      expect(sent['gender'], Gender.female);
      expect(sent['interests'], containsAll(['foot-barca', 'plat-pate', 'musique-togo']));
      expect(sent.values.whereType<DateTime>(), isEmpty);
      expect(deps.profileRepository.completeCalls, 1);
      expect(deps.profileRepository.deferCalls, 0);
      expect(deps.preferences.lastSyncedAge, 23);
    });

    test('passe à la bienvenue sans encore ouvrir l’accueil', () async {
      final (container, deps) = await _setUp();
      await _fillAll(container);

      await _ctl(container).submit(deferVerification: false);

      expect(_state(container).step, ProfileStep.welcome);
      expect(deps.sessionStore.needsProfile.value, isTrue);
    });

    test('reporter la vérification prévient le serveur', () async {
      final (container, deps) = await _setUp();
      await _fillAll(container);

      await _ctl(container).submit(deferVerification: true);

      expect(deps.profileRepository.deferCalls, 1);
      expect(_state(container).draft.verificationDeferred, isTrue);
    });

    test('un échec reste sur l’étape avec un message, sans passer à la bienvenue', () async {
      final (container, deps) = await _setUp();
      await _fillAll(container);
      deps.profileRepository.failure = ProfileException.network();

      await _ctl(container).submit(deferVerification: false);

      expect(_state(container).step, isNot(ProfileStep.welcome));
      expect(_state(container).errorMessage, ProfileException.network().publicMessage);
      expect(_state(container).isLoading, isFalse);
    });

    test('refuse d’envoyer s’il manque une réponse', () async {
      final (container, deps) = await _setUp();

      await _ctl(container).submit(deferVerification: false);

      expect(deps.profileRepository.savedProfiles, isEmpty);
      expect(_state(container).errorMessage, isNotNull);
    });

    test('entrer dans l’application libère le routeur et efface le brouillon', () async {
      final (container, deps) = await _setUp();
      await _fillAll(container);
      await _ctl(container).submit(deferVerification: false);

      await _ctl(container).enterApp();

      expect(deps.sessionStore.needsProfile.value, isFalse);
      expect(deps.preferences.profileDraft, isNull);
    });
  });
}
