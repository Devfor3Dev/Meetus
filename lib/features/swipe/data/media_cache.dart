import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:injectable/injectable.dart';

/// Garde sur le disque les vidéos et les vignettes déjà téléchargées.
///
/// Pourquoi : la data mobile coûte cher. Une vidéo qu'on regarde en boucle ne doit être téléchargée qu'une fois, et
/// la suivante doit être prête avant qu'on swipe. Le cache est borné : 60 fichiers au plus, et ils expirent au bout de trois jours.
@lazySingleton
class MediaCache {
  MediaCache()
      : manager = CacheManager(
          Config(
            'loveline_media',
            stalePeriod: const Duration(days: 3),
            maxNrOfCacheObjects: 60,
          ),
        );

  final CacheManager manager;

  /// Fichier local de ce média, téléchargé au besoin. Retourne null si le téléchargement échoue : l'appelant
  /// peut alors lire directement l'adresse, ou afficher la vignette.
  Future<File?> fileFor(String url) async {
    if (url.isEmpty) return null;
    try {
      return await manager.getSingleFile(url).timeout(const Duration(seconds: 25));
    } catch (error) {
      debugPrint('Média indisponible : $error');
      return null;
    }
  }

  /// Lance le téléchargement sans attendre le résultat. Sert à préparer les profils suivants.
  void prefetch(String url) {
    if (url.isEmpty) return;
    manager.getSingleFile(url).then((_) {}, onError: (Object _) {});
  }
}
