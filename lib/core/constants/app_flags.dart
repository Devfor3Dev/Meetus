/// Interrupteurs de développement, `--dart-define`.
abstract final class AppFlags {
  /// Active le fil de démonstration : des profils fictifs, sans serveur de swipe. Utile tant que
  /// l'API Django n'est pas encore présent. Exemple : `flutter run --dart-define=FEED_DEMO=true`.
  static const bool feedDemo = bool.fromEnvironment('FEED_DEMO');
}
