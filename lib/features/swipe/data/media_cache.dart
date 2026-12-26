import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:injectable/injectable.dart';

/// Garde sur le disque les vidéos et les vignettes déjà téléchargées.
///
/// Pourquoi : la data mobile coûte cher. Une vidéo qu'on regarde en boucle ne doit être téléchargée qu'une fois, et
/// la suivante doit être prête avant qu'on swipe. Le cache est borné : 60 fichiers au plus, et ils expirent au bout de trois jours.
///
/// Le téléchargement à l'avance ne réserve aucun décodeur : c'est le `VideoPool` qui s'en occupe, et seulement
/// pour la carte courante, la suivante et la précédente. Le serveur diffuse des vidéos réencodées d'environ 2 Mo : on
/// les télécharge en entier, `flutter_cache_manager` ne sait pas s'arrêter au premier mégaoctet.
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

  /// Deux téléchargements à la fois : assez pour que la suivante soit prête, pas assez pour saturer
  /// une connexion 4G faible pendant qu'on regarde une vidéo.
  static const int maxParallelPrefetch = 2;

  final CacheManager manager;

  final List<String> _pending = [];
  final Set<String> _running = {};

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
  void prefetch(String url) => prefetchAll([url]);

  /// Remplace la file d'attente par ces adresses, de la plus proche à la plus lointaine. Celles qu'on a déjà
  /// dépassées en swipant sont abandonnées, celles qui téléchargent déjà continuent.
  void prefetchAll(List<String> urls) {
    _pending
      ..clear()
      ..addAll(urls.where((url) => url.isNotEmpty && !_running.contains(url)));
    _pump();
  }

  void _pump() {
    while (_running.length < maxParallelPrefetch && _pending.isNotEmpty) {
      final url = _pending.removeAt(0);
      _running.add(url);
      manager.getSingleFile(url).then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
        _running.remove(url);
        _pump();
      });
    }
  }
}
