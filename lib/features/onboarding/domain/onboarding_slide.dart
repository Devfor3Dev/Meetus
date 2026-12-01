import 'package:flutter/widgets.dart';

import '../../../core/constants/app_assets.dart';

/// Contenu d'une diapositive. On a que la logique ici
@immutable
class OnboardingSlide {
  const OnboardingSlide({
    required this.title,
    required this.body,
    required this.imageAsset,
    this.imageAlignment = Alignment.center,
  });

  final String title;
  final String body;
  final String imageAsset;

  /// Partie de la photo à garder visible quand elle est recadrée en plein écran.
  final Alignment imageAlignment;
}

/// Les 4 diapositives affichées au premier lancement.
///
/// Les textes sont des propositions à valider plus tard, écrits au tutoiement. Les espaces
/// insécables (écrites \u00a0 dans le code) empêchent « ? » de passer seul à la ligne.
abstract final class OnboardingContent {
  static final List<OnboardingSlide> slides = [
    OnboardingSlide(
      title: 'Tu partages déjà la même cantine.\nEt si tu partageais plus\u00a0?',
      body: 'Il y a peut-être quelqu’un qui te plaît à l’UK. '
          'Loveline te donne la possibilité de l’aborder.',
      imageAsset: AppAssets.onboardingSlide(1),
      imageAlignment: const Alignment(0, -0.3),
    ),
    OnboardingSlide(
      title: 'Le feeling ne se cache pas.\nIl se partage.',
      body: 'Un profil te plaît ? Fais le premier pas avec un like. '
          'Si c’est réciproque, il sera temps de faire connaissance.',
      imageAsset: AppAssets.onboardingSlide(1),
      imageAlignment: const Alignment(0, -0.3),
    ),
    OnboardingSlide(
      title: 'Cette fois,\nc’est à la fille de jouer.',
      body: 'Quand il y a un match, c’est la fille qui écrit en premier. '
          'Si tu es une fille, c’est à toi de lancer la conversation.',
      imageAsset: AppAssets.onboardingSlide(2),
      imageAlignment: const Alignment(0, -0.3),
    ),
    OnboardingSlide(
      title: 'La prochaine belle histoire\npourrait commencer ici\u00a0?',
      body: 'Un premier message, des fous rires, un rendez-vous après les cours. '
          'À toi de voir où cette rencontre peut te mener.',
      imageAsset: AppAssets.onboardingSlide(3),
      imageAlignment: const Alignment(0, -0.3),
    ),
  ];
}
