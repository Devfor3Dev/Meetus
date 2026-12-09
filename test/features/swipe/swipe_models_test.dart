import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/swipe/domain/feed_preferences.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';

Map<String, dynamic> profileJson(
        {int id = 7, List<Object?>? media, Object? badge}) =>
    {
      'id': id,
      'first_name': ' Awa ',
      'age': 22,
      'bio': 'Je rigole fort.',
      'filiere': {'id': 'fast-physique', 'name': 'Physique'},
      'interests': [
        {'id': 'foot-barca', 'label': 'Team Barça'},
        {'id': 'x'},
      ],
      'verified': true,
      'is_online': false,
      'last_active_at': null,
      'badge': badge ?? {'kind': 'gold', 'label': 'Abonnement Gold'},
      'media': media ??
          [
            {
              'id': 1,
              'kind': 'video',
              'url': 'https://m/v.mp4',
              'thumbnail_url': 'https://m/t.jpg',
              'duration_ms': 9000
            },
            {
              'id': 2,
              'kind': 'photo',
              'url': 'https://m/p.jpg',
              'thumbnail_url': null,
              'duration_ms': null
            },
          ],
    };

Map<String, dynamic> itemJson(int impression,
        {Map<String, dynamic>? profile, bool superLiked = false}) =>
    {
      'impression_id': impression,
      'super_liked_you': superLiked,
      'profile': profile ?? profileJson(id: impression),
    };

void main() {
  group('profil', () {
    test('lit tous les champs et nettoie les textes', () {
      final p = SwipeProfile.fromJson(profileJson());
      expect(p.firstName, 'Awa');
      expect(p.title, 'Awa, 22');
      expect(p.filiereName, 'Physique');
      expect(p.interests.map((i) => i.label),
          ['Team Barça']); // l'intérêt sans libellé est ignoré
      expect(p.badge?.kind, BadgeKind.gold);
      expect(p.verified, isTrue);
    });

    test('le média de tête est le premier, vidéo avant photo', () {
      final p = SwipeProfile.fromJson(profileJson());
      expect(p.lead.isVideo, isTrue);
      expect(p.lead.posterUrl, 'https://m/t.jpg');
      expect(p.media[1].posterUrl,
          'https://m/p.jpg'); // une photo sert de sa propre vignette
    });

    test('un média abîmé est ignoré, un profil sans média est refusé', () {
      final p = SwipeProfile.fromJson(profileJson(media: [
        {'id': 'x', 'kind': 'video'},
        {'id': 3, 'kind': 'photo', 'url': 'u'},
      ]));
      expect(p.media, hasLength(1));
      expect(() => SwipeProfile.fromJson(profileJson(media: [])),
          throwsFormatException);
      expect(() => SwipeProfile.fromJson({'id': 1}), throwsFormatException);
    });

    test('le titre sans âge ne garde que le prénom', () {
      final json = profileJson()..['age'] = null;
      expect(SwipeProfile.fromJson(json).title, 'Awa');
    });

    test('badge inconnu : pas de badge', () {
      expect(
          SwipeProfile.fromJson(
              profileJson(badge: {'kind': 'diamant', 'label': 'x'})).badge,
          isNull);
      expect(SwipeProfile.fromJson(profileJson(badge: 'texte')).badge, isNull);
    });

    test('lit le statut en ligne et la dernière présence', () {
      final json = profileJson()
        ..['is_online'] = true
        ..['last_active_at'] = '2026-12-08T23:00:00+00:00';
      final profile = SwipeProfile.fromJson(json);
      expect(profile.isOnline, isTrue);
      expect(profile.lastActiveAt,
          DateTime.parse('2026-12-08T23:00:00+00:00').toLocal());
    });
  });

  group('fil', () {
    test('lit les profils et leur identifiant d\'affichage', () {
      final page = FeedPage.fromJson({
        'request_id': 'r1',
        'items': [itemJson(1), itemJson(2, superLiked: true)]
      });
      expect(page.requestId, 'r1');
      expect(page.items.map((i) => i.impressionId), [1, 2]);
      expect(page.items[1].superLikedYou, isTrue);
      expect(page.items[0].superLikedYou, isFalse);
      expect(page.items[0].requestId, 'r1');
    });

    test('un profil illisible ne fait pas disparaître le fil', () {
      final page = FeedPage.fromJson({
        'request_id': 'r',
        'items': [
          itemJson(1),
          {'impression_id': 'x', 'profile': <String, dynamic>{}},
          'pas un objet',
          itemJson(3, profile: profileJson(id: 3, media: [])),
          itemJson(4),
        ],
      });
      expect(page.items.map((i) => i.impressionId), [1, 4]);
    });

    test('une réponse sans liste est une erreur', () {
      expect(
          () => FeedPage.fromJson({'request_id': 'r'}), throwsFormatException);
    });
  });

  group('décisions', () {
    test('valeurs d\'API', () {
      expect(SwipeDecision.like.apiValue, 'like');
      expect(SwipeDecision.pass.apiValue, 'pass');
      expect(SwipeDecision.superLike.apiValue, 'super_like');
      expect(SwipeDecision.fromApi('super_like'), SwipeDecision.superLike);
      expect(SwipeDecision.fromApi('autre'), isNull);
    });
  });

  group('droits d\'usage', () {
    final Map<String, dynamic> json = {
      'plan': 'premium',
      'can_view_likes': true,
      'rewind': {'allowed': true, 'remaining': null},
      'super_likes': {'limit': 5, 'remaining': 2},
      'boost': {
        'limit': 1,
        'remaining': 0,
        'minutes': 30,
        'active_until': '2026-12-05T12:00:00+00:00'
      },
    };

    test('lit les quotas et le boost en cours', () {
      final e = Entitlements.fromJson(json);
      expect(e.plan, 'premium');
      expect(e.canViewLikes, isTrue);
      expect(e.rewindAllowed, isTrue);
      expect(e.superLikesRemaining, 2);
      expect(e.superLikesExhausted, isFalse);
      expect(e.boostExhausted, isTrue);
      expect(e.boostActiveUntil, isNotNull);
    });

    test('illimité : null veut dire jamais épuisé', () {
      const e = Entitlements();
      expect(e.superLikesExhausted, isFalse);
      expect(e.boostExhausted, isFalse);
    });

    test('un quota à zéro est épuisé', () {
      final e = Entitlements.fromJson({
        'super_likes': {'limit': 0, 'remaining': 0}
      });
      expect(e.superLikesExhausted, isTrue);
      expect(e.superLikesLimit, 0);
    });

    test('le boost est actif jusqu\'à sa fin seulement', () {
      final until = DateTime(2026, 12, 5, 12);
      final e = const Entitlements().copyWith(boostActiveUntil: until);
      expect(e.isBoostActive(DateTime(2026, 12, 5, 11, 59)), isTrue);
      expect(e.isBoostActive(DateTime(2026, 12, 5, 12, 1)), isFalse);
      expect(const Entitlements().isBoostActive(DateTime(2026)), isFalse);
    });

    test('une réponse vide donne des valeurs permissives', () {
      final e = Entitlements.fromJson(const {});
      expect(e.rewindAllowed, isTrue);
      expect(e.boostMinutes, 30);
      expect(e.canViewLikes, isFalse);
    });
  });

  group('filtres', () {
    test('comptent ce qui s\'écarte du réglage par défaut', () {
      expect(const FeedPreferences().activeCount, 0);
      expect(const FeedPreferences(ageMin: 20).activeCount, 1);
      expect(
          const FeedPreferences(
              ageMin: 20,
              ageMax: 30,
              onlyVerified: true,
              filieres: {'fast-physique'}).activeCount,
          3);
    });

    test('aller-retour JSON et égalité', () {
      const p = FeedPreferences(
          ageMin: 20, ageMax: 28, onlyVerified: true, filieres: {'b', 'a'});
      final back = FeedPreferences.fromJson(p.toJson());
      expect(back, p);
      expect(p.toJson()['filieres'], ['a', 'b']);
      expect(p.toJson().containsKey('interested_in'),
          isFalse); // le genre n'est pas un filtre
      expect(back.hashCode, p.hashCode);
    });

    test('une réponse vide donne les réglages par défaut', () {
      expect(FeedPreferences.fromJson(const {}), const FeedPreferences());
    });

    test('une clé de genre envoyée par le serveur est ignorée', () {
      expect(
          FeedPreferences.fromJson(const {'interested_in': 'F', 'age_min': 20}),
          const FeedPreferences(ageMin: 20));
    });

    test('chaque motif de signalement a une valeur d\'API', () {
      expect(ReportReason.values.map((r) => r.apiValue).toSet(),
          hasLength(ReportReason.values.length));
    });
  });
}
