import 'dart:convert';

import 'package:injectable/injectable.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/storage/local_preferences_service.dart';
import '../domain/outbox.dart';
import '../domain/swipe_exception.dart';
import 'swipe_repository.dart';

/// File d'attente des swipes qui n'ont pas pu partir. Le réseau est souvent instable : la personne ne doit pas
/// attendre la réponse du serveur pour passer au profil suivant, et un swipe ne doit jamais être perdu.
/// La file survit à la fermeture de l'application.
@lazySingleton
class SwipeOutbox {
  SwipeOutbox(this._prefs) : _queue = decodeQueue<PendingSwipe>(_prefs.getRaw(AppStorageKeys.swipeOutbox), PendingSwipe.fromJson);

  static const int maxSize = 200;

  final LocalPreferencesService _prefs;
  List<PendingSwipe> _queue;
  bool _flushing = false;

  int get length => _queue.length;

  Future<void> enqueue(PendingSwipe swipe) async {
    // Un swipe par affichage : si le même est déjà en attente, on ne le double pas.
    if (_queue.any((s) => s.impressionId == swipe.impressionId)) return;
    _queue = [..._queue, swipe];
    if (_queue.length > maxSize) _queue = _queue.sublist(_queue.length - maxSize);
    await _persist();
  }

  /// Retire un swipe encore en attente d'envoi. Sert à « Retour » : si le swipe n'est pas encore parti, il suffit de
  /// l'oublier, le serveur n'en a jamais entendu parler. Retourne true s'il était dans la file.
  Future<bool> remove(int impressionId) async {
    final before = _queue.length;
    _queue = _queue.where((s) => s.impressionId != impressionId).toList();
    if (_queue.length == before) return false;
    await _persist();
    return true;
  }

  /// Renvoie les swipes en attente. S'arrête au premier échec réseau. Retourne le nombre de swipes réglés.
  Future<int> flush(SwipeRepository repository) async {
    if (_flushing || _queue.isEmpty) return 0;
    _flushing = true;
    try {
      final before = _queue.length;
      _queue = await drain<PendingSwipe>(_queue, (swipe) async {
        try {
          await repository.swipe(
            impressionId: swipe.impressionId,
            decision: swipe.decision,
            dwellMs: swipe.dwellMs,
          );
          return true;
        } on SwipeException catch (error) {
          // Coupure : on réessaiera. Refus du serveur (déjà décidé, profil disparu) : on abandonne ce swipe.
          return !error.isNetwork;
        }
      });
      await _persist();
      return before - _queue.length;
    } finally {
      _flushing = false;
    }
  }

  Future<void> _persist() {
    if (_queue.isEmpty) return _prefs.removeRaw(AppStorageKeys.swipeOutbox);
    return _prefs.setRaw(AppStorageKeys.swipeOutbox, jsonEncode(_queue.map((s) => s.toJson()).toList()));
  }
}
