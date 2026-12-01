import 'dart:convert';

import 'gender.dart';
import 'media_rules.dart';
import 'profile_step.dart';
import 'verification_document.dart';

/// Réponses de la personne pendant la création du profil, gardées sur l'appareil pour
/// qu'elle reprenne là où elle s'est arrêtée. La date de naissance est rangée à part,
/// dans le stockage sécurisé : elle n'est pas dans le JSON.
class ProfileDraft {
  const ProfileDraft({
    this.step = ProfileStep.notice,
    this.gender,
    this.birthDate,
    this.filiereId,
    this.interests = const <String>{},
    this.bio = '',
    this.docType,
    this.verificationDeferred = false,
  });

  final ProfileStep step;
  final Gender? gender;
  final DateTime? birthDate;
  final String? filiereId;
  final Set<String> interests;
  final String bio;
  final VerificationDocType? docType;

  /// True quand la personne a choisi de faire la vérification plus tard.
  final bool verificationDeferred;

  ProfileDraft copyWith({
    ProfileStep? step,
    Gender? gender,
    DateTime? birthDate,
    String? filiereId,
    Set<String>? interests,
    String? bio,
    VerificationDocType? docType,
    bool? verificationDeferred,
  }) {
    return ProfileDraft(
      step: step ?? this.step,
      gender: gender ?? this.gender,
      birthDate: birthDate ?? this.birthDate,
      filiereId: filiereId ?? this.filiereId,
      interests: interests ?? this.interests,
      bio: bio ?? this.bio,
      docType: docType ?? this.docType,
      verificationDeferred: verificationDeferred ?? this.verificationDeferred,
    );
  }

  String toJson() => jsonEncode(<String, Object?>{
        'step': step.name,
        'gender': gender?.apiValue,
        'filiere': filiereId,
        'interests': interests.toList(),
        'bio': bio,
        'doc_type': docType?.apiValue,
        'deferred': verificationDeferred,
      });

  /// Relit un brouillon. Un JSON abîmé donne un brouillon vide plutôt qu'un plantage.
  static ProfileDraft fromJson(String? raw, {DateTime? birthDate}) {
    if (raw == null || raw.isEmpty) return ProfileDraft(birthDate: birthDate);
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return ProfileDraft(birthDate: birthDate);
      final stepName = map['step'] as String?;
      final interests = map['interests'];
      return ProfileDraft(
        step: ProfileStep.values.firstWhere(
          (s) => s.name == stepName,
          orElse: () => ProfileStep.notice,
        ),
        gender: Gender.fromApi(map['gender'] as String?),
        birthDate: birthDate,
        filiereId: map['filiere'] as String?,
        interests: interests is List ? interests.whereType<String>().toSet() : <String>{},
        bio: map['bio'] as String? ?? '',
        docType: VerificationDocType.fromApi(map['doc_type'] as String?),
        verificationDeferred: map['deferred'] as bool? ?? false,
      );
    } on FormatException {
      return ProfileDraft(birthDate: birthDate);
    }
  }
}

/// Un fichier déjà envoyé, retenu pour réafficher sa vignette à la reprise.
class StoredMedia {
  const StoredMedia({required this.serverId, required this.kind, required this.path, this.thumbPath});

  final String serverId;
  final MediaKind kind;
  final String path;
  final String? thumbPath;

  Map<String, Object?> toMap() => {
        'id': serverId,
        'kind': kind.apiValue,
        'path': path,
        'thumb': thumbPath,
      };

  static StoredMedia? fromMap(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['id'];
    final path = raw['path'];
    final kindName = raw['kind'];
    if (id is! String || path is! String || kindName is! String) return null;
    for (final kind in MediaKind.values) {
      if (kind.apiValue == kindName) {
        return StoredMedia(
          serverId: id,
          kind: kind,
          path: path,
          thumbPath: raw['thumb'] as String?,
        );
      }
    }
    return null;
  }
}
