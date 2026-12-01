import 'dart:convert';

import 'package:injectable/injectable.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/storage/local_preferences_service.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../domain/profile_draft.dart';

/// Garde le brouillon du profil sur l'appareil. Les réponses ordinaires vont dans les
/// préférences ; la date de naissance, plus sensible, va dans le stockage sécurisé.
@lazySingleton
class ProfileDraftStore {
  const ProfileDraftStore(this._prefs, this._secure);

  final LocalPreferencesService _prefs;
  final SecureStorageService _secure;

  Future<ProfileDraft> load() async {
    return ProfileDraft.fromJson(_prefs.profileDraft, birthDate: await loadBirthDate());
  }

  Future<void> save(ProfileDraft draft) async {
    await _prefs.saveProfileDraft(draft.toJson());
    final birth = draft.birthDate;
    if (birth != null) {
      await _secure.write(key: AppStorageKeys.secureBirthDate, value: birth.toIso8601String());
    }
  }

  Future<DateTime?> loadBirthDate() async {
    final raw = await _secure.read(key: AppStorageKeys.secureBirthDate);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  List<StoredMedia> loadMedia() {
    final raw = _prefs.profileMedia;
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return list.map(StoredMedia.fromMap).whereType<StoredMedia>().toList();
    } on FormatException {
      return const [];
    }
  }

  Future<void> saveMedia(List<StoredMedia> media) {
    return _prefs.saveProfileMedia(jsonEncode(media.map((m) => m.toMap()).toList()));
  }

  /// Le profil est terminé : on efface le brouillon, mais on garde la date de naissance,
  /// dont `AgeSyncService` a besoin pour tenir l'âge à jour.
  Future<void> clearDraft() async {
    await _prefs.clearProfileDraft();
    await _prefs.clearProfileMedia();
  }
}
