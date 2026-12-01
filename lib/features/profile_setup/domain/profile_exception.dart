/// Erreur du module profil. [publicMessage] est toujours ce qui s'affiche à l'écran.
class ProfileException implements Exception {
  const ProfileException(this.publicMessage);

  final String publicMessage;

  factory ProfileException.network() =>
      const ProfileException('Connexion impossible. Vérifie ton réseau et réessaie.');

  factory ProfileException.generic() =>
      const ProfileException('Une erreur est survenue. Réessaie dans un instant.');

  @override
  String toString() => publicMessage;
}
