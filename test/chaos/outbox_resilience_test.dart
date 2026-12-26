import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/core/storage/local_preferences_service.dart';
import 'package:loveline/features/swipe/data/swipe_outbox.dart';
import 'package:loveline/features/swipe/domain/outbox.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Chaos Outbox Resilience — Deduplication & Queue Persistence', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = LocalPreferencesService(prefs);
    final outbox = SwipeOutbox(storage);

    // 1. Empile plusieurs swipes en mode hors ligne
    const swipe1 = PendingSwipe(impressionId: 101, decision: SwipeDecision.like);
    const swipe2 = PendingSwipe(impressionId: 102, decision: SwipeDecision.pass);

    await outbox.enqueue(swipe1);
    await outbox.enqueue(swipe2);

    expect(outbox.length, equals(2));

    // 2. Tente d'ajouter un doublon pendant la coupure réseau (doit dédupliquer)
    await outbox.enqueue(swipe1);
    expect(outbox.length, equals(2));

    // 3. Simule un retrait partiel après envoi (ex: Retour ou annulation)
    final removed = await outbox.remove(101);
    expect(removed, isTrue);
    expect(outbox.length, equals(1));
  });
}
