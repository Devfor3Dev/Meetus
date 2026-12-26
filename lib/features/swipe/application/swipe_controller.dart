import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/injection.dart';
import '../data/event_tracker.dart';
import '../data/media_cache.dart';
import '../data/swipe_outbox.dart';
import '../data/swipe_repository.dart';
import '../domain/feed_preferences.dart';
import '../domain/outbox.dart';
import '../domain/swipe_deck.dart';
import '../domain/swipe_exception.dart';
import '../domain/swipe_models.dart';

enum DeckStatus { loading, ready, empty, error }

/// Le match à montrer : la personne concernée.
@immutable
class MatchInfo {
  const MatchInfo({required this.profile, this.matchId});

  final SwipeProfile profile;
  final int? matchId;
}

@immutable
class SwipeState {
  const SwipeState({
    this.deck = const SwipeDeck(),
    this.status = DeckStatus.loading,
    this.errorMessage,
    this.match,
    this.preferences = const FeedPreferences(),
    this.entitlements = Entitlements.unknown,
    this.givenLikes = const [],
    this.notice,
    this.busy = false,
  });

  final SwipeDeck deck;
  final DeckStatus status;
  final String? errorMessage;
  final MatchInfo? match;
  final FeedPreferences preferences;
  final Entitlements entitlements;
  final List<SwipeProfile> givenLikes;

  /// Message passager affiché en bas de l'écran (échec d'un blocage, quota épuisé…).
  final String? notice;

  /// Une action qui attend le serveur est en cours (super like, retour) : les autres boutons patientent.
  final bool busy;

  SwipeState copyWith({
    SwipeDeck? deck,
    DeckStatus? status,
    String? errorMessage,
    MatchInfo? match,
    FeedPreferences? preferences,
    Entitlements? entitlements,
    List<SwipeProfile>? givenLikes,
    String? notice,
    bool? busy,
    bool clearError = false,
    bool clearMatch = false,
    bool clearNotice = false,
  }) {
    return SwipeState(
      deck: deck ?? this.deck,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      match: clearMatch ? null : (match ?? this.match),
      preferences: preferences ?? this.preferences,
      entitlements: entitlements ?? this.entitlements,
      givenLikes: givenLikes ?? this.givenLikes,
      notice: clearNotice ? null : (notice ?? this.notice),
      busy: busy ?? this.busy,
    );
  }
}

/// Le dernier swipe, retenu pour pouvoir l'annuler.
class _LastDecision {
  _LastDecision(this.item, this.decision, this.send);

  final FeedItem item;
  final SwipeDecision decision;

  /// L'envoi au serveur, tant qu'il n'est pas terminé (null pour un super like, déjà confirmé avant d'avancer).
  final Future<void>? send;
}

class SwipeController extends Notifier<SwipeState> {
  SwipeRepository get _repository => getIt<SwipeRepository>();
  SwipeOutbox get _outbox => getIt<SwipeOutbox>();
  EventTracker get _tracker => getIt<EventTracker>();

  static const int pageSize = 10;
  static const Duration flushEvery = Duration(seconds: 20);

  bool _fetching = false;
  DateTime _shownAt = DateTime.now();
  Timer? _flushTimer;
  _LastDecision? _last;

  /// Résultat d'un super like déjà accepté par le serveur, en attendant que l'écran termine son animation.
  SwipeOutcome? _superOutcome;

  @override
  SwipeState build() {
    // Les dépendances sont lues une fois : à la fermeture, le conteneur d'injection peut déjà être vidé.
    final tracker = _tracker;
    final outbox = _outbox;
    final repository = _repository;
    _flushTimer = Timer.periodic(flushEvery, (_) {
      unawaited(tracker.flush());
      unawaited(outbox.flush(repository));
    });
    ref.onDispose(() {
      _flushTimer?.cancel();
      unawaited(tracker.flush());
    });
    Future<void>.microtask(_start);
    return const SwipeState();
  }

  Future<void> _start() async {
    _tracker.record('session_start');
    unawaited(_outbox.flush(_repository));
    unawaited(_loadPreferences());
    unawaited(_loadEntitlements());
    await _fetch();
  }

  Future<void> _loadPreferences() async {
    try {
      state = state.copyWith(preferences: await _repository.getPreferences());
    } on SwipeException {
      // Les préférences par défaut suffisent pour afficher un fil.
    }
  }

  Future<void> _loadEntitlements() async {
    try {
      state = state.copyWith(entitlements: await _repository.getEntitlements());
    } on SwipeException {
      // Sans réponse, tout reste permis côté écran : c'est le serveur qui tranche à chaque action.
    }
  }

  /// Bouton « Réessayer ».
  Future<void> reload() async {
    state = state.copyWith(status: DeckStatus.loading, clearError: true);
    await _fetch();
  }

  Future<void> _fetch() async {
    if (_fetching) return;
    _fetching = true;
    try {
      final page = await _repository.fetchFeed(size: pageSize);
      final deck = state.deck.withMore(page.items);
      if (state.deck.isEmpty) _shownAt = DateTime.now();
      state = state.copyWith(
        deck: deck,
        status: deck.isEmpty ? DeckStatus.empty : DeckStatus.ready,
        clearError: true,
      );
      _prefetchUpcomingMedia();
    } on SwipeException catch (error) {
      if (state.deck.isEmpty) {
        state = state.copyWith(
            status: DeckStatus.error, errorMessage: error.publicMessage);
      }
      // Avec des profils déjà chargés, un échec du préchargement ne se voit pas : on réessaiera au prochain swipe.
    } finally {
      _fetching = false;
    }
  }

  void _prefetchUpcomingMedia() {
    final urls = <String>[];
    if (state.deck.current != null) {
      for (final media in state.deck.current!.profile.media) {
        if (media.url.isNotEmpty) urls.add(media.url);
      }
    }
    for (final item in state.deck.upcoming(8)) {
      for (final media in item.profile.media) {
        if (media.url.isNotEmpty) urls.add(media.url);
      }
    }
    if (urls.isNotEmpty) {
      getIt<MediaCache>().prefetchAll(urls);
    }
  }

  /// À appeler quand un nouveau profil devient visible : sert à mesurer le temps passé dessus.
  void markShown() => _shownAt = DateTime.now();

  /// Enregistre un signal d'usage lié à un profil.
  void track(String type, FeedItem item,
      {Map<String, Object?> payload = const {}}) {
    _tracker.record(type,
        requestId: item.requestId,
        subjectId: item.profile.id,
        payload: payload);
  }

  int get _dwellMs => DateTime.now()
      .difference(_shownAt)
      .inMilliseconds
      .clamp(0, 3600000)
      .toInt();

  List<SwipeProfile> _withGivenLike(SwipeProfile profile) => [
        for (final existing in state.givenLikes)
          if (existing.id != profile.id) existing,
        profile,
      ];

  // --- Like et passer : l'écran avance tout de suite, l'envoi suit ---------------------------

  /// La personne a décidé. Pour `like` et `pass`, l'écran avance sans attendre le serveur. Pour `superLike`, le serveur
  /// a DÉJÀ accepté (voir [trySuperLike]) : ici on ne fait qu'avancer, une fois l'animation terminée.
  Future<void> decide(SwipeDecision decision) async {
    final item = state.deck.current;
    if (item == null) return;

    if (decision == SwipeDecision.superLike) {
      final outcome = _superOutcome;
      _superOutcome = null;
      _last = _LastDecision(item, decision, null);
      state = state.copyWith(givenLikes: _withGivenLike(item.profile));
      _advance();
      if (outcome != null && outcome.matched) {
        state = state.copyWith(
          match: MatchInfo(profile: item.profile, matchId: outcome.matchId),
        );
      }
      return;
    }

    final send = _send(item, decision, _dwellMs);
    _last = _LastDecision(item, decision, send);
    _advance();
    unawaited(send);
  }

  void _advance() {
    final deck = state.deck.advance();
    _shownAt = DateTime.now();
    state = state.copyWith(
      deck: deck,
      status: deck.isEmpty ? DeckStatus.loading : DeckStatus.ready,
    );
    _prefetchUpcomingMedia();
    if (deck.needsMore) unawaited(_fetch());
  }

  Future<void> _send(FeedItem item, SwipeDecision decision, int dwellMs) async {
    try {
      final outcome = await _repository.swipe(
        impressionId: item.impressionId,
        decision: decision,
        dwellMs: dwellMs,
      );
      if (decision == SwipeDecision.like) {
        state = state.copyWith(givenLikes: _withGivenLike(item.profile));
      }
      if (outcome.matched && decision == SwipeDecision.like) {
        state = state.copyWith(
            match: MatchInfo(profile: item.profile, matchId: outcome.matchId));
      }
      // Une réponse prouve que le réseau est revenu : on en profite pour vider la file.
      unawaited(_outbox.flush(_repository));
    } on SwipeException catch (error) {
      if (error.isNetwork) {
        await _outbox.enqueue(PendingSwipe(
          impressionId: item.impressionId,
          decision: decision,
          dwellMs: dwellMs,
          queuedAt: DateTime.now(),
        ));
      }
      // Refus définitif (déjà décidé, profil disparu) : rien à garder.
    }
  }

  // --- Super like : on attend le serveur AVANT d'avancer -------------------------------------

  /// Envoie un super like. Contrairement à un like, il est limité par abonnement : il faut que le serveur l'accepte
  /// avant de faire partir la carte. Retourne true s'il est accepté ; l'écran lance alors son animation puis appelle
  /// `decide(SwipeDecision.superLike)`. Retourne false avec un message (quota, abonnement, réseau) sans toucher à la pile.
  Future<bool> trySuperLike() async {
    final item = state.deck.current;
    if (item == null || state.busy) return false;

    final e = state.entitlements;
    if (e.superLikesExhausted) {
      state = state.copyWith(
        notice: e.superLikesLimit == 0
            ? 'Le super like est réservé aux abonnés.'
            : 'Tu as utilisé tous tes super likes du jour.',
      );
      return false;
    }

    state = state.copyWith(busy: true);
    try {
      _superOutcome = await _repository.swipe(
        impressionId: item.impressionId,
        decision: SwipeDecision.superLike,
        dwellMs: _dwellMs,
      );
      final left = e.superLikesRemaining;
      state = state.copyWith(
          entitlements: e.copyWith(
              superLikesRemaining:
                  left == null ? null : (left - 1).clamp(0, left).toInt()));
      return true;
    } on SwipeException catch (error) {
      // Hors ligne, on refuse : le quota ne peut pas être vérifié sans le serveur.
      state = state.copyWith(
          notice: error.isNetwork
              ? 'Il faut du réseau pour envoyer un super like.'
              : error.publicMessage);
      if (error.isEntitlement) unawaited(_loadEntitlements());
      return false;
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  // --- Retour ---------------------------------------------------------------------------------

  /// Annule le dernier swipe et remet le profil à l'écran. Si le swipe n'était pas encore parti (file d'attente hors ligne),
  /// il suffit de l'oublier. Sinon c'est le serveur qui annule : un like qui a donné un match n'est pas annulable.
  Future<void> rewind() async {
    if (state.busy) return;
    state = state.copyWith(busy: true);
    try {
      final last = _last;
      await last
          ?.send; // un envoi en cours doit se terminer avant de pouvoir être annulé
      if (last != null &&
          last.decision != SwipeDecision.superLike &&
          await _outbox.remove(last.item.impressionId)) {
        _restore(last.item);
        _last = null;
        return;
      }
      final item = await _repository.rewind();
      _restore(item);
      _last = null;
      unawaited(_loadEntitlements());
    } on SwipeException catch (error) {
      state = state.copyWith(
          notice: error.isNetwork
              ? 'Il faut du réseau pour revenir en arrière.'
              : error.publicMessage);
      if (error.isEntitlement) unawaited(_loadEntitlements());
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  void _restore(FeedItem item) {
    _shownAt = DateTime.now();
    state = state.copyWith(
      deck: state.deck.withFront(item),
      status: DeckStatus.ready,
      clearMatch: true,
    );
  }

  // --- Boost ----------------------------------------------------------------------------------

  /// Pousse le profil dans les fils des autres pendant quelques minutes (la confirmation est demandée par l'écran).
  Future<void> boost() async {
    final e = state.entitlements;
    final now = DateTime.now();
    if (e.isBoostActive(now)) {
      final minutes = e.boostActiveUntil!.difference(now).inMinutes + 1;
      state = state.copyWith(
          notice: 'Ton boost est déjà actif encore $minutes min.');
      return;
    }
    if (e.boostExhausted) {
      state = state.copyWith(
        notice: e.boostLimit == 0
            ? 'Le boost est réservé aux abonnés.'
            : 'Tu as utilisé tous tes boosts de ce mois.',
      );
      return;
    }
    if (state.busy) return;

    state = state.copyWith(busy: true);
    try {
      final until = await _repository.activateBoost();
      final left = e.boostRemaining;
      state = state.copyWith(
        entitlements: e.copyWith(
            boostActiveUntil: until,
            boostRemaining:
                left == null ? null : (left - 1).clamp(0, left).toInt()),
        notice: 'Boost lancé pour ${e.boostMinutes} minutes.',
      );
    } on SwipeException catch (error) {
      state = state.copyWith(
          notice: error.isNetwork
              ? 'Il faut du réseau pour lancer un boost.'
              : error.publicMessage);
      if (error.isEntitlement || error.code == 'boost_active')
        unawaited(_loadEntitlements());
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  // --- Divers ---------------------------------------------------------------------------------

  void dismissMatch() => state = state.copyWith(clearMatch: true);

  void clearNotice() => state = state.copyWith(clearNotice: true);

  /// Applique de nouveaux filtres : le serveur les garde, le fil repart à neuf.
  Future<void> applyPreferences(FeedPreferences preferences) async {
    try {
      final saved = await _repository.savePreferences(preferences);
      state = state.copyWith(
        preferences: saved,
        deck: state.deck.cleared(),
        status: DeckStatus.loading,
        clearError: true,
      );
      await _fetch();
    } on SwipeException catch (error) {
      state = state.copyWith(notice: error.publicMessage);
    }
  }

  /// Bloque le profil courant et passe au suivant.
  Future<void> blockCurrent() async {
    final item = state.deck.current;
    if (item == null) return;
    try {
      await _repository.block(item.profile.id);
      _advance();
      state = state.copyWith(
          notice: '${item.profile.firstName} ne te sera plus proposé.');
    } on SwipeException catch (error) {
      state = state.copyWith(notice: error.publicMessage);
    }
  }

  /// Signale le profil courant et passe au suivant.
  Future<void> reportCurrent(ReportReason reason) async {
    final item = state.deck.current;
    if (item == null) return;
    try {
      await _repository.report(item.profile.id, reason);
      _advance();
      state = state.copyWith(notice: 'Merci, ton signalement a été envoyé.');
    } on SwipeException catch (error) {
      state = state.copyWith(notice: error.publicMessage);
    }
  }
}

final swipeControllerProvider =
    NotifierProvider<SwipeController, SwipeState>(SwipeController.new);
