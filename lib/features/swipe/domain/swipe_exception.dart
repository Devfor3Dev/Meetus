/// Erreur du module swipe. [publicMessage] est toujours ce qui s'affiche. [isNetwork] distingue une
/// coupure (on réessaiera plus tard) d'un refus du serveur (inutile de réessayer).
class SwipeException implements Exception {
  const SwipeException(this.publicMessage, {this.isNetwork = false, this.code});

  final String publicMessage;
  final bool isNetwork;
  final String? code;

  factory SwipeException.network() => const SwipeException(
        'Connexion impossible. Vérifie ton réseau et réessaie.',
        isNetwork: true,
      );

  factory SwipeException.generic() =>
      const SwipeException('Une erreur est survenue. Réessaie dans un instant.');

  /// Refus définitif : le serveur a compris la demande et la rejette, la rejouer donnera la même réponse.
  /// Refus pour une raison d'abonnement ou de quota : à présenter comme une information, pas comme une panne.
  bool get isEntitlement => code == 'entitlement_required';

  bool get isPermanent => !isNetwork && code != null && _permanent.contains(code);

  static const Set<String> _permanent = {
    'already_decided',
    'impression_not_found',
    'invalid_decision',
    'validation_error',
  };

  @override
  String toString() => publicMessage;
}
