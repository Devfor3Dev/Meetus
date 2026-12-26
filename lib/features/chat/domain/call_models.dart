import 'package:flutter/foundation.dart';

import 'chat_models.dart';

enum CallKind { voice, video }

/// Ce qu'il faut pour rejoindre la salle LiveKit d'un appel.
@immutable
class CallSession {
  const CallSession({
    required this.callId,
    required this.conversationId,
    required this.kind,
    required this.room,
    required this.livekitUrl,
    required this.token,
  });

  final String callId;
  final String conversationId;
  final CallKind kind;
  final String room;
  final String livekitUrl;
  final String token;
}

@immutable
class IncomingCall {
  const IncomingCall({
    required this.id,
    required this.conversationId,
    required this.kind,
    required this.caller,
  });

  final String id;
  final String conversationId;
  final CallKind kind;
  final ChatPartner caller;
}

/// Évènements d'appel venus du serveur par le WebSocket.
sealed class CallEvent {
  const CallEvent();
}

class CallInvite extends CallEvent {
  const CallInvite(this.call);

  final IncomingCall call;
}

class CallAccepted extends CallEvent {
  const CallAccepted(this.callId);

  final String callId;
}

class CallDeclined extends CallEvent {
  const CallDeclined(this.callId);

  final String callId;
}

class CallEnded extends CallEvent {
  const CallEnded(this.callId);

  final String callId;
}
