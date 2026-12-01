import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/auth_flow_screen.dart';
import '../../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../../features/profile_setup/presentation/screens/profile_setup_screen.dart';
import '../di/injection.dart';
import '../storage/auth_session_store.dart';
import '../storage/local_preferences_service.dart';
import 'routes.dart';

/// Construit le routeur.
/// la navigation
/// qui viens de l'état de session et de l'onboarding, et le routeur se réévalue à
/// chaque changement.
GoRouter buildAppRouter() {
  final session = getIt<AuthSessionStore>();

  return GoRouter(
    initialLocation: Routes.onboarding,
    refreshListenable: Listenable.merge([
      session.isAuthenticated,
      session.needsIdentity,
      session.needsProfile,
    ]),
    redirect: (context, state) => resolveRedirect(
      location: state.matchedLocation,
      hasSeenOnboarding: getIt<LocalPreferencesService>().hasSeenOnboarding,
      isAuthenticated: session.isAuthenticated.value,
      needsIdentity: session.needsIdentity.value,
      needsProfile: session.needsProfile.value,
    ),
    routes: [
      GoRoute(path: Routes.onboarding, builder: (context, state) => const OnboardingScreen()),
      GoRoute(path: Routes.auth, builder: (context, state) => const AuthFlowScreen()),
      GoRoute(path: Routes.profileSetup, builder: (context, state) => const ProfileSetupScreen()),
      GoRoute(path: Routes.home, builder: (context, state) => const _HomePlaceholder()),
    ],
  );
}

/// Règle de redirection, séparée du routeur pour être testée sans interface.
/// Retourne null quand l'utilisateur est déjà au bon endroit.
///
/// Ordre pour quelqu'un de connecté : identité (prénom et nom), puis création du
/// profil, puis accueil.
String? resolveRedirect({
  required String location,
  required bool hasSeenOnboarding,
  required bool isAuthenticated,
  required bool needsIdentity,
  required bool needsProfile,
}) {
  if (isAuthenticated) {
    if (needsIdentity) return location == Routes.auth ? null : Routes.auth;
    if (needsProfile) return location == Routes.profileSetup ? null : Routes.profileSetup;
    final isEntryScreen = location == Routes.onboarding ||
        location == Routes.auth ||
        location == Routes.profileSetup;
    return isEntryScreen ? Routes.home : null;
  }

  if (!hasSeenOnboarding) {
    return location == Routes.onboarding ? null : Routes.onboarding;
  }
  return location == Routes.auth ? null : Routes.auth;
}

/// Accueil : écran noir tant que le fil de swipe n'existe pas.
class _HomePlaceholder extends StatelessWidget {
  const _HomePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(backgroundColor: Colors.black, body: SizedBox.expand());
  }
}
