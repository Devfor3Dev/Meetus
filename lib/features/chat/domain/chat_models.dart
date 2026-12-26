import 'package:flutter/foundation.dart';

import '../../profile_setup/domain/gender.dart';

enum MessageKind { text, voice, sticker, gif, image }

enum MessageStatus { sending, sent, delivered, read, failed }

@immutable
class ChatPartner {
  const ChatPartner({
    required this.id,
    required this.firstName,
    this.age,
    this.avatarUrl,
    this.isOnline = false,
    this.lastSeenAt,
  });

  final int id;
  final String firstName;
  final int? age;
  final String? avatarUrl;
  final bool isOnline;
  final DateTime? lastSeenAt;

  /// « Pinky 24 », comme sur la carte du swipe.
  String get headline => age == null ? firstName : '$firstName $age';

  ChatPartner copyWith({bool? isOnline, DateTime? lastSeenAt}) => ChatPartner(
        id: id,
        firstName: firstName,
        age: age,
        avatarUrl: avatarUrl,
        isOnline: isOnline ?? this.isOnline,
        lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      );
}

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.fromMe,
    required this.kind,
    required this.createdAt,
    this.text,
    this.mediaUrl,
    this.duration,
    this.status = MessageStatus.sent,
  });

  final String id;
  final String conversationId;
  final bool fromMe;
  final MessageKind kind;
  final DateTime createdAt;
  final String? text;

  /// URL distante, ou chemin local tant que le fichier n'est pas envoyé.
  final String? mediaUrl;
  final Duration? duration;
  final MessageStatus status;

  String get preview => switch (kind) {
        MessageKind.text => text ?? '',
        MessageKind.voice => 'Message vocal',
        MessageKind.sticker => 'Sticker',
        MessageKind.gif => 'GIF',
        MessageKind.image => 'Photo',
      };

  ChatMessage copyWith({MessageStatus? status, String? mediaUrl}) => ChatMessage(
        id: id,
        conversationId: conversationId,
        fromMe: fromMe,
        kind: kind,
        createdAt: createdAt,
        text: text,
        mediaUrl: mediaUrl ?? this.mediaUrl,
        duration: duration,
        status: status ?? this.status,
      );
}

@immutable
class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.partner,
    required this.matchedAt,
    this.lastMessage,
    this.unread = 0,
    this.locked = false,
  });

  /// Une fois le match fait, la fille a 24 h pour écrire. Passé ce délai la conversation disparaît.
  static const Duration firstMessageWindow = Duration(hours: 24);

  final String id;
  final ChatPartner partner;
  final DateTime matchedAt;
  final ChatMessage? lastMessage;
  final int unread;
  final bool locked;

  bool get hasMessages => lastMessage != null;
  DateTime get firstMessageDeadline => matchedAt.add(firstMessageWindow);
  Duration remaining(DateTime now) => firstMessageDeadline.difference(now);
  bool expired(DateTime now) => !hasMessages && remaining(now) <= Duration.zero;

  /// Seule la fille peut ouvrir la conversation. Ensuite, tout le monde écrit.
  bool canWrite(Gender? me, DateTime now) {
    if (hasMessages) return true;
    return me == Gender.female && !expired(now);
  }

  ChatConversation copyWith({ChatMessage? lastMessage, int? unread, bool? locked, ChatPartner? partner}) =>
      ChatConversation(
        id: id,
        partner: partner ?? this.partner,
        matchedAt: matchedAt,
        lastMessage: lastMessage ?? this.lastMessage,
        unread: unread ?? this.unread,
        locked: locked ?? this.locked,
      );
}

/// L'utilisateur connecté, vu par la messagerie.
@immutable
class ChatMe {
  const ChatMe({required this.id, required this.gender});

  final String id;

  /// Inconnu tant que le profil n'est pas chargé : on ne laisse alors personne écrire en premier.
  final Gender? gender;
}

const List<String> _days = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

String _two(int n) => n.toString().padLeft(2, '0');

String clock(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// « en ligne », « vu aujourd’hui à 14:05 », « vu hier à 21:10 »…
String presenceText(ChatPartner partner, DateTime now) {
  if (partner.isOnline) return 'en ligne';
  final seen = partner.lastSeenAt;
  if (seen == null) return '';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(seen.year, seen.month, seen.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return 'vu aujourd’hui à ${clock(seen)}';
  if (diff == 1) return 'vu hier à ${clock(seen)}';
  if (diff < 7) return 'vu ${_days[seen.weekday - 1]} à ${clock(seen)}';
  return 'vu le ${_two(seen.day)}/${_two(seen.month)}/${seen.year}';
}

/// « 23 h 12 min », « 45 min », « moins d’une minute ».
String formatRemaining(Duration d) {
  if (d <= Duration.zero) return 'expiré';
  final hours = d.inHours;
  final minutes = d.inMinutes.remainder(60);
  if (hours > 0) return minutes == 0 ? '$hours h' : '$hours h ${_two(minutes)} min';
  if (d.inMinutes > 0) return '${d.inMinutes} min';
  return 'moins d’une minute';
}

/// Libellé de séparateur de jour.
String dayLabel(DateTime t, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return 'Aujourd’hui';
  if (diff == 1) return 'Hier';
  if (diff < 7) return _days[t.weekday - 1][0].toUpperCase() + _days[t.weekday - 1].substring(1);
  return '${_two(t.day)}/${_two(t.month)}/${t.year}';
}
