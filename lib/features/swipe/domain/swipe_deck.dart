import 'package:flutter/foundation.dart';

import 'swipe_models.dart';

/// La pile de profils : celui qu'on regarde, les suivants déjà chargés, et la mémoire de ceux déjà vus.
///
/// Immuable : chaque opération rend une nouvelle pile. Les profils déjà vus sont retenus par leur
/// identifiant pour qu'un profil renvoyé deux fois par le serveur (préchargement, nouvelle
/// tentative) n'apparaisse pas deux fois de suite.
@immutable
class SwipeDeck {
  const SwipeDeck({
    this.items = const [],
    this.index = 0,
    this.seenProfileIds = const {},
    this.bufferThreshold = 3,
  });

  final List<FeedItem> items;
  final int index;
  final Set<int> seenProfileIds;

  /// Quand il reste ce nombre de profils ou moins, il est temps d'en charger d'autres.
  final int bufferThreshold;

  FeedItem? get current => index < items.length ? items[index] : null;

  FeedItem? get next => index + 1 < items.length ? items[index + 1] : null;

  int get remaining => items.length - index;

  bool get isEmpty => current == null;

  bool get needsMore => remaining <= bufferThreshold;

  /// Les prochains profils après le courant, pour précharger leurs médias.
  List<FeedItem> upcoming(int count) {
    final start = index + 1;
    if (start >= items.length) return const [];
    final end = (start + count).clamp(start, items.length).toInt();
    return items.sublist(start, end);
  }

  /// Ajoute des profils reçus. Retourne la nouvelle pile ; ceux déjà vus ou déjà présents sont écartés.
  SwipeDeck withMore(Iterable<FeedItem> incoming) {
    final known = {...seenProfileIds};
    final added = <FeedItem>[];
    for (final item in incoming) {
      if (known.add(item.profile.id)) added.add(item);
    }
    if (added.isEmpty) return this;
    return SwipeDeck(
      items: [...items, ...added],
      index: index,
      seenProfileIds: known,
      bufferThreshold: bufferThreshold,
    );
  }

  /// Remet un profil en tête de pile, par exemple après « Retour ». Il redevient le profil courant.
  SwipeDeck withFront(FeedItem item) {
    final without = items.where((i) => i.profile.id != item.profile.id).toList();
    return SwipeDeck(
      items: [item, ...without],
      index: 0,
      seenProfileIds: {...seenProfileIds, item.profile.id},
      bufferThreshold: bufferThreshold,
    );
  }

  /// Passe au profil suivant et oublie ceux déjà consommés, pour que la liste ne grandisse pas.
  SwipeDeck advance() {
    if (current == null) return this;
    final trimmed = items.sublist(index + 1);
    return SwipeDeck(
      items: trimmed,
      index: 0,
      seenProfileIds: seenProfileIds,
      bufferThreshold: bufferThreshold,
    );
  }

  /// Repart de zéro, par exemple après un changement de filtres. Les profils réellement vus restent connus, mais
  /// ceux qui étaient chargés sans avoir été regardés sont oubliés : le serveur peut les reproposer.
  SwipeDeck cleared({bool forgetSeen = false}) {
    final unconsumed = {for (final item in items) item.profile.id};
    return SwipeDeck(
      seenProfileIds: forgetSeen ? const {} : seenProfileIds.difference(unconsumed),
      bufferThreshold: bufferThreshold,
    );
  }
}
