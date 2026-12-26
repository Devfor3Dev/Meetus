import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/storage/auth_session_store.dart';
import '../support/test_di.dart' show InMemorySecureStorage;

void main() {
  test('Chaos Session Desync — Graceful Auth Expiration Handling', () async {
    final store = AuthSessionStore(InMemorySecureStorage());

    await store.setAccessToken('valid_access_token');
    expect(store.accessToken, equals('valid_access_token'));

    await store.clear();

    expect(store.accessToken, isNull);
    expect(store.isAuthenticated, isFalse);
  });
}
