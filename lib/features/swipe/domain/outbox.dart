import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'swipe_models.dart';

/// Un swipe qui n'a pas pu partir faute de réseau.
@immutable
class PendingSwipe {
  const PendingSwipe({
    required this.impressionId,
    required this.decision,
    this.dwellMs,
    required this.queuedAt,
  });

  final int impressionId;
  final SwipeDecision decision;
  final int? dwellMs;
  final DateTime queuedAt;

  Map<String, Object?> toJson() => {
        'impression_id': impressionId,
        'decision': decision.apiValue,
        'dwell_ms': dwellMs,
        'queued_at': queuedAt.toUtc().toIso8601String(),
      };

  static PendingSwipe? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['impression_id'];
    final decision = SwipeDecision.fromApi(raw['decision'] as String?);
    final queued = DateTime.tryParse(raw['queued_at'] as String? ?? '');
    if (id is! int || decision == null || queued == null) return null;
    return PendingSwipe(
      impressionId: id,
      decision: decision,
      dwellMs: raw['dwell_ms'] as int?,
      queuedAt: queued,
    );
  }
}

/// Lit une file enregistrée en JSON. Un contenu abîmé donne une file vide plutôt qu'un plantage.
List<T> decodeQueue<T>(String? raw, T? Function(Object?) parse) {
  if (raw == null || raw.isEmpty) return <T>[];
  try {
    final list = jsonDecode(raw);
    if (list is! List) return <T>[];
    return [
      for (final entry in list)
        if (parse(entry) case final T value) value,
    ];
  } on FormatException {
    return <T>[];
  }
}

/// Vide une file dans l'ordre. [send] retourne true quand l'élément est réglé (envoyé, ou refusé pour de bon
/// par le serveur) et false quand il faut réessayer plus tard (réseau coupé). À la première réponse false
/// on s'arrête : inutile d'essayer les suivants sans réseau, et l'ordre est préservé.
/// Retourne ce qui reste à envoyer.
Future<List<T>> drain<T>(List<T> queue, Future<bool> Function(T item) send) async {
  final remaining = List<T>.of(queue);
  while (remaining.isNotEmpty) {
    final done = await send(remaining.first);
    if (!done) break;
    remaining.removeAt(0);
  }
  return remaining;
}

/// Découpe une liste en paquets de [size] éléments au plus.
List<List<T>> chunks<T>(List<T> items, int size) {
  assert(size > 0);
  return [
    for (var i = 0; i < items.length; i += size)
      items.sublist(i, (i + size).clamp(0, items.length).toInt()),
  ];
}
