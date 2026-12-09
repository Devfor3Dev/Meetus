import 'dart:math';

/// Identifiant aléatoire (UUID version 4). Sert d'identifiant d'événement : l'application le crée, le serveur
/// s'en sert pour ignorer un événement renvoyé deux fois.
abstract final class Uuid4 {
  static final Random _random = Random.secure();

  static String generate() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int from, int to) =>
        bytes.sublist(from, to).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }

  const Uuid4._();
}
