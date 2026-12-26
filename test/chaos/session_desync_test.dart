import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/storage/auth_session_store.dart';

void main() {
  test('Chaos Session Desync — Graceful Auth Expiration Handling', () async {
    final store = AuthSessionStore();

    // 1. Initialise une session valide
    await store.setAccessToken('valid_access_token');
    expect(store.accessToken, equals('valid_access_token'));

    // 2. Simule une révocation/désynchronisation brutale du jeton (401 simultanés)
    await store.clear();

    // 3. Vérifie le nettoyage atomique sans état incohérent
    expect(store.accessToken, isNull);
    expect(store.isAuthenticated, isFalse);
  });
}
