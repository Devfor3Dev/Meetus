import '../../swipe/domain/feed_preferences.dart' show ReportReason;
import 'call_models.dart';
import 'chat_models.dart';

/// Erreur renvoyée par l'API de messagerie : `girl_must_start`, `conversation_expired`, `call_not_allowed`…
class ChatException implements Exception {
  const ChatException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'ChatException($code): $message';
}

class PartnerPresence {
  const PartnerPresence({required this.partnerId, required this.online, this.lastActiveAt});

  /// Identifiant public du profil (le même que dans le fil de swipe).
  final int partnerId;
  final bool online;
  final DateTime? lastActiveAt;
}

/// Ce que l'écran de messagerie demande au serveur. L'implémentation réelle est `HttpChatRepository`
/// (sandbox FastAPI aujourd'hui, Django ensuite : mêmes routes).
abstract class ChatRepository {
  Future<List<ChatConversation>> conversations();

  /// Émet la liste courante, puis chaque changement (envoi, statut, réception).
  Stream<List<ChatMessage>> watchMessages(String conversationId);

  Stream<bool> watchPartnerTyping(String conversationId);

  /// Tout message reçu, quelle que soit la conversation (sons, bannière, badge).
  Stream<ChatMessage> get incoming;

  Stream<PartnerPresence> get presence;

  Stream<CallEvent> get callEvents;

  Future<void> send(ChatMessage message);
  Future<void> markRead(String conversationId);
  Future<void> setTyping(String conversationId, bool typing);
  Future<void> clear(String conversationId);
  Future<void> block(String conversationId);
  Future<void> report(String conversationId, ReportReason reason);
  Future<void> setLocked(String conversationId, bool locked);

  Future<CallSession> startCall(String conversationId, CallKind kind);
  Future<CallSession> acceptCall(String callId);
  Future<void> declineCall(String callId);
  Future<void> endCall(String callId);

  /// Ma photo d'inscription (lien signé), pour l'écran du match. Null si je n'en ai pas.
  Future<String?> myAvatarUrl();

  /// Jeton de notification push (FCM) de ce téléphone.
  Future<void> registerDevice(String token, String platform);

  void dispose();
}
