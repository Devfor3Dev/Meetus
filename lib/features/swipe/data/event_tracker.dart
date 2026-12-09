import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/storage/local_preferences_service.dart';
import '../domain/outbox.dart';
import '../domain/swipe_exception.dart';
import '../domain/uuid4.dart';
import 'swipe_repository.dart';

/// Collecte les signaux d'usage (vidéo lue, mise en pause, durée d'attention) et les envoie par paquets.
///
/// Ces signaux alimentent le futur apprentissage, mais ne doivent jamais gêner la personne : on les garde sur
/// l'appareil, on les envoie quand il y a du réseau, et on en perd plutôt que de ralentir l'écran. Chaque
/// événement porte un identifiant créé ici : renvoyer un paquet qui a déjà été reçu est sans effet.
@lazySingleton
class EventTracker {
  EventTracker(this._prefs, this._repository)
      : _queue = decodeQueue<Map<String, Object?>>(_prefs.getRaw(AppStorageKeys.eventOutbox), _parse);

  static const int maxQueue = 500;
  static const int batchSize = 100;
  static const int flushThreshold = 20;

  final LocalPreferencesService _prefs;
  final SwipeRepository _repository;
  List<Map<String, Object?>> _queue;
  bool _flushing = false;

  @visibleForTesting
  List<Map<String, Object?>> get queue => List.unmodifiable(_queue);

  static Map<String, Object?>? _parse(Object? raw) =>
      raw is Map<String, dynamic> && raw['event_id'] is String && raw['type'] is String ? Map<String, Object?>.of(raw) : null;

  /// Note un événement. Ne lève jamais et ne bloque pas : l'envoi se fait en arrière-plan.
  void record(
    String type, {
    String? requestId,
    int? subjectId,
    Map<String, Object?> payload = const {},
    DateTime? now,
  }) {
    final event = <String, Object?>{
      'event_id': Uuid4.generate(),
      'type': type,
      'occurred_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
      if (requestId != null && requestId.isNotEmpty) 'request_id': requestId,
      if (subjectId != null) 'subject_id': subjectId,
      if (payload.isNotEmpty) 'payload': payload,
    };
    _queue = [..._queue, event];
    if (_queue.length > maxQueue) _queue = _queue.sublist(_queue.length - maxQueue);
    unawaited(_persist());
    if (_queue.length >= flushThreshold) unawaited(flush());
  }

  /// Envoie ce qui est en attente, par paquets. S'arrête à la première coupure réseau et garde le reste.
  Future<void> flush() async {
    if (_flushing || _queue.isEmpty) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty) {
        final batch = chunks<Map<String, Object?>>(_queue, batchSize).first;
        try {
          await _repository.sendEvents(batch);
        } on SwipeException catch (error) {
          if (error.isNetwork) break;
          // Refus du serveur : réessayer ne servirait à rien, et un paquet refusé bloquerait tous les suivants.
        }
        final sent = batch.map((e) => e['event_id']).toSet();
        _queue = _queue.where((e) => !sent.contains(e['event_id'])).toList();
        await _persist();
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> _persist() {
    if (_queue.isEmpty) return _prefs.removeRaw(AppStorageKeys.eventOutbox);
    return _prefs.setRaw(AppStorageKeys.eventOutbox, jsonEncode(_queue));
  }
}
