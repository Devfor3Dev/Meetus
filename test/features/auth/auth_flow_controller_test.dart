import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/auth/application/auth_flow_controller.dart';
import 'package:loveline/features/auth/data/auth_repository.dart';
import 'package:loveline/features/auth/domain/auth_exception.dart';
import 'package:loveline/features/auth/domain/auth_user.dart';

import '../../support/test_di.dart';

Future<(ProviderContainer, TestDependencies)> _setUp() async {
  final deps = await setUpTestDependencies(seenOnboarding: true);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return (container, deps);
}

AuthFlowController _controller(ProviderContainer c) =>
    c.read(authFlowControllerProvider.notifier);

AuthFlowState _state(ProviderContainer c) => c.read(authFlowControllerProvider);

/// Mène un nouveau compte jusqu'à l'écran du code.
Future<void> _signupToOtp(ProviderContainer container) async {
  final controller = _controller(container);
  await controller.submitEmail('awa@exemple.tg');
  await controller.confirmEmailAndProceed();
  await controller.submitIdentity(firstName: 'Awa', lastName: 'Koffi');
  await controller.submitSignupPassword('un-bon-mot-de-passe');
}

void main() {
  group('saisie de l’e-mail', () {
    test('une adresse invalide reste sur l’étape avec un message', () async {
      final (container, deps) = await _setUp();

      await _controller(container).submitEmail('pas-un-mail');

      expect(_state(container).step, AuthStep.emailEntry);
      expect(_state(container).errorMessage, isNotNull);
      expect(deps.repository.loginPasswords, isEmpty);
    });

    test('l’adresse est normalisée puis confirmée', () async {
      final (container, _) = await _setUp();

      await _controller(container).submitEmail('  Awa@Exemple.TG ');

      expect(_state(container).email, 'awa@exemple.tg');
      expect(_state(container).step, AuthStep.confirmEmail);
    });

    test('une erreur réseau s’affiche sans changer d’étape', () async {
      final (container, deps) = await _setUp();
      deps.repository.checkError = AuthException.network();

      await _controller(container).submitEmail('awa@exemple.tg');

      expect(_state(container).step, AuthStep.emailEntry);
      expect(_state(container).errorMessage, AuthException.network().publicMessage);
      expect(_state(container).isLoading, isFalse);
    });
  });

  group('nouveau compte', () {
    test('e-mail, identité, mot de passe, puis écran du code', () async {
      final (container, deps) = await _setUp();

      await _signupToOtp(container);

      expect(_state(container).step, AuthStep.otp);
      expect(_state(container).firstName, 'Awa');
      expect(deps.repository.registerCalls, 1);
      expect(deps.deepLinks.isListening, isTrue);
      expect(_state(container).resendSeconds, greaterThan(0));
    });

    test('un bon code ouvre la session, le routeur s’occupe du reste', () async {
      final (container, deps) = await _setUp();
      await _signupToOtp(container);

      await _controller(container).submitOtp(FakeAuthRepository.validCode);

      expect(deps.repository.otpCodes, [FakeAuthRepository.validCode]);
      expect(deps.sessionStore.isAuthenticated.value, isTrue);
      expect(deps.sessionStore.needsProfile.value, isTrue);
      expect(deps.deepLinks.isListening, isFalse);
      expect(_state(container).errorMessage, isNull);
    });

    test('un mauvais code affiche une erreur et reste sur l’écran du code', () async {
      final (container, deps) = await _setUp();
      await _signupToOtp(container);

      await _controller(container).submitOtp('000000');

      expect(_state(container).step, AuthStep.otp);
      expect(_state(container).errorMessage, isNotNull);
      expect(deps.sessionStore.isAuthenticated.value, isFalse);
    });

    test('un code de moins de six chiffres n’appelle pas le serveur', () async {
      final (container, deps) = await _setUp();
      await _signupToOtp(container);

      await _controller(container).submitOtp('123');

      expect(deps.repository.otpCodes, isEmpty);
      expect(_state(container).errorMessage, contains('6 chiffres'));
    });

    test('un code collé avec des espaces est accepté', () async {
      final (container, deps) = await _setUp();
      await _signupToOtp(container);

      await _controller(container).submitOtp('123 456');

      expect(deps.repository.otpCodes, ['123456']);
    });

    test('le lien de l’e-mail avec un code le propose au champ', () async {
      final (container, deps) = await _setUp();
      await _signupToOtp(container);

      deps.deepLinks.simulateLink(code: '654321');
      expect(_state(container).suggestedCode, '654321');

      _controller(container).consumeSuggestedCode();
      expect(_state(container).suggestedCode, isNull);
    });

    test('le lien de l’e-mail sans code ne change rien', () async {
      final (container, deps) = await _setUp();
      await _signupToOtp(container);

      deps.deepLinks.simulateLink();

      expect(_state(container).step, AuthStep.otp);
      expect(_state(container).suggestedCode, isNull);
    });

    test('renvoyer le code est refusé pendant le compte à rebours', () async {
      final (container, deps) = await _setUp();
      await _signupToOtp(container);

      await _controller(container).resendOtp();

      expect(deps.repository.resendCalls, 0);
    });

    test('un prénom invalide n’avance pas', () async {
      final (container, _) = await _setUp();
      final controller = _controller(container);
      await controller.submitEmail('awa@exemple.tg');
      await controller.confirmEmailAndProceed();

      await controller.submitIdentity(firstName: 'Awa2', lastName: 'Koffi');

      expect(_state(container).step, AuthStep.identity);
      expect(_state(container).errorMessage, isNotNull);
    });

    test('un échec d’inscription affiche le message et reste sur le mot de passe', () async {
      final (container, deps) = await _setUp();
      deps.repository.registerError = const AuthException('Un compte existe déjà avec cet e-mail.');
      final controller = _controller(container);
      await controller.submitEmail('awa@exemple.tg');
      await controller.confirmEmailAndProceed();
      await controller.submitIdentity(firstName: 'Awa', lastName: 'Koffi');

      await controller.submitSignupPassword('un-bon-mot-de-passe');

      expect(_state(container).step, AuthStep.createPassword);
      expect(_state(container).errorMessage, 'Un compte existe déjà avec cet e-mail.');
      expect(deps.deepLinks.isListening, isFalse);
    });

    test('le retour suit l’ordre inverse de l’avance', () async {
      final (container, _) = await _setUp();
      final controller = _controller(container);
      await controller.submitEmail('awa@exemple.tg');
      await controller.confirmEmailAndProceed();
      await controller.submitIdentity(firstName: 'Awa', lastName: 'Koffi');

      controller.back();
      expect(_state(container).step, AuthStep.identity);
      controller.back();
      expect(_state(container).step, AuthStep.confirmEmail);
      controller.back();
      expect(_state(container).step, AuthStep.emailEntry);
    });

    test('depuis le code d’une inscription, retour mène à la saisie de l’adresse', () async {
      final (container, deps) = await _setUp();
      await _signupToOtp(container);

      _controller(container).back();

      expect(_state(container).step, AuthStep.emailEntry);
      expect(deps.deepLinks.isListening, isFalse);
    });
  });

  group('compte existant', () {
    test('un compte vérifié passe par le mot de passe puis par le code', () async {
      final (container, deps) = await _setUp();
      deps.repository.emailCheck = const EmailCheckResult(exists: true, isVerified: true);
      final controller = _controller(container);
      await controller.submitEmail('awa@exemple.tg');

      await controller.confirmEmailAndProceed();
      expect(_state(container).step, AuthStep.loginPassword);

      await controller.submitLoginPassword('un-bon-mot-de-passe');
      expect(_state(container).step, AuthStep.otp);
      expect(deps.sessionStore.isAuthenticated.value, isFalse);

      await controller.submitOtp(FakeAuthRepository.validCode);
      expect(deps.sessionStore.isAuthenticated.value, isTrue);
    });

    test('depuis le code d’une connexion, retour mène au mot de passe', () async {
      final (container, deps) = await _setUp();
      deps.repository.emailCheck = const EmailCheckResult(exists: true, isVerified: true);
      final controller = _controller(container);
      await controller.submitEmail('awa@exemple.tg');
      await controller.confirmEmailAndProceed();
      await controller.submitLoginPassword('un-bon-mot-de-passe');

      controller.back();

      expect(_state(container).step, AuthStep.loginPassword);
    });

    test('un compte non vérifié reçoit un code tout de suite, sans mot de passe', () async {
      final (container, deps) = await _setUp();
      deps.repository.emailCheck = const EmailCheckResult(exists: true, isVerified: false);
      final controller = _controller(container);
      await controller.submitEmail('awa@exemple.tg');

      await controller.confirmEmailAndProceed();

      expect(_state(container).step, AuthStep.otp);
      expect(deps.repository.resendCalls, 1);
      expect(deps.repository.loginPasswords, isEmpty);
    });

    test('un mot de passe faux affiche le message du serveur', () async {
      final (container, deps) = await _setUp();
      deps.repository.emailCheck = const EmailCheckResult(exists: true, isVerified: true);
      deps.repository.loginError = const AuthException('E-mail ou mot de passe incorrect.');
      final controller = _controller(container);
      await controller.submitEmail('awa@exemple.tg');
      await controller.confirmEmailAndProceed();

      await controller.submitLoginPassword('faux');

      expect(_state(container).step, AuthStep.loginPassword);
      expect(_state(container).errorMessage, 'E-mail ou mot de passe incorrect.');
    });

    test('cinq échecs bloquent les essais, sans appeler le serveur une sixième fois', () async {
      final (container, deps) = await _setUp();
      deps.repository.emailCheck = const EmailCheckResult(exists: true, isVerified: true);
      deps.repository.loginError = const AuthException('E-mail ou mot de passe incorrect.');
      final controller = _controller(container);
      await controller.submitEmail('awa@exemple.tg');
      await controller.confirmEmailAndProceed();

      for (var i = 0; i < 5; i++) {
        await controller.submitLoginPassword('faux');
      }
      expect(_state(container).errorMessage, contains('Trop de tentatives'));

      await controller.submitLoginPassword('faux');
      expect(deps.repository.loginPasswords, hasLength(5));
    });
  });

  group('messagerie', () {
    test('ouvrir la messagerie délègue au lanceur', () async {
      final (container, deps) = await _setUp();
      deps.mailLauncher.result = false;

      expect(await _controller(container).openMailApp(), isFalse);
      expect(deps.mailLauncher.calls, 1);
    });
  });

  group('connexion Google et Facebook', () {
    test('un nouveau compte social passe par l’identité', () async {
      final (container, deps) = await _setUp();
      final controller = _controller(container);

      await controller.signInWithGoogle();
      expect(_state(container).step, AuthStep.identity);
      expect(_state(container).socialIdentity, isTrue);

      await controller.submitIdentity(firstName: 'Awa', lastName: 'Koffi');
      expect(deps.repository.saveIdentityCalls, 1);
      expect(deps.sessionStore.needsIdentity.value, isFalse);
    });

    test('un compte social complet ne passe pas par l’identité', () async {
      final (container, deps) = await _setUp();
      deps.repository.socialUser = const AuthUser(
        id: 'social-2',
        email: 'awa@exemple.tg',
        firstName: 'Awa',
        lastName: 'Koffi',
        isVerified: true,
        needsIdentity: false,
      );

      await _controller(container).signInWithFacebook();

      expect(_state(container).step, AuthStep.emailEntry);
      expect(deps.sessionStore.isAuthenticated.value, isTrue);
      expect(deps.sessionStore.needsIdentity.value, isFalse);
    });

    test('fermer la fenêtre du fournisseur n’affiche aucune erreur', () async {
      final (container, deps) = await _setUp();
      deps.repository.socialError = AuthException.cancelled();

      await _controller(container).signInWithGoogle();

      expect(_state(container).errorMessage, isNull);
      expect(_state(container).isLoading, isFalse);
      expect(_state(container).step, AuthStep.emailEntry);
    });

    test('un échec du fournisseur affiche son message', () async {
      final (container, deps) = await _setUp();
      deps.repository.socialError = AuthException.providerUnavailable('Google');

      await _controller(container).signInWithGoogle();

      expect(_state(container).errorMessage, contains('Google'));
    });

    test(
      'une erreur inattendue arrête le chargement et affiche un message générique',
      () async {
        final (container, deps) = await _setUp();
        deps.repository.socialError = StateError('réponse inattendue');

        await _controller(container).signInWithGoogle();

        expect(_state(container).isLoading, isFalse);
        expect(
          _state(container).errorMessage,
          AuthException.generic().publicMessage,
        );
      },
    );

    test('une session sans identité reprend à la saisie du nom', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      await deps.sessionStore.setSession(accessToken: 'jeton', needsIdentity: true);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(_state(container).step, AuthStep.identity);
      expect(_state(container).socialIdentity, isTrue);
    });

    test('changer de compte ferme la session et repart de zéro', () async {
      final (container, deps) = await _setUp();
      final controller = _controller(container);
      await controller.signInWithGoogle();

      await controller.switchAccount();

      expect(deps.repository.logoutCalls, 1);
      expect(_state(container).step, AuthStep.emailEntry);
      expect(deps.sessionStore.isAuthenticated.value, isFalse);
    });
  });
}
