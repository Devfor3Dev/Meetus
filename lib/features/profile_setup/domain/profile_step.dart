/// Étapes de la création du profil, dans l'ordre. Chaque étape est un écran à part, comme
library;

enum ProfileStep {
  /// Avertissement : tout sera vérifié avec un document.
  notice,
  gender,
  birthDate,
  faculty,
  interests,
  videos,
  photos,
  bio,
  verification,

  /// Bienvenue, une fois le profil envoyé.
  welcome;

  /// Étapes qui comptent dans la barre de progression : de gender à verification.
  static const List<ProfileStep> counted = [
    gender,
    birthDate,
    faculty,
    interests,
    videos,
    photos,
    bio,
    verification,
  ];

  /// Position dans la barre de progression, ou null pour l'avertissement et la bienvenue.
  int? get progressIndex {
    final position = counted.indexOf(this);
    return position < 0 ? null : position;
  }

  /// Avancement de la lueur d'arrière-plan, entre 0 et 1.
  double get glowProgress => index / (ProfileStep.values.length - 1);

  ProfileStep? get previous => index == 0 ? null : ProfileStep.values[index - 1];

  ProfileStep? get next =>
      index == ProfileStep.values.length - 1 ? null : ProfileStep.values[index + 1];
}
