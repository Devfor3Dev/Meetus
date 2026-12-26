import 'package:local_auth/local_auth.dart';

/// Déverrouille une discussion verrouillée : empreinte, visage ou code du téléphone.
class ChatLockService {
  final LocalAuthentication _auth = LocalAuthentication();

  Future<bool> unlock() async {
    try {
      return await _auth.authenticate(localizedReason: 'Déverrouille cette discussion');
    } catch (_) {
      return false;
    }
  }
}
