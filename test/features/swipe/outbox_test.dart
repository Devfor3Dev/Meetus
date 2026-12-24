import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/constants/app_assets.dart';
import 'package:loveline/features/swipe/domain/outbox.dart';
import 'package:loveline/features/swipe/domain/swipe_exception.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:loveline/features/swipe/domain/uuid4.dart';

import '../../support/test_di.dart';

void main() {
  group('drain', () {
    test('vide la file dans l\'ordre', () async {
      final sent = <int>[];
      final rest = await drain<int>([1, 2, 3], (i) async {
        sent.add(i);
        return true;
      });
      expect(sent, [1, 2, 3]);
      expect(rest, isEmpty);
    });

    test('s\'arrête au premier échec réseau et garde le reste dans l\'ordre', () async {
      final sent = <int>[];
      final rest = await drain<int>([1, 2, 3, 4], (i) async {
        sent.add(i);
        return i != 2;
      });
      expect(sent, [1, 2]); // 3 et 4 ne sont pas essayés
      expect(rest, [2, 3, 4]);
    });

    test('ne modifie pas la liste d\'origine', () async {
      final original = [1, 2];
      await drain<int>(original, (_) async => true);
      expect(original, [1, 2]);
    });
  });

  test('chunks découpe en paquets', () {
    expect(chunks<int>([1, 2, 3, 4, 5], 2), [
      [1, 2],
      [3, 4],
      [5],
    ]);
    expect(chunks<int>([], 3), isEmpty);
    expect(chunks<int>(List.generate(250, (i) => i), 100).map((c) => c.length), [100, 100, 50]);
  });

  group('lecture de file', () {
    test('un contenu abîmé donne une file vide', () {
      expect(decodeQueue<PendingSwipe>('{pas du json', PendingSwipe.fromJson), isEmpty);
      expect(decodeQueue<PendingSwipe>('{"a":1}', PendingSwipe.fromJson), isEmpty);
      expect(decodeQueue<PendingSwipe>(null, PendingSwipe.fromJson), isEmpty);
    });

    test('les éléments invalides sont écartés, les autres gardés', () {
      final raw = jsonEncode([
        PendingSwipe(impressionId: 1, decision: SwipeDecision.like, queuedAt: DateTime.utc(2026, 12, 1)).toJson(),
        {'impression_id': 'x'},
        'texte',
      ]);
      final queue = decodeQueue<PendingSwipe>(raw, PendingSwipe.fromJson);
      expect(queue, hasLength(1));
      expect(queue.first.impressionId, 1);
    });

    test('un swipe en attente survit à l\'écriture', () {
      final swipe = PendingSwipe(impressionId: 5, decision: SwipeDecision.pass, dwellMs: 1200, queuedAt: DateTime.utc(2026, 12, 1, 8));
      final back = PendingSwipe.fromJson(jsonDecode(jsonEncode(swipe.toJson())))!;
      expect((back.impressionId, back.decision, back.dwellMs), (5, SwipeDecision.pass, 1200));
      expect(back.queuedAt, swipe.queuedAt);
    });
  });

  test('Uuid4 respecte le format version 4 et ne se répète pas', () {
    final pattern = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final ids = {for (var i = 0; i < 500; i++) Uuid4.generate()};
    expect(ids, hasLength(500));
    expect(ids.every(pattern.hasMatch), isTrue);
  });

  group('SwipeOutbox', () {
    test('un swipe hors ligne est gardé, puis envoyé au retour du réseau', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      await deps.swipeOutbox.enqueue(PendingSwipe(impressionId: 10, decision: SwipeDecision.like, queuedAt: DateTime.now()));
      await deps.swipeOutbox.enqueue(PendingSwipe(impressionId: 20, decision: SwipeDecision.pass, queuedAt: DateTime.now()));
      expect(deps.swipeOutbox.length, 2);

      final settled = await deps.swipeOutbox.flush(deps.swipeRepository);

      expect(settled, 2);
      expect(deps.swipeRepository.swipes, [(10, SwipeDecision.like), (20, SwipeDecision.pass)]);
      expect(deps.swipeOutbox.length, 0);
      expect(deps.preferences.getRaw(AppStorageKeys.swipeOutbox), isNull);
    });

    test('pas de doublon pour le même affichage', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      final swipe = PendingSwipe(impressionId: 10, decision: SwipeDecision.like, queuedAt: DateTime.now());
      await deps.swipeOutbox.enqueue(swipe);
      await deps.swipeOutbox.enqueue(swipe);
      expect(deps.swipeOutbox.length, 1);
    });

    test('tant que le réseau manque, tout reste en file', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.swipeError = SwipeException.network();
      await deps.swipeOutbox.enqueue(PendingSwipe(impressionId: 10, decision: SwipeDecision.like, queuedAt: DateTime.now()));

      expect(await deps.swipeOutbox.flush(deps.swipeRepository), 0);
      expect(deps.swipeOutbox.length, 1);
    });

    test('un refus définitif du serveur abandonne ce swipe sans bloquer les suivants', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.swipeError = const SwipeException('déjà décidé', code: 'already_decided');
      await deps.swipeOutbox.enqueue(PendingSwipe(impressionId: 10, decision: SwipeDecision.like, queuedAt: DateTime.now()));

      expect(await deps.swipeOutbox.flush(deps.swipeRepository), 1);
      expect(deps.swipeOutbox.length, 0);
    });

    test('remove retire un swipe pas encore parti, et seulement lui', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      await deps.swipeOutbox.enqueue(PendingSwipe(impressionId: 10, decision: SwipeDecision.like, queuedAt: DateTime.now()));
      expect(await deps.swipeOutbox.remove(99), isFalse);
      expect(await deps.swipeOutbox.remove(10), isTrue);
      expect(deps.swipeOutbox.length, 0);
    });
  });

  group('EventTracker', () {
    test('note un événement complet avec un identifiant unique', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.tracker.record('video_play', requestId: 'r', subjectId: 7, payload: {'media_id': 3, 'position_ms': 0}, now: DateTime.utc(2026, 12, 5, 8));
      deps.tracker.record('session_start');

      final queue = deps.tracker.queue;
      expect(queue, hasLength(2));
      expect(queue[0]['type'], 'video_play');
      expect(queue[0]['occurred_at'], '2026-12-05T08:00:00.000Z');
      expect(queue[0]['subject_id'], 7);
      expect(queue[1].containsKey('payload'), isFalse);
      expect(queue[0]['event_id'], isNot(queue[1]['event_id']));
    });

    test('flush envoie puis vide la file', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.tracker.record('session_start');
      await deps.tracker.flush();

      expect(deps.swipeRepository.eventBatches, hasLength(1));
      expect(deps.tracker.queue, isEmpty);
    });

    test('sans réseau, les événements restent et seront renvoyés', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.eventsError = SwipeException.network();
      deps.tracker.record('session_start');
      await deps.tracker.flush();
      expect(deps.tracker.queue, hasLength(1));

      deps.swipeRepository.eventsError = null;
      await deps.tracker.flush();
      expect(deps.tracker.queue, isEmpty);
    });

    test('un paquet refusé par le serveur ne bloque pas la file', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.eventsError = const SwipeException('invalide', code: 'validation_error');
      deps.tracker.record('session_start');
      await deps.tracker.flush();
      expect(deps.tracker.queue, isEmpty);
    });

    test('au-delà de 100 événements, l\'envoi se fait par paquets', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.eventsError = SwipeException.network(); // évite l'envoi automatique pendant la saisie
      for (var i = 0; i < 230; i++) {
        deps.tracker.record('session_start');
      }
      await pumpEventQueue(); // laisse finir l'envoi automatique qui a échoué faute de réseau
      deps.swipeRepository.eventsError = null;
      await deps.tracker.flush();

      expect(deps.swipeRepository.eventBatches.map((b) => b.length), [100, 100, 30]);
      expect(deps.tracker.queue, isEmpty);
    });

    test('la file est bornée : les plus anciens sont perdus avant de ralentir l\'écran', () async {
      final deps = await setUpTestDependencies(seenOnboarding: true);
      deps.swipeRepository.eventsError = SwipeException.network();
      for (var i = 0; i < 520; i++) {
        deps.tracker.record('session_start');
      }
      expect(deps.tracker.queue, hasLength(500));
    });
  });
}
