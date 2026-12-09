import 'dart:async';

import '../domain/feed_preferences.dart';
import '../domain/swipe_exception.dart';
import '../domain/swipe_models.dart';
import 'swipe_repository.dart';

/// Fil de démonstration : des profils fictifs, sans serveur. Activé avec `--dart-define=FEED_DEMO=true`, il
/// sert à voir et régler l'interface tant que l'API du fil n'est pas branchée. Aucun média réel : chaque carte
/// affiche un dégradé avec les initiales (c'est aussi ce que voit la personne quand un média ne charge pas).
class DemoSwipeRepository implements SwipeRepository {
  static const List<_Sample> _samples = [
    _Sample('Awa', 22, 'Sciences économiques', 'fdsp-droit-public', 'Je rigole fort et je cuisine pour tout le monde. Cherche quelqu’un qui sait écouter.', BadgeKind.verified, ['Team Barça', 'Amapiano', 'Sauce graine']),
    _Sample('Esi', 21, 'Lettres modernes', 'flesh-lettres-modernes', 'Artiste dans l’âme. Les mercredis, je dessine au lieu de dormir.', BadgeKind.premium, ['Artiste dans l’âme', 'Séries coréennes', 'Pagne et couture sur mesure']),
    _Sample('Adjoa', 24, 'Mathématiques', 'fast-mathematiques', 'Prof de maths particuliers le soir, danseuse le week-end.', BadgeKind.gold, ['Afrobeats', 'Muscu', 'Café du matin']),
    _Sample('Sena', 20, 'Anglais', 'flesh-anglais', 'Toujours en retard mais toujours là. Je parle trop quand je suis à l’aise.', BadgeKind.verified, ['Toujours en retard', 'Stand-up et humour', 'Mèmes']),
    _Sample('Afi', 23, 'Physique', 'fast-physique', 'Je veux comprendre comment tout fonctionne, y compris toi.', null, ['Code et développement', 'Jeux sur mobile', 'Team Real']),
    _Sample('Edem', 25, 'Droit privé', 'fdsp-droit-prive', 'Débats interminables garantis. Je sais perdre, parfois.', BadgeKind.team, ['Débats interminables', 'Politique et débats citoyens', 'Foot de quartier']),
    _Sample('Dela', 22, 'Sciences de gestion', 'faseg-gestion', 'Je vends des sneakers sur WhatsApp et je rêve d’un vrai magasin.', BadgeKind.verified, ['Sneakers', 'Je vends sur WhatsApp', 'Entrepreneuriat']),
    _Sample('Mawuli', 23, 'Histoire', 'flesh-histoire', 'Photographe du dimanche. Je cherche la bonne lumière, et la bonne personne.', null, ['Photographe du dimanche', 'Cinéphile', 'Randonnée dans les monts Kabyè']),
    _Sample('Kossi', 24, 'Chimie', 'fast-chimie', 'Casanier le jour, oiseau de nuit. Je te fais un thé si tu viens.', BadgeKind.premium, ['Oiseau de nuit', 'Casanier', 'Animés']),
    _Sample('Komla', 22, 'Géographie', 'flesh-geographie', 'Moto, route, et un détour par chez ta mère si tu veux.', null, ['Balade à moto', 'Soirées entre amis', 'Alloco et poisson braisé']),
    _Sample('Yawo', 26, 'Sciences politiques', 'fdsp-sciences-politiques', 'Lève-tôt et fier de l’être. Je cours avant que la ville se réveille.', BadgeKind.verified, ['Lève-tôt', 'Course à pied', 'Famille avant tout']),
    _Sample('Ama', 21, 'Linguistique', 'flesh-linguistique', 'Chanter sous la douche, et parfois ailleurs. Romantique en secret.', BadgeKind.gold, ['Romantique en secret', 'Chanter sous la douche', 'Gospel et louange']),
  ];

  int _next = 0;
  int _impression = 1000;
  FeedPreferences _preferences = const FeedPreferences();
  final Map<int, FeedItem> _served = {};
  FeedItem? _last;
  int _superLikesLeft = 1;
  int _boostsLeft = 1;
  DateTime? _boostUntil;

  Future<void> _latency() => Future<void>.delayed(const Duration(milliseconds: 250));

  @override
  Future<FeedPage> fetchFeed({int size = 10}) async {
    await _latency();
    final items = <FeedItem>[];
    while (items.length < size && _next < _samples.length) {
      final s = _samples[_next];
      final id = 500 + _next;
      _next++;
      final item = FeedItem(
        impressionId: _impression++,
        requestId: 'demo',
        superLikedYou: s.name == 'Awa',
        profile: SwipeProfile(
          id: id,
          firstName: s.name,
          age: s.age,
          bio: s.bio,
          filiereName: s.filiere,
          filiereId: s.filiereId,
          interests: [for (final label in s.interests) SwipeInterest(id: label, label: label)],
          verified: s.badge != null,
          badge: s.badge == null ? null : ProfileBadge(kind: s.badge!, label: _label(s.badge!)),
          media: [SwipeMedia(id: id * 10, kind: SwipeMediaKind.photo, url: '')],
        ),
      );
      _served[item.impressionId] = item;
      items.add(item);
    }
    return FeedPage(requestId: 'demo', items: items);
  }

  static String _label(BadgeKind kind) => switch (kind) {
        BadgeKind.team => 'Équipe Loveline',
        BadgeKind.gold => 'Abonnement Gold',
        BadgeKind.premium => 'Abonnement Premium',
        BadgeKind.verified => 'Profil vérifié',
      };

  @override
  Future<SwipeOutcome> swipe({required int impressionId, required SwipeDecision decision, int? dwellMs}) async {
    await _latency();
    if (decision == SwipeDecision.superLike) {
      if (_superLikesLeft <= 0) {
        throw const SwipeException('Tu as utilisé tous tes super likes du jour.', code: 'entitlement_required');
      }
      _superLikesLeft--;
    }
    _last = _served[impressionId];
    // Un like sur un profil sur trois donne un match, pour voir l'écran de match.
    final liked = decision != SwipeDecision.pass;
    final matched = liked && impressionId % 3 == 0;
    return SwipeOutcome(matched: matched, matchId: matched ? impressionId : null);
  }

  @override
  Future<FeedItem> rewind() async {
    await _latency();
    final last = _last;
    if (last == null) throw const SwipeException('Rien à annuler.', code: 'nothing_to_rewind');
    _last = null;
    return last;
  }

  @override
  Future<DateTime> activateBoost() async {
    await _latency();
    final now = DateTime.now();
    if (_boostUntil != null && _boostUntil!.isAfter(now)) {
      throw const SwipeException('Un boost est déjà en cours.', code: 'boost_active');
    }
    if (_boostsLeft <= 0) {
      throw const SwipeException('Tu as utilisé tous tes boosts de ce mois.', code: 'entitlement_required');
    }
    _boostsLeft--;
    return _boostUntil = now.add(const Duration(minutes: 30));
  }

  @override
  Future<Entitlements> getEntitlements() async => Entitlements(
        superLikesLimit: 1,
        superLikesRemaining: _superLikesLeft,
        boostLimit: 1,
        boostRemaining: _boostsLeft,
        boostActiveUntil: _boostUntil,
      );

  @override
  Future<FeedPreferences> getPreferences() async => _preferences;

  @override
  Future<FeedPreferences> savePreferences(FeedPreferences preferences) async {
    await _latency();
    _preferences = preferences;
    return preferences;
  }

  @override
  Future<void> block(int userId) async => _latency();

  @override
  Future<void> report(int userId, ReportReason reason, {String details = ''}) async => _latency();

  @override
  Future<EventBatchResult> sendEvents(List<Map<String, Object?>> events) async =>
      EventBatchResult(accepted: events.length, duplicates: 0, rejected: 0);
}

class _Sample {
  const _Sample(this.name, this.age, this.filiere, this.filiereId, this.bio, this.badge, this.interests);

  final String name;
  final int age;
  final String filiere;
  final String filiereId;
  final String bio;
  final BadgeKind? badge;
  final List<String> interests;
}
