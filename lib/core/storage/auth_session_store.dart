import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../constants/app_assets.dart';
import 'current_user_profile.dart';
import 'secure_storage_service.dart';

///  l'état de connexion.
///
/// Le jeton d'accès se trouve dans la mémoire  pour que l'intercepteur Dio le lise sans devoir
/// attendre, et il est copié dans [SecureStorageService] comme cela le jeton sera toujours dispo
/// en cas de rédémarrage.
/// pour le Le jeton de renouvellement il  est dans le cookie HttpOnly géré par le cookie jar (voir `dio_client.dart`).
///
/// Deux indicateurs gardent l'utilisateur hors de l'accueil alors qu'il est déjà
/// connecté : [needsIdentity] (prénom et nom pas encore saisis, par exemple après une
/// connexion Google ou Facebook) et [needsProfile] (parcours de création du profil
/// pas terminé : genre, âge, filière, médias, vérification, bienvenue).
@lazySingleton
class AuthSessionStore {
  AuthSessionStore(this._secureStorage);

  final SecureStorageService _secureStorage;

  String? _accessToken;

  final ValueNotifier<bool> isAuthenticated = ValueNotifier<bool>(false);
  final ValueNotifier<bool> needsIdentity = ValueNotifier<bool>(false);
  final ValueNotifier<bool> needsProfile = ValueNotifier<bool>(false);
  final ValueNotifier<CurrentUserProfile?> currentUser = ValueNotifier<CurrentUserProfile?>(null);

  String? get accessToken => _accessToken;

  void setCurrentUser(CurrentUserProfile profile) {
    currentUser.value = profile;
  }

  /// Relit la session au démarrage avant `runApp`.
  Future<void> restore() async {
    final token = await _secureStorage.read(key: AppStorageKeys.secureAuthToken);
    if (token == null || token.isEmpty) return;
    final identityFlag = await _secureStorage.read(key: AppStorageKeys.secureNeedsIdentity);
    final profileFlag = await _secureStorage.read(key: AppStorageKeys.secureNeedsProfile);
    _accessToken = token;
    // Sans indication fiable, on redemande le nom et on reprend le parcours du profil :
    // une session ouverte avant l'existence de ce parcours n'a forcément pas de profil.
    needsIdentity.value = identityFlag != '0';
    needsProfile.value = profileFlag != '0';
    isAuthenticated.value = true;
  }

  /// Ouvre une session après une connexion réussie. Les deux indicateurs sont réglés
  /// avant l'état connecté, pour que le routeur ne voie jamais l'accueil entre deux.
  Future<void> setSession({
    required String accessToken,
    required bool needsIdentity,
    bool needsProfile = true,
  }) async {
    _accessToken = accessToken;
    await _secureStorage.write(key: AppStorageKeys.secureAuthToken, value: accessToken);
    await _secureStorage.write(
      key: AppStorageKeys.secureNeedsIdentity,
      value: needsIdentity ? '1' : '0',
    );
    await _secureStorage.write(
      key: AppStorageKeys.secureNeedsProfile,
      value: needsProfile ? '1' : '0',
    );
    this.needsIdentity.value = needsIdentity;
    this.needsProfile.value = needsProfile;
    isAuthenticated.value = true;
  }

  /// Remplace le jeton d'accès après un renouvellement
  Future<void> setAccessToken(String token) async {
    _accessToken = token;
    await _secureStorage.write(key: AppStorageKeys.secureAuthToken, value: token);
  }

  Future<void> markIdentityDone() async {
    await _secureStorage.write(key: AppStorageKeys.secureNeedsIdentity, value: '0');
    needsIdentity.value = false;
  }

  /// Le parcours du profil est terminé : le routeur peut envoyer vers l'accueil.
  Future<void> markProfileDone() async {
    await _secureStorage.write(key: AppStorageKeys.secureNeedsProfile, value: '0');
    needsProfile.value = false;
  }

  /// déconnexion ou échec définitif du renouvellement.
  Future<void> clear() async {
    _accessToken = null;
    isAuthenticated.value = false;
    needsIdentity.value = false;
    needsProfile.value = false;
    currentUser.value = null;
    await _secureStorage.delete(key: AppStorageKeys.secureAuthToken);
    await _secureStorage.delete(key: AppStorageKeys.secureNeedsIdentity);
    await _secureStorage.delete(key: AppStorageKeys.secureNeedsProfile);
    await _secureStorage.delete(key: AppStorageKeys.secureBirthDate);
  }
}
