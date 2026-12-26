import 'dart:collection';

import '../../data/media_cache.dart';
import '../../domain/swipe_models.dart';
import 'card_player.dart';

/// Réserve de lecteurs vidéo, avec une fenêtre glissante de trois.
///
/// Un téléphone d'entrée de gamme n'a que deux à quatre décodeurs matériels H.264. Au-delà, Android
/// lève une `CodecException` ou bascule sur le décodage logiciel : l'image saccade et le téléphone chauffe.
/// Le pool plafonne donc le nombre de lecteurs vivants (`capacity`, 3 par défaut) :
///
/// * N : la carte à l'écran, épinglée (jamais évincée), c'est elle qui joue ;
/// * N+1 : la suivante, décodeur déjà initialisé et calé sur la première image ;
/// * N-1 : la carte qu'on vient de swiper, en pause, pour que « Retour » soit instantané.
///
/// Tout le reste est libéré tout de suite avec `dispose()`. Le téléchargement des vidéos plus loin
/// ne passe pas par ici : c'est `MediaCache.prefetchAll`, qui ne réserve aucun décodeur.
///
/// Le pool ne fait pas partie de l'injection : c'est la pile de cartes qui le possède et le passe à la fiche
/// détaillée, pour que les deux se partagent les mêmes trois décodeurs.
class VideoPool {
  VideoPool({required MediaCache cache, this.capacity = 3}) : _cache = cache;

  final MediaCache _cache;
  final int capacity;

  /// Du moins récemment utilisé au plus récent : c'est l'ordre d'éviction.
  final LinkedHashMap<int, CardPlayer> _players = LinkedHashMap<int, CardPlayer>();
  final Set<int> _pinned = <int>{};

  int get length => _players.length;

  bool contains(SwipeMedia media) => _players.containsKey(media.id);

  /// Le lecteur de ce média s'il existe déjà. Ne crée rien, donc sans risque dans un `build`.
  CardPlayer? peek(SwipeMedia? media) => media == null ? null : _players[media.id];

  /// Retourne le lecteur de ce média, en le créant au besoin. Si le plafond est dépassé, le lecteur le moins
  /// récemment utilisé et non épinglé est libéré.
  CardPlayer playerFor(
    SwipeMedia media, {
    void Function(String type, Map<String, Object?> payload)? onEvent,
  }) {
    final existing = _players.remove(media.id);
    if (existing != null) {
      _players[media.id] = existing;
      return existing;
    }
    final player = CardPlayer(media: media, cache: _cache, onEvent: onEvent);
    _players[media.id] = player;
    _trim();
    return player;
  }

  /// Fixe la fenêtre : garde la carte courante (épinglée), la suivante et la précédente, libère tous les autres.
  /// Les médias qui sont des photos n'ont pas de lecteur et sont ignorés.
  void window({SwipeMedia? current, SwipeMedia? next, SwipeMedia? previous}) {
    final wanted = <SwipeMedia?>[current, next, previous];
    final keep = {
      for (final media in wanted)
        if (media != null && media.isVideo) media.id,
    };
    _pinned
      ..clear()
      ..addAll({if (current != null && current.isVideo) current.id});
    for (final id in _players.keys.where((id) => !keep.contains(id)).toList()) {
      _players.remove(id)?.dispose();
    }
  }

  /// Libère le lecteur d'un média, sauf s'il est épinglé. Sert à la fiche : une vidéo qu'on a quittée
  /// rend son décodeur tout de suite.
  void release(SwipeMedia media) {
    if (_pinned.contains(media.id)) return;
    _players.remove(media.id)?.dispose();
  }

  void dispose() {
    for (final player in _players.values) {
      player.dispose();
    }
    _players.clear();
    _pinned.clear();
  }

  void _trim() {
    while (_players.length > capacity) {
      final victim = _players.keys.firstWhere((id) => !_pinned.contains(id), orElse: () => -1);
      if (victim == -1) return;
      _players.remove(victim)?.dispose();
    }
  }
}
