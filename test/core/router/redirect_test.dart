import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/router/app_router.dart';
import 'package:loveline/core/router/routes.dart';

String? _go(
  String location, {
  bool seen = true,
  bool authenticated = false,
  bool needsIdentity = false,
  bool needsProfile = false,
}) {
  return resolveRedirect(
    location: location,
    hasSeenOnboarding: seen,
    isAuthenticated: authenticated,
    needsIdentity: needsIdentity,
    needsProfile: needsProfile,
  );
}

void main() {
  group('visiteur non connecté', () {
    test('voit l’onboarding tant qu’il ne l’a pas vu', () {
      expect(_go(Routes.onboarding, seen: false), isNull);
      expect(_go(Routes.auth, seen: false), Routes.onboarding);
    });

    test('est dirigé vers le flux d’authentification une fois l’onboarding vu', () {
      expect(_go(Routes.onboarding), Routes.auth);
      expect(_go(Routes.auth), isNull);
    });

    test('ne peut pas atteindre l’accueil ni la création du profil', () {
      expect(_go(Routes.home), Routes.auth);
      expect(_go(Routes.profileSetup), Routes.auth);
    });
  });

  group('utilisateur connecté qui doit encore terminer le flux', () {
    test('reste sur le flux tant que son identité manque', () {
      expect(_go(Routes.auth, authenticated: true, needsIdentity: true), isNull);
      for (final route in [Routes.onboarding, Routes.home]) {
        expect(_go(route, authenticated: true, needsIdentity: true), Routes.auth);
      }
    });

  });

  group('utilisateur connecté qui doit créer son profil', () {
    test('reste sur la création du profil', () {
      expect(_go(Routes.profileSetup, authenticated: true, needsProfile: true), isNull);
      for (final route in [Routes.onboarding, Routes.auth, Routes.home]) {
        expect(
          _go(route, authenticated: true, needsProfile: true),
          Routes.profileSetup,
        );
      }
    });

    test('l’identité passe avant le profil', () {
      expect(
        _go(Routes.profileSetup, authenticated: true, needsIdentity: true, needsProfile: true),
        Routes.auth,
      );
    });
  });

  group('utilisateur connecté, flux terminé', () {
    test('quitte les écrans d’entrée pour l’accueil', () {
      for (final route in [Routes.onboarding, Routes.auth]) {
        expect(_go(route, authenticated: true), Routes.home);
      }
    });

    test('reste sur l’accueil', () {
      expect(_go(Routes.home, authenticated: true), isNull);
    });

    test('ne retourne pas à la création du profil', () {
      expect(_go(Routes.profileSetup, authenticated: true), Routes.home);
    });
  });
}
