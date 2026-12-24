import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../domain/feed_preferences.dart';
import '../domain/swipe_exception.dart';
import '../domain/swipe_models.dart';

/// Résultat de `POST /events/`.
class EventBatchResult {
  const EventBatchResult({required this.accepted, required this.duplicates, required this.rejected});

  final int accepted;
  final int duplicates;
  final int rejected;
}

/// Ce que l'application demande au serveur pour le swipe. Une interface : le fil de démonstration
/// (`--dart-define=FEED_DEMO=true`) et les tests la remplacent.
abstract class SwipeRepository {
  Future<FeedPage> fetchFeed({int size = 10});

  Future<SwipeOutcome> swipe({
    required int impressionId,
    required SwipeDecision decision,
    int? dwellMs,
  });

  Future<FeedPreferences> getPreferences();

  Future<FeedPreferences> savePreferences(FeedPreferences preferences);

  /// Annule le dernier swipe et rend le profil. Refus : `nothing_to_rewind`, `cannot_rewind_match`, `entitlement_required`.
  Future<FeedItem> rewind();

  /// Lance un boost. Retourne la fin du boost. Refus : `boost_active`, `entitlement_required`.
  Future<DateTime> activateBoost();

  Future<Entitlements> getEntitlements();

  Future<void> block(int userId);

  Future<void> report(int userId, ReportReason reason, {String details = ''});

  Future<EventBatchResult> sendEvents(List<Map<String, Object?>> events);
}

@LazySingleton(as: SwipeRepository)
class HttpSwipeRepository implements SwipeRepository {
  const HttpSwipeRepository(this._dio);

  final Dio _dio;

  @override
  Future<FeedPage> fetchFeed({int size = 10}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/feed/', queryParameters: {'size': size});
      return FeedPage.fromJson(response.data ?? const {});
    } on DioException catch (error) {
      throw _map(error);
    } on FormatException {
      throw SwipeException.generic();
    }
  }

  @override
  Future<SwipeOutcome> swipe({
    required int impressionId,
    required SwipeDecision decision,
    int? dwellMs,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>('/feed/swipes/', data: {
        'impression_id': impressionId,
        'decision': decision.apiValue,
        if (dwellMs != null) 'dwell_ms': dwellMs,
      });
      return SwipeOutcome(
        matched: response.data?['matched'] as bool? ?? false,
        matchId: response.data?['match_id'] as int?,
      );
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<FeedPreferences> getPreferences() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/feed/preferences/');
      return FeedPreferences.fromJson(response.data ?? const {});
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<FeedPreferences> savePreferences(FeedPreferences preferences) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>('/feed/preferences/', data: preferences.toJson());
      return FeedPreferences.fromJson(response.data ?? const {});
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<FeedItem> rewind() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>('/feed/rewind/');
      final item = FeedItem.tryParse(response.data?['item']);
      if (item == null) throw SwipeException.generic();
      return item;
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<DateTime> activateBoost() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>('/feed/boost/');
      final until = DateTime.tryParse(response.data?['active_until'] as String? ?? '');
      if (until == null) throw SwipeException.generic();
      return until.toLocal();
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<Entitlements> getEntitlements() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/feed/entitlements/');
      return Entitlements.fromJson(response.data ?? const {});
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> block(int userId) async {
    try {
      await _dio.post<void>('/feed/block/', data: {'user_id': userId});
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> report(int userId, ReportReason reason, {String details = ''}) async {
    try {
      await _dio.post<void>('/feed/report/', data: {
        'user_id': userId,
        'reason': reason.apiValue,
        if (details.isNotEmpty) 'details': details,
      });
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<EventBatchResult> sendEvents(List<Map<String, Object?>> events) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>('/events/', data: {'events': events});
      final rejected = response.data?['rejected'];
      return EventBatchResult(
        accepted: response.data?['accepted'] as int? ?? 0,
        duplicates: response.data?['duplicates'] as int? ?? 0,
        rejected: rejected is List ? rejected.length : 0,
      );
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  SwipeException _map(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return SwipeException.network();
      default:
        break;
    }
    final status = error.response?.statusCode ?? 0;
    final code = _code(error.response?.data);
    if (code == 'already_decided') {
      return const SwipeException('Ce profil a déjà reçu une réponse.', code: 'already_decided');
    }
    if (code == 'impression_not_found') {
      return const SwipeException('Ce profil n’est plus disponible.', code: 'impression_not_found');
    }
    // Refus métier : le serveur a déjà écrit le message pour la personne (« réservé aux abonnés », « plus de super likes »…).
    const business = {
      'entitlement_required',
      'nothing_to_rewind',
      'cannot_rewind_match',
      'boost_active',
      'already_super_liked',
      'profile_unavailable',
    };
    if (code != null && business.contains(code)) {
      return SwipeException(_message(error.response?.data) ?? 'Action impossible.', code: code);
    }
    if (status == 401) return const SwipeException('Ta session a expiré. Reconnecte-toi.');
    if (status == 422) return SwipeException('Demande invalide.', code: code ?? 'validation_error');
    if (status == 429) return const SwipeException('Trop de demandes. Réessaie dans un instant.');
    if (status >= 500) return const SwipeException('Le service rencontre un problème. Réessaie.');
    return SwipeException.generic();
  }

  String? _message(Object? data) {
    if (data is Map<String, dynamic>) {
      final error = data['error'];
      if (error is Map<String, dynamic>) return error['message'] as String?;
    }
    return null;
  }

  String? _code(Object? data) {
    if (data is Map<String, dynamic>) {
      final error = data['error'];
      if (error is Map<String, dynamic>) return error['code'] as String?;
    }
    return null;
  }
}
