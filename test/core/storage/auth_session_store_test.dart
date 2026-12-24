import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/constants/app_assets.dart';
import 'package:loveline/core/storage/auth_session_store.dart';

import '../../support/test_di.dart';

void main() {
  test('restore ne fait rien sans jeton enregistré', () async {
    final store = AuthSessionStore(InMemorySecureStorage());
    await store.restore();
    expect(store.isAuthenticated.value, isFalse);
    expect(store.accessToken, isNull);
  });

  test('une session ouverte est relue au démarrage suivant, avec ses indicateurs', () async {
    final storage = InMemorySecureStorage();
    await AuthSessionStore(storage).setSession(accessToken: 'jeton', needsIdentity: true);

    final restored = AuthSessionStore(storage);
    await restored.restore();

    expect(restored.isAuthenticated.value, isTrue);
    expect(restored.needsIdentity.value, isTrue);
    expect(restored.needsProfile.value, isTrue);
    expect(restored.accessToken, 'jeton');
  });

  test('markProfileDone est conservé au redémarrage', () async {
    final storage = InMemorySecureStorage();
    final store = AuthSessionStore(storage);
    await store.setSession(accessToken: 'jeton', needsIdentity: false);
    expect(store.needsProfile.value, isTrue);

    await store.markProfileDone();
    expect(store.needsProfile.value, isFalse);

    final restored = AuthSessionStore(storage);
    await restored.restore();
    expect(restored.needsProfile.value, isFalse);
  });

  test('un profil déjà complet à la connexion ne rouvre pas le parcours', () async {
    final store = AuthSessionStore(InMemorySecureStorage());
    await store.setSession(accessToken: 'jeton', needsIdentity: false, needsProfile: false);
    expect(store.needsProfile.value, isFalse);
  });

  test('sans indicateur fiable, le parcours du profil reprend', () async {
    final storage = InMemorySecureStorage()..data[AppStorageKeys.secureAuthToken] = 'jeton';
    final store = AuthSessionStore(storage);
    await store.restore();
    expect(store.needsProfile.value, isTrue);
  });

  test('markIdentityDone est conservé au redémarrage', () async {
    final storage = InMemorySecureStorage();
    final store = AuthSessionStore(storage);
    await store.setSession(accessToken: 'jeton', needsIdentity: true);
    await store.markIdentityDone();

    final restored = AuthSessionStore(storage);
    await restored.restore();
    expect(restored.needsIdentity.value, isFalse);
  });

  test('sans indicateur fiable, l’identité est redemandée', () async {
    final storage = InMemorySecureStorage()..data[AppStorageKeys.secureAuthToken] = 'jeton';
    final store = AuthSessionStore(storage);
    await store.restore();
    expect(store.needsIdentity.value, isTrue);
  });

  test('setSession règle l’identité et le profil avant l’état connecté', () async {
    final store = AuthSessionStore(InMemorySecureStorage());
    final seen = <(bool, bool, bool)>[];
    store.isAuthenticated.addListener(
      () => seen.add((
        store.isAuthenticated.value,
        store.needsIdentity.value,
        store.needsProfile.value,
      )),
    );

    await store.setSession(accessToken: 'jeton', needsIdentity: true);

    expect(seen, [(true, true, true)]);
  });

  test('clear efface le jeton, les indicateurs et le profil', () async {
    final storage = InMemorySecureStorage();
    final store = AuthSessionStore(storage);
    await store.setSession(accessToken: 'jeton', needsIdentity: false);

    await store.clear();

    expect(store.isAuthenticated.value, isFalse);
    expect(store.needsProfile.value, isFalse);
    expect(store.accessToken, isNull);
    expect(storage.data, isEmpty);
  });
}
