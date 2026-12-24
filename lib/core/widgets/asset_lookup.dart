import 'package:flutter/services.dart';

/// Cherche un fichier d'asset selon plusieurs extensions possibles.
///
/// On peut ainsi déposer un lottie en `.lottie` ou en `.json`, une icône en `.svg` ou
/// en `.png`, un logo en `.png`, `.webp`, `.jpg` ou `.svg`, sans toucher au code.
/// Le résultat est mis en cache pour éviter de refaire la recherche.
abstract final class AssetLookup {
  static final Map<String, Future<String?>> _cache = {};

  /// Retourne le premier chemin existant parmi `$directory/$name.$extension`.
  static Future<String?> find(
      String directory, String name, List<String> extensions) {
    final key = '$directory/$name|${extensions.join(',')}';
    return _cache[key] ??= () async {
      for (final extension in extensions) {
        final path = '$directory/$name.$extension';
        try {
          await rootBundle.load(path);
          return path;
        } catch (_) {
          continue;
        }
      }
      return null;
    }();
  }

  /// Pour les tests : oublie ce qui a été lu.
  static void resetForTests() {
    _cache.clear();
  }

  const AssetLookup._();
}
