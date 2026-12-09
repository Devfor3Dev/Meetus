import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/swipe/application/swipe_controller.dart';
import 'package:loveline/features/swipe/domain/feed_preferences.dart';
import 'package:loveline/features/swipe/domain/swipe_exception.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';

import '../../support/test_di.dart';

FeedPage page(List<int> ids) =>
    FeedPage(requestId: 'req', items: [for (final id in ids) feedItem(id)]);

Future<(ProviderContainer, TestDependencies)> setUpController(
    {List<List<int>> pages = const [
      [1, 2, 3, 4, 5, 6]
    ]}) async {
  final deps = await setUpTestDependencies(seenOnboarding: true);
  deps.swipeRepository.pages.addAll(pages.map(page));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(swipeControllerProvider);
  await pumpEventQueue();
  return (container, deps);
}

SwipeController controllerOf(ProviderContainer c) =>
    c.read(swipeControllerProvider.notifier);
SwipeState stateOf(ProviderContainer c) => c.read(swipeControllerProvider);

void main() {
  group('chargement', () {
    test('charge le premier fil, les filtres et les droits', () async {
      final (container, deps) = await setUpController();
      final state = stateOf(container);
      expect(state.status, DeckStatus.ready);
      expect(state.deck.current?.profile.id, 1);
      expect(deps.swipeRepository.fetchCalls, 1);
      expect(
          deps.tracker.queue.map((e) => e['type']), contains('session_start'));
    });

    test('un fil vide donne l\'état vide', () async {
      final (container, _) = await setUpController(pages: const []);
      expect(stateOf(container).status, DeckStatus.empty);
    });

    test(
        'une erreur réseau au départ donne l\'état erreur, puis réessayer fonctionne',
        () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.fetchError = SwipeException.network();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(swipeControllerProvider);
      await pumpEventQueue();
      expect(stateOf(container).status, DeckStatus.error);
      expect(stateOf(container).errorMessage,
          SwipeException.network().publicMessage);

      deps.swipeRepository.fetchError = null;
      deps.swipeRepository.pages.add(page([1, 2]));
      await controllerOf(container).reload();
      expect(stateOf(container).status, DeckStatus.ready);
    });

    test('un profil déjà vu renvoyé par le serveur n\'est pas remis', () async {
      final (container, deps) = await setUpController(pages: const [
        [1, 2, 3, 4]
      ]);
      deps.swipeRepository.pages.add(page([1, 2, 5]));
      await controllerOf(container).decide(SwipeDecision.like);
      await pumpEventQueue();
      expect(
          stateOf(container).deck.items.map((i) => i.profile.id), [2, 3, 4, 5]);
    });

    test('charge la suite quand il reste trois profils', () async {
      final (container, deps) = await setUpController(pages: const [
        [1, 2, 3, 4, 5, 6],
        [7, 8, 9]
      ]);
      final controller = controllerOf(container);
      for (var i = 0; i < 3; i++) {
        await controller.decide(SwipeDecision.pass);
      }
      await pumpEventQueue();
      expect(deps.swipeRepository.fetchCalls, 2);
      expect(stateOf(container).deck.remaining, 6);
    });

    test('à la dernière carte, le fil attend la suite puis passe à vide',
        () async {
      final (container, _) = await setUpController(pages: const [
        [1]
      ]);
      await controllerOf(container).decide(SwipeDecision.like);
      await pumpEventQueue();
      expect(stateOf(container).status, DeckStatus.empty);
    });
  });

  group('like et passer', () {
    test(
        'avancent tout de suite et partent au serveur avec leur identifiant d\'affichage',
        () async {
      final (container, deps) = await setUpController();
      final controller = controllerOf(container);

      await controller.decide(SwipeDecision.like);
      expect(stateOf(container).deck.current?.profile.id,
          2); // sans attendre le serveur
      await pumpEventQueue();
      await controller.decide(SwipeDecision.pass);
      await pumpEventQueue();

      expect(deps.swipeRepository.swipes,
          [(10, SwipeDecision.like), (20, SwipeDecision.pass)]);
    });

    test('conserve les profils aimés pour la liste Tes likes', () async {
      final (container, _) = await setUpController();
      await controllerOf(container).decide(SwipeDecision.like);
      await pumpEventQueue();

      expect(stateOf(container).givenLikes.map((profile) => profile.id), [1]);
    });

    test('un match s\'affiche, puis se ferme', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.matchOnLike = true;
      await controllerOf(container).decide(SwipeDecision.like);
      await pumpEventQueue();
      expect(stateOf(container).match?.profile.id, 1);

      controllerOf(container).dismissMatch();
      expect(stateOf(container).match, isNull);
    });

    test('un passer ne donne jamais de match', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.matchOnLike = true;
      await controllerOf(container).decide(SwipeDecision.pass);
      await pumpEventQueue();
      expect(stateOf(container).match, isNull);
    });

    test('hors ligne, l\'écran avance et le swipe est gardé pour plus tard',
        () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.swipeError = SwipeException.network();
      await controllerOf(container).decide(SwipeDecision.like);
      await pumpEventQueue();

      expect(stateOf(container).deck.current?.profile.id, 2);
      expect(deps.swipeOutbox.length, 1);
    });

    test('un refus définitif n\'est pas mis en file', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.swipeError =
          const SwipeException('déjà décidé', code: 'already_decided');
      await controllerOf(container).decide(SwipeDecision.like);
      await pumpEventQueue();
      expect(deps.swipeOutbox.length, 0);
    });

    test('sans profil, décider ne fait rien', () async {
      final (container, deps) = await setUpController(pages: const []);
      await controllerOf(container).decide(SwipeDecision.like);
      expect(deps.swipeRepository.swipes, isEmpty);
    });
  });

  group('super like', () {
    test('le serveur accepte d\'abord, la carte part ensuite', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.entitlements =
          const Entitlements(superLikesLimit: 1, superLikesRemaining: 1);
      final controller = controllerOf(container);
      await controller.reload();

      expect(await controller.trySuperLike(), isTrue);
      expect(stateOf(container).deck.current?.profile.id,
          1); // la carte n'a pas bougé
      expect(deps.swipeRepository.swipes, [(10, SwipeDecision.superLike)]);

      await controller.decide(SwipeDecision.superLike);
      expect(stateOf(container).deck.current?.profile.id, 2);
      expect(deps.swipeRepository.swipes,
          hasLength(1)); // pas renvoyé une seconde fois
    });

    test('le compteur de super likes baisse', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.entitlements =
          const Entitlements(superLikesLimit: 5, superLikesRemaining: 3);
      container.invalidate(swipeControllerProvider);
      container.read(swipeControllerProvider);
      deps.swipeRepository.pages.add(page([1, 2, 3, 4]));
      await pumpEventQueue();

      expect(await controllerOf(container).trySuperLike(), isTrue);
      expect(stateOf(container).entitlements.superLikesRemaining, 2);
    });

    test(
        'un super like qui donne un match l\'annonce après le départ de la carte',
        () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.matchOnLike = true;
      final controller = controllerOf(container);
      expect(await controller.trySuperLike(), isTrue);
      expect(stateOf(container).match, isNull);
      await controller.decide(SwipeDecision.superLike);
      expect(stateOf(container).match?.profile.id, 1);
    });

    test('refusé par l\'abonnement : la carte reste et on dit pourquoi',
        () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.swipeError = const SwipeException(
          'Le super like est réservé aux abonnés.',
          code: 'entitlement_required');
      expect(await controllerOf(container).trySuperLike(), isFalse);
      expect(stateOf(container).deck.current?.profile.id, 1);
      expect(
          stateOf(container).notice, 'Le super like est réservé aux abonnés.');
      expect(stateOf(container).busy, isFalse);
    });

    test('quota déjà connu comme épuisé : aucune demande au serveur', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.pages.add(page([1, 2]));
      deps.swipeRepository.entitlements =
          const Entitlements(superLikesLimit: 1, superLikesRemaining: 0);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(swipeControllerProvider);
      await pumpEventQueue();

      expect(await controllerOf(container).trySuperLike(), isFalse);
      expect(deps.swipeRepository.swipes, isEmpty);
      expect(stateOf(container).notice, contains('super likes du jour'));
    });

    test('quota à zéro : réservé aux abonnés', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.pages.add(page([1]));
      deps.swipeRepository.entitlements =
          const Entitlements(superLikesLimit: 0, superLikesRemaining: 0);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(swipeControllerProvider);
      await pumpEventQueue();

      await controllerOf(container).trySuperLike();
      expect(stateOf(container).notice, contains('réservé aux abonnés'));
    });

    test(
        'hors ligne, un super like est refusé : le quota ne peut pas être vérifié',
        () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.swipeError = SwipeException.network();
      expect(await controllerOf(container).trySuperLike(), isFalse);
      expect(stateOf(container).notice, contains('réseau'));
      expect(deps.swipeOutbox.length, 0);
    });
  });

  group('retour', () {
    test('annule un swipe pas encore parti sans déranger le serveur', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.swipeError = SwipeException.network();
      final controller = controllerOf(container);
      await controller.decide(SwipeDecision.like);
      await pumpEventQueue();
      expect(deps.swipeOutbox.length, 1);

      await controller.rewind();

      expect(stateOf(container).deck.current?.profile.id, 1);
      expect(deps.swipeOutbox.length, 0);
      expect(deps.swipeRepository.rewindCalls, 0);
    });

    test('annule un swipe déjà reçu en passant par le serveur', () async {
      final (container, deps) = await setUpController();
      final controller = controllerOf(container);
      await controller.decide(SwipeDecision.like);
      await pumpEventQueue();
      deps.swipeRepository.rewindResult = feedItem(1);

      await controller.rewind();

      expect(deps.swipeRepository.rewindCalls, 1);
      expect(stateOf(container).deck.current?.profile.id, 1);
      expect(stateOf(container).deck.items.first.profile.id, 1);
    });

    test('annule un super like : toujours côté serveur, qui rend le quota',
        () async {
      final (container, deps) = await setUpController();
      final controller = controllerOf(container);
      await controller.trySuperLike();
      await controller.decide(SwipeDecision.superLike);
      deps.swipeRepository.rewindResult = feedItem(1);

      await controller.rewind();

      expect(deps.swipeRepository.rewindCalls, 1);
      expect(stateOf(container).deck.current?.profile.id, 1);
    });

    test('rien à annuler : message et état intact', () async {
      final (container, _) = await setUpController();
      await controllerOf(container).rewind();
      expect(stateOf(container).notice, 'Rien à annuler.');
      expect(stateOf(container).deck.current?.profile.id, 1);
      expect(stateOf(container).busy, isFalse);
    });

    test('un retour refusé par l\'abonnement explique pourquoi', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.rewindError = const SwipeException(
          'Le retour est réservé aux abonnés.',
          code: 'entitlement_required');
      await controllerOf(container).rewind();
      expect(stateOf(container).notice, 'Le retour est réservé aux abonnés.');
    });

    test('un like qui a donné un match ne s\'annule pas', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.rewindError = const SwipeException(
          'Ce like a déjà donné un match.',
          code: 'cannot_rewind_match');
      await controllerOf(container).rewind();
      expect(stateOf(container).notice, contains('match'));
    });
  });

  group('boost', () {
    test('démarre et note la fin du boost', () async {
      final (container, deps) = await setUpController();
      final until = DateTime.now().add(const Duration(minutes: 30));
      deps.swipeRepository.boostResult = until;

      await controllerOf(container).boost();

      expect(stateOf(container).entitlements.boostActiveUntil, until);
      expect(stateOf(container).notice, contains('30 minutes'));
    });

    test('un boost déjà actif n\'est pas relancé', () async {
      final (container, deps) = await setUpController();
      final controller = controllerOf(container);
      await controller.boost();
      await controller.boost();
      expect(deps.swipeRepository.boostCalls, 1);
      expect(stateOf(container).notice, contains('déjà actif'));
    });

    test('un quota épuisé ne demande rien au serveur', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.pages.add(page([1]));
      deps.swipeRepository.entitlements =
          const Entitlements(boostLimit: 1, boostRemaining: 0);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(swipeControllerProvider);
      await pumpEventQueue();

      await controllerOf(container).boost();
      expect(deps.swipeRepository.boostCalls, 0);
      expect(stateOf(container).notice, contains('boosts de ce mois'));
    });

    test('refus du serveur : le message du serveur s\'affiche', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.boostError = const SwipeException(
          'Le boost est réservé aux abonnés.',
          code: 'entitlement_required');
      await controllerOf(container).boost();
      expect(stateOf(container).notice, 'Le boost est réservé aux abonnés.');
      expect(stateOf(container).entitlements.boostActiveUntil, isNull);
    });

    test('hors ligne', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.boostError = SwipeException.network();
      await controllerOf(container).boost();
      expect(stateOf(container).notice, contains('réseau'));
    });
  });

  group('filtres, blocage, signalement', () {
    test('de nouveaux filtres sont enregistrés et le fil repart à neuf',
        () async {
      final (container, deps) = await setUpController(pages: const [
        [1, 2, 3, 4],
        [5, 6]
      ]);
      const filters = FeedPreferences(ageMin: 20, onlyVerified: true);

      await controllerOf(container).applyPreferences(filters);

      expect(deps.swipeRepository.preferences, filters);
      expect(stateOf(container).preferences, filters);
      expect(stateOf(container).status, DeckStatus.ready);
      expect(
          stateOf(container).deck.items.map((i) => i.profile.id), contains(5));
    });

    test('un échec d\'enregistrement garde le fil actuel', () async {
      final (container, deps) = await setUpController();
      deps.swipeRepository.preferencesError = SwipeException.network();
      await controllerOf(container)
          .applyPreferences(const FeedPreferences(ageMin: 25));
      expect(stateOf(container).deck.current?.profile.id, 1);
      expect(stateOf(container).notice, isNotNull);
    });

    test('bloquer passe au profil suivant', () async {
      final (container, deps) = await setUpController();
      await controllerOf(container).blockCurrent();
      expect(deps.swipeRepository.blocked, [1]);
      expect(stateOf(container).deck.current?.profile.id, 2);
      expect(stateOf(container).notice, contains('Awa1'));
    });

    test('signaler passe au profil suivant', () async {
      final (container, deps) = await setUpController();
      await controllerOf(container).reportCurrent(ReportReason.fake);
      expect(deps.swipeRepository.reported, [(1, ReportReason.fake)]);
      expect(stateOf(container).deck.current?.profile.id, 2);
    });
  });

  test('track note un signal lié au profil', () async {
    final (container, deps) = await setUpController();
    controllerOf(container).track(
        'video_pause', stateOf(container).deck.current!,
        payload: {'media_id': 100, 'position_ms': 2000});
    final event = deps.tracker.queue.last;
    expect(event['type'], 'video_pause');
    expect(event['subject_id'], 1);
    expect(event['request_id'], 'req');
  });
}
