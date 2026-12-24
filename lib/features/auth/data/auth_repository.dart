import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/storage/auth_session_store.dart';
import '../../../core/storage/current_user_profile.dart';
import '../domain/auth_exception.dart';
import '../domain/auth_user.dart';
import 'facebook_token_source.dart';
import 'google_id_token_source.dart';

/// Résultat de `POST /auth/check-email`.
///
/// `isVerified` est indispensable : un compte qui existe sans être vérifié doit
/// reprendre la vérification de l'e-mail par code.
class EmailCheckResult {
  const EmailCheckResult({required this.exists, required this.isVerified});

  final bool exists;
  final bool isVerified;
}

/// Point de contact avec les endpoints `/auth/*`.
///
/// Chaque méthode traduit une erreur Dio en [AuthException] avec un message public.
///
/// Connexion et inscription passent toutes les deux par un code à usage unique envoyé
/// par e-mail : `register` ou `loginWithPassword` déclenchent l'envoi, puis `verifyOtp`
/// contrôle le code et ouvre la session.
@lazySingleton
class AuthRepository {
  AuthRepository(this._dio, this._sessionStore, this._google, this._facebook);

  final Dio _dio;
  final AuthSessionStore _sessionStore;
  final GoogleIdTokenSource _google;
  final FacebookTokenSource _facebook;

  Options get _public => Options(extra: const {kRequiresAuthOptionKey: false});

  /// Indique si un compte existe pour cet e-mail et s'il est vérifié.
  Future<EmailCheckResult> checkEmailExists(String email) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/check-email',
        data: {'email': email},
        options: _public,
      );
      return EmailCheckResult(
        exists: response.data?['exists'] as bool? ?? false,
        isVerified: response.data?['is_verified'] as bool? ?? false,
      );
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  /// Crée le compte, non vérifié côté serveur, et envoie le code. On ne connecte PAS
  /// encore l'utilisateur : c'est `verifyOtp` qui ouvre la session.
  Future<void> register({
    required String email,
    required String firstName,
    required String lastName,
    required String password,
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/auth/register',
        data: {
          'email': email,
          'first_name': firstName,
          'last_name': lastName,
          'password': password,
        },
        options: _public,
      );
    } on DioException catch (error) {
      throw _mapError(error, contextRegister: true);
    }
  }

  /// Première moitié de la connexion : contrôle le mot de passe, puis le serveur envoie
  /// un code par e-mail (réponse 202). La session s'ouvre avec [verifyOtp].
  Future<void> loginWithPassword({required String email, required String password}) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'email': email, 'password': password},
        options: _public,
      );
    } on DioException catch (error) {
      throw _mapError(error, contextLogin: true);
    }
  }

  /// Contrôle le code reçu par e-mail et ouvre la session. Sert à l'inscription (le code
  /// confirme aussi l'adresse) comme à la connexion.
  Future<AuthUser> verifyOtp({required String email, required String code}) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/otp/verify',
        data: {'email': email, 'code': code},
        options: _public,
      );
      return await _openFromAuthOut(response.data);
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  /// Bouton « Je n'ai rien reçu ». La réponse du serveur est toujours la même, que le
  /// compte existe ou non.
  Future<void> resendOtp(String email) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/auth/otp/resend',
        data: {'email': email},
        options: _public,
      );
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  Future<AuthUser> signInWithGoogle() async {
    final idToken = await _google.fetchIdToken();
    return _signInWithProvider('/auth/google', {'id_token': idToken});
  }

  Future<AuthUser> signInWithFacebook() async {
    final accessToken = await _facebook.fetchAccessToken();
    return _signInWithProvider('/auth/facebook', {'access_token': accessToken});
  }

  /// Enregistre le prénom et le nom d'un compte créé par Google ou Facebook.
  Future<AuthUser> saveIdentity({required String firstName, required String lastName}) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/auth/me',
        data: {'first_name': firstName, 'last_name': lastName},
      );
      final user = AuthUser.fromJson(response.data ?? const {});
      _sessionStore.setCurrentUser(user.toProfile());
      await _sessionStore.markIdentityDone();
      return user;
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  /// Profil de l'utilisateur connecté, mis en cache.
  Future<CurrentUserProfile?> getCurrentUser() async {
    final cached = _sessionStore.currentUser.value;
    if (cached != null) return cached;
    try {
      final response = await _dio.get<Map<String, dynamic>>('/auth/me');
      final profile = AuthUser.fromJson(response.data ?? const {}).toProfile();
      _sessionStore.setCurrentUser(profile);
      return profile;
    } on DioException {
      return null;
    }
  }

  /// Ferme la session côté serveur, chez Google et Facebook, puis sur l'appareil.
  /// La session locale est effacée même si le serveur est injoignable.
  Future<void> logout() async {
    try {
      await _dio.post<void>('/auth/logout', options: _public);
    } on DioException {
      // Hors ligne : la purge locale suffit pour que l'utilisateur sorte.
    }
    await _google.signOut();
    await _facebook.signOut();
    await _sessionStore.clear();
  }

  Future<AuthUser> _signInWithProvider(String path, Map<String, dynamic> body) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: body, options: _public);
      return await _openFromAuthOut(response.data);
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  /// Réponse `{access_token, user}` : ouvre la session et range le profil.
  Future<AuthUser> _openFromAuthOut(Map<String, dynamic>? data) async {
    final token = data?['access_token'] as String?;
    final userJson = data?['user'];
    if (token == null || token.isEmpty || userJson is! Map<String, dynamic>) {
      throw AuthException.generic();
    }
    final user = AuthUser.fromJson(userJson);
    _sessionStore.setCurrentUser(user.toProfile());
    await _sessionStore.setSession(
      accessToken: token,
      needsIdentity: user.needsIdentity,
      needsProfile: !user.profileComplete,
    );
    return user;
  }

  AuthException _mapError(
    DioException error, {
    bool contextLogin = false,
    bool contextRegister = false,
  }) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return AuthException.network();
      default:
        break;
    }

    final status = error.response?.statusCode ?? 0;
    final code = _errorCode(error.response?.data);

    switch (code) {
      case 'email_domain_not_allowed':
        return const AuthException("Utilise l'adresse e-mail de ton établissement.");
      case 'email_not_verified':
        return const AuthException("Confirme d'abord ton adresse e-mail.");
      case 'account_exists_other_method':
        return const AuthException(
          "Un compte existe déjà avec cette adresse. Connecte-toi avec l'autre méthode.",
        );
      case 'provider_email_missing':
        return const AuthException(
          "Cette connexion n'a pas donné d'adresse e-mail. Choisis un autre moyen.",
        );
      case 'weak_password':
        return const AuthException("Ce mot de passe n'est pas assez solide.");
      case 'invalid_otp':
        return const AuthException("Ce code n'est pas le bon. Vérifie-le et réessaie.");
      case 'otp_expired':
        return const AuthException('Ce code a expiré. Demande-en un nouveau.');
      case 'too_many_otp_attempts':
        return const AuthException('Trop d’essais. Demande un nouveau code.');
    }

    if (status == 401 && contextLogin) {
      return const AuthException('E-mail ou mot de passe incorrect.');
    }
    if (status == 401) {
      return const AuthException("La connexion n'a pas pu être confirmée. Réessaie.");
    }
    if (status == 409 && contextRegister) {
      return const AuthException('Un compte existe déjà avec cet e-mail.');
    }
    if (status == 422) {
      return const AuthException('Certaines informations sont invalides. Vérifie-les et réessaie.');
    }
    if (status == 429) {
      return const AuthException('Trop de tentatives. Réessaie dans quelques minutes.');
    }
    if (status >= 500) {
      return const AuthException('Le service rencontre un problème. Réessaie dans un instant.');
    }
    return AuthException.generic();
  }

  String? _errorCode(Object? data) {
    if (data is Map<String, dynamic>) {
      final error = data['error'];
      if (error is Map<String, dynamic>) return error['code'] as String?;
    }
    return null;
  }
}
