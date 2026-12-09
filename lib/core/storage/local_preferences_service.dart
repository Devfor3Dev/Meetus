import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_assets.dart';

/// Préférences locales non sensibles.
/// Attention, mettez pas de données sensibles, ni de jeton, ni tout autre secret
/// voir [SecureStorageService].
@lazySingleton
class LocalPreferencesService {
  const LocalPreferencesService(this._prefs);

  final SharedPreferences _prefs;

  bool get hasSeenOnboarding => _prefs.getBool(AppStorageKeys.hasSeenOnboarding) ?? false;

  Future<void> setOnboardingSeen() => _prefs.setBool(AppStorageKeys.hasSeenOnboarding, true);

  /// Brouillon du profil en cours de création, en JSON. Il contient l'étape où la
  /// personne s'est arrêtée et ses réponses, pour qu'elle reprenne où elle en était
  /// (la date de naissance, elle, reste dans le stockage sécurisé).
  String? get profileDraft => _prefs.getString(AppStorageKeys.profileDraft);

  Future<void> saveProfileDraft(String json) => _prefs.setString(AppStorageKeys.profileDraft, json);

  Future<void> clearProfileDraft() => _prefs.remove(AppStorageKeys.profileDraft);

  /// Fichiers déjà envoyés pendant la création du profil, en JSON.
  String? get profileMedia => _prefs.getString(AppStorageKeys.profileMedia);

  Future<void> saveProfileMedia(String json) => _prefs.setString(AppStorageKeys.profileMedia, json);

  Future<void> clearProfileMedia() => _prefs.remove(AppStorageKeys.profileMedia);

  /// Dernier âge confirmé par le serveur. Sert à ne renvoyer l'âge que s'il a changé.
  int? get lastSyncedAge => _prefs.getInt(AppStorageKeys.lastSyncedAge);

  Future<void> setLastSyncedAge(int age) => _prefs.setInt(AppStorageKeys.lastSyncedAge, age);

  Future<void> clearLastSyncedAge() => _prefs.remove(AppStorageKeys.lastSyncedAge);

  /// Lecture et écriture d'un texte brut sous une clé, pour les files d'attente hors ligne
  /// (swipes et événements en attente d'envoi).
  String? getRaw(String key) => _prefs.getString(key);

  Future<void> setRaw(String key, String value) => _prefs.setString(key, value);

  Future<void> removeRaw(String key) => _prefs.remove(key);
}

/// Fournit l'instance SharedPreferences au conteneur d'injection. L'attente est
/// faite avant `runApp`, dans `configureDependencies()`.
@module
abstract class PreferencesModule {
  @preResolve
  Future<SharedPreferences> get prefs => SharedPreferences.getInstance();
}
