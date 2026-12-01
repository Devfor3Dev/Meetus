import 'package:flutter/services.dart';

/// Cherche un fichier d'asset selon plusieurs extensions possibles.
///
/// On peut ainsi déposer un lottie en `.lottie` ou en `.json`, une icône en `.svg` ou
/// en `.png`, un logo en `.png`, `.webp`, `.jpg` ou `.svg`, sans toucher au code.
/// Le résultat est mis en cache : le manifeste n'est lu qu'une fois.
abstract final class AssetLookup {
  static Future<Set<String>>? _manifest;
  static final Map<String, Future<String?>> _cache = {};

  static Future<Set<String>> _assets() {
    return _manifest ??= AssetManifest.loadFromAssetBundle(rootBundle)
        .then((manifest) => manifest.listAssets().toSet())
        .catchError((Object _) => <String>{});
  }

  /// Retourne le premier chemin existant parmi `$directory/$name.$extension`.
  static Future<String?> find(String directory, String name, List<String> extensions) {
    final key = '$directory/$name|${extensions.join(',')}';
    return _cache[key] ??= () async {
      final assets = await _assets();
      for (final extension in extensions) {
        final path = '$directory/$name.$extension';
        if (assets.contains(path)) return path;
      }
      return null;
    }();
  }

  /// Pour les tests : oublie ce qui a été lu.
  static void resetForTests() {
    _manifest = null;
    _cache.clear();
  }

  const AssetLookup._();
}
