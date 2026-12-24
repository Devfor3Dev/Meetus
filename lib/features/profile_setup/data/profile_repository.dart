import 'dart:io';

import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:path/path.dart' as p;
import '../domain/gender.dart';
import '../domain/media_rules.dart';
import '../domain/profile_exception.dart';
import '../domain/verification_document.dart';

/// Fichier accepté par le serveur.
class UploadedMedia {
  const UploadedMedia({required this.id, required this.url});

  final String id;
  final String? url;
}

/// Point de contact avec les endpoints `/me/*` : profil, médias, vérification.
///
/// Le serveur ne reçoit que l'âge, on a pas besoin d'envoyer la date de naissance, et seulement l'identifiant
/// de la filière, jamais la faculté ni les logos.
@lazySingleton
class ProfileRepository {
  const ProfileRepository(this._dio);

  final Dio _dio;

  /// Envoie les champs donnés, les autres restent inchangés (`PATCH /me/profile`).
  Future<void> saveProfile({
    Gender? gender,
    int? age,
    String? filiereId,
    List<String>? interests,
    String? bio,
  }) async {
    final body = <String, Object?>{
      if (gender != null) 'gender': gender.apiValue,
      if (age != null) 'age': age,
      if (filiereId != null) 'filiere': filiereId,
      if (interests != null) 'interests': interests,
      if (bio != null) 'bio': bio,
    };
    if (body.isEmpty) return;
    try {
      await _dio.patch<Map<String, dynamic>>('/me/profile', data: body);
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  /// Envoie une vidéo, une photo ou un document (`POST /me/media` ou `/me/verification`).
  Future<UploadedMedia> upload({
    required MediaKind kind,
    required File file,
    VerificationDocType? docType,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final isDocument = kind == MediaKind.document;
    final form = FormData.fromMap({
      if (isDocument) 'doc_type': (docType ?? VerificationDocType.other).apiValue else 'kind': kind.apiValue,
      'file': await MultipartFile.fromFile(file.path, filename: p.basename(file.path)),
    });
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        isDocument ? '/me/verification' : '/me/media',
        data: form,
        cancelToken: cancelToken,
        options: Options(
          contentType: Headers.multipartFormDataContentType,
          sendTimeout: const Duration(minutes: 3),
          receiveTimeout: const Duration(seconds: 60),
        ),
        onSendProgress: (sent, total) {
          if (total > 0) onProgress?.call(sent / total);
        },
      );
      final id = response.data?['id'];
      if (id is! String) throw ProfileException.generic();
      return UploadedMedia(id: id, url: response.data?['url'] as String?);
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  Future<void> deleteMedia({required MediaKind kind, required String id}) async {
    try {
      final path = kind == MediaKind.document ? '/me/verification/$id' : '/me/media/$id';
      await _dio.delete<void>(path);
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  /// La personne reporte la vérification : le serveur démarre le compte à rebours de
  /// [kVerificationDeadlineDays] jours.
  Future<void> deferVerification() async {
    try {
      await _dio.post<Map<String, dynamic>>('/me/verification/defer');
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  /// Dit au serveur que le parcours est fini. Il refuse (422) s'il manque une réponse
  /// obligatoire. L'état local ne change pas ici : voir `ProfileSetupController.enterApp`.
  Future<void> completeProfile() async {
    try {
      await _dio.post<Map<String, dynamic>>('/me/profile/complete');
    } on DioException catch (error) {
      throw _map(error);
    }
  }

  ProfileException _map(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return ProfileException.network();
      case DioExceptionType.cancel:
        return const ProfileException('Envoi annulé.');
      default:
        break;
    }
    final status = error.response?.statusCode ?? 0;
    final code = _code(error.response?.data);
    if (code == 'file_too_large' || status == 413) {
      return const ProfileException('Fichier trop lourd.');
    }
    if (code == 'unsupported_media' || status == 415) {
      return const ProfileException('Format de fichier refusé.');
    }
    if (code == 'video_too_long') return const ProfileException('Vidéo trop longue.');
    if (code == 'media_limit_reached') {
      return const ProfileException('Tu as atteint le nombre maximum de fichiers.');
    }
    if (code == 'profile_incomplete') {
      return const ProfileException('Il manque des réponses à ton profil. Reviens en arrière.');
    }
    if (status == 401) return const ProfileException('Ta session a expiré. Reconnecte-toi.');
    if (status == 422) return const ProfileException('Certaines informations sont invalides.');
    if (status == 429) return const ProfileException('Trop de tentatives. Réessaie dans un instant.');
    if (status >= 500) return const ProfileException('Le service rencontre un problème. Réessaie.');
    return ProfileException.generic();
  }

  String? _code(Object? data) {
    if (data is Map<String, dynamic>) {
      final error = data['error'];
      if (error is Map<String, dynamic>) return error['code'] as String?;
    }
    return null;
  }
}
