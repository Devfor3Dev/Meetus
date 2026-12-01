import 'package:injectable/injectable.dart';

import '../../../core/storage/auth_session_store.dart';
import '../../../core/storage/local_preferences_service.dart';
import '../domain/birth_date_rules.dart';
import '../domain/profile_exception.dart';
import 'profile_draft_store.dart';
import 'profile_repository.dart';

/// Tient l'âge du serveur à jour.
///
/// La date de naissance reste sur l'appareil. On en déduit l'âge et on l'envoie
/// à chaque fois qu'il change : au retour dans l'application, un anniversaire est donc
/// pris en compte dès l'ouverture suivante, sans appel inutile les autres jours.
@lazySingleton
class AgeSyncService {
  const AgeSyncService(this._drafts, this._prefs, this._repository, this._session);

  final ProfileDraftStore _drafts;
  final LocalPreferencesService _prefs;
  final ProfileRepository _repository;
  final AuthSessionStore _session;

  /// Retourne true si un nouvel âge a été envoyé.
  Future<bool> syncIfNeeded({DateTime? now}) async {
    if (!_session.isAuthenticated.value || _session.needsProfile.value) return false;
    final birth = await _drafts.loadBirthDate();
    if (birth == null) return false;

    final age = BirthDateRules.ageOn(birth, now ?? DateTime.now());
    if (age == _prefs.lastSyncedAge) return false;

    try {
      await _repository.saveProfile(age: age);
      await _prefs.setLastSyncedAge(age);
      return true;
    } on ProfileException {
      // Hors ligne ou serveur indisponible : on réessaiera au prochain retour dans l'app.
      return false;
    }
  }
}
