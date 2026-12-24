import 'package:flutter/foundation.dart';

/// Type de badge affiché à côté du nom. Décidé par le serveur, jamais par l'application.
enum BadgeKind {
  team,
  gold,
  premium,
  verified;

  static BadgeKind? fromApi(String? value) {
    for (final kind in BadgeKind.values) {
      if (kind.name == value) return kind;
    }
    return null;
  }
}

@immutable
class ProfileBadge {
  const ProfileBadge({required this.kind, required this.label});

  final BadgeKind kind;

  /// Texte lu par les lecteurs d'écran : la couleur n'est jamais le seul indice.
  final String label;

  static ProfileBadge? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final kind = BadgeKind.fromApi(json['kind'] as String?);
    if (kind == null) return null;
    return ProfileBadge(kind: kind, label: json['label'] as String? ?? '');
  }
}

enum SwipeMediaKind {
  video,
  photo;

  static SwipeMediaKind? fromApi(String? value) {
    for (final kind in SwipeMediaKind.values) {
      if (kind.name == value) return kind;
    }
    return null;
  }
}

@immutable
class SwipeMedia {
  const SwipeMedia({
    required this.id,
    required this.kind,
    required this.url,
    this.thumbnailUrl,
    this.durationMs,
  });

  final int id;
  final SwipeMediaKind kind;
  final String url;
  final String? thumbnailUrl;
  final int? durationMs;

  bool get isVideo => kind == SwipeMediaKind.video;

  /// Image à montrer pendant le chargement ou à la place d'une vidéo : la vignette, ou la photo elle-même.
  String? get posterUrl => thumbnailUrl ?? (isVideo ? null : url);

  static SwipeMedia fromJson(Map<String, dynamic> json) {
    final kind = SwipeMediaKind.fromApi(json['kind'] as String?);
    final id = json['id'];
    if (kind == null || id is! int)
      throw const FormatException('média invalide');
    return SwipeMedia(
      id: id,
      kind: kind,
      url: json['url'] as String? ?? '',
      thumbnailUrl: json['thumbnail_url'] as String?,
      durationMs: json['duration_ms'] as int?,
    );
  }
}

@immutable
class SwipeInterest {
  const SwipeInterest({required this.id, required this.label});

  final String id;
  final String label;
}

@immutable
class SwipeProfile {
  const SwipeProfile({
    required this.id,
    required this.firstName,
    required this.age,
    required this.bio,
    required this.media,
    this.filiereName,
    this.filiereId,
    this.interests = const [],
    this.verified = false,
    this.badge,
    this.isOnline = false,
    this.lastActiveAt,
  });

  final int id;
  final String firstName;
  final int? age;
  final String bio;
  final String? filiereName;
  final String? filiereId;
  final List<SwipeInterest> interests;
  final bool verified;
  final ProfileBadge? badge;
  final bool isOnline;
  final DateTime? lastActiveAt;

  /// Dans l'ordre où l'application doit les montrer : le serveur place en premier le média de cette
  /// apparition, les vidéos avant les photos.
  final List<SwipeMedia> media;

  SwipeMedia get lead => media.first;

  /// Nom et âge, par exemple « Awa, 22 ».
  String get title => age == null ? firstName : '$firstName, $age';

  static SwipeProfile fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final rawMedia = json['media'];
    if (id is! int || rawMedia is! List)
      throw const FormatException('profil invalide');
    final media = <SwipeMedia>[];
    for (final item in rawMedia) {
      if (item is! Map<String, dynamic>) continue;
      try {
        media.add(SwipeMedia.fromJson(item));
      } on FormatException {
        // Un média abîmé ne doit pas faire disparaître le profil.
      }
    }
    // Un profil sans aucun média n'a rien à montrer : on le laisse de côté.
    if (media.isEmpty) throw const FormatException('profil sans média');

    final filiere = json['filiere'];
    final interests = json['interests'];
    return SwipeProfile(
      id: id,
      firstName: (json['first_name'] as String? ?? '').trim(),
      age: json['age'] as int?,
      bio: (json['bio'] as String? ?? '').trim(),
      media: media,
      filiereName:
          filiere is Map<String, dynamic> ? filiere['name'] as String? : null,
      filiereId:
          filiere is Map<String, dynamic> ? filiere['id'] as String? : null,
      interests: [
        if (interests is List)
          for (final i in interests)
            if (i is Map<String, dynamic> && i['label'] is String)
              SwipeInterest(id: '${i['id']}', label: i['label'] as String),
      ],
      verified: json['verified'] as bool? ?? false,
      badge: ProfileBadge.fromJson(json['badge']),
      isOnline: json['is_online'] as bool? ?? false,
      lastActiveAt:
          DateTime.tryParse(json['last_active_at'] as String? ?? '')?.toLocal(),
    );
  }
}

/// Un profil proposé, avec l'identifiant de l'affichage à renvoyer au serveur avec le swipe.
@immutable
class FeedItem {
  const FeedItem({
    required this.impressionId,
    required this.profile,
    this.requestId,
    this.superLikedYou = false,
  });

  final int impressionId;
  final SwipeProfile profile;
  final String? requestId;

  /// Cette personne t'a envoyé un super like : le serveur la place en tête du fil.
  final bool superLikedYou;

  /// Lit un profil du fil. Retourne null s'il est illisible ou sans média.
  static FeedItem? tryParse(Object? entry, {String? requestId}) {
    if (entry is! Map<String, dynamic>) return null;
    final impressionId = entry['impression_id'];
    final profile = entry['profile'];
    if (impressionId is! int || profile is! Map<String, dynamic>) return null;
    try {
      return FeedItem(
        impressionId: impressionId,
        profile: SwipeProfile.fromJson(profile),
        requestId: requestId,
        superLikedYou: entry['super_liked_you'] as bool? ?? false,
      );
    } on FormatException {
      return null;
    }
  }
}

@immutable
class FeedPage {
  const FeedPage({required this.requestId, required this.items});

  final String requestId;
  final List<FeedItem> items;

  /// Lit la réponse de `GET /feed/`. Un profil illisible est ignoré, pas le fil entier.
  static FeedPage fromJson(Map<String, dynamic> json) {
    final requestId = json['request_id'] as String? ?? '';
    final raw = json['items'];
    if (raw is! List) throw const FormatException('fil invalide');
    final items = <FeedItem>[
      for (final entry in raw)
        if (FeedItem.tryParse(entry, requestId: requestId)
            case final FeedItem item)
          item,
    ];
    return FeedPage(requestId: requestId, items: items);
  }
}

enum SwipeDecision {
  like('like'),
  pass('pass'),

  /// Un like qui passe en tête du fil de l'autre personne. Limité par abonnement : jamais envoyé hors ligne.
  superLike('super_like');

  const SwipeDecision(this.apiValue);

  final String apiValue;

  static SwipeDecision? fromApi(String? value) {
    for (final decision in SwipeDecision.values) {
      if (decision.apiValue == value) return decision;
    }
    return null;
  }
}

@immutable
class SwipeOutcome {
  const SwipeOutcome({required this.matched, this.matchId});

  final bool matched;
  final int? matchId;
}

/// Ce que l'abonnement permet et ce qu'il reste, tel que le serveur le calcule (`GET /feed/entitlements/`).
/// Une valeur null pour une limite ou un reste veut dire illimité.
@immutable
class Entitlements {
  const Entitlements({
    this.plan = 'medium',
    this.rewindAllowed = true,
    this.rewindRemaining,
    this.superLikesLimit,
    this.superLikesRemaining,
    this.boostLimit,
    this.boostRemaining,
    this.boostMinutes = 30,
    this.boostActiveUntil,
    this.canViewLikes = false,
  });

  /// Avant la première réponse du serveur : tout est permis, c'est le serveur qui tranche.
  static const Entitlements unknown = Entitlements();

  final String plan;
  final bool rewindAllowed;
  final int? rewindRemaining;
  final int? superLikesLimit;
  final int? superLikesRemaining;
  final int? boostLimit;
  final int? boostRemaining;
  final int boostMinutes;
  final DateTime? boostActiveUntil;
  final bool canViewLikes;

  bool get superLikesExhausted =>
      superLikesRemaining != null && superLikesRemaining! <= 0;

  bool get boostExhausted => boostRemaining != null && boostRemaining! <= 0;

  bool isBoostActive(DateTime now) =>
      boostActiveUntil != null && boostActiveUntil!.isAfter(now);

  Entitlements copyWith({
    int? superLikesRemaining,
    DateTime? boostActiveUntil,
    int? boostRemaining,
    bool? rewindAllowed,
  }) {
    return Entitlements(
      plan: plan,
      rewindAllowed: rewindAllowed ?? this.rewindAllowed,
      rewindRemaining: rewindRemaining,
      superLikesLimit: superLikesLimit,
      superLikesRemaining: superLikesRemaining ?? this.superLikesRemaining,
      boostLimit: boostLimit,
      boostRemaining: boostRemaining ?? this.boostRemaining,
      boostMinutes: boostMinutes,
      boostActiveUntil: boostActiveUntil ?? this.boostActiveUntil,
      canViewLikes: canViewLikes,
    );
  }

  static Entitlements fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> section(String key) =>
        json[key] is Map<String, dynamic>
            ? json[key] as Map<String, dynamic>
            : const {};
    final rewind = section('rewind');
    final superLikes = section('super_likes');
    final boost = section('boost');
    return Entitlements(
      plan: json['plan'] as String? ?? 'medium',
      rewindAllowed: rewind['allowed'] as bool? ?? true,
      rewindRemaining: rewind['remaining'] as int?,
      superLikesLimit: superLikes['limit'] as int?,
      superLikesRemaining: superLikes['remaining'] as int?,
      boostLimit: boost['limit'] as int?,
      boostRemaining: boost['remaining'] as int?,
      boostMinutes: boost['minutes'] as int? ?? 30,
      boostActiveUntil:
          DateTime.tryParse(boost['active_until'] as String? ?? '')?.toLocal(),
      canViewLikes: json['can_view_likes'] as bool? ?? false,
    );
  }
}
