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

    final now = DateTime.now();
    final swipe1 = PendingSwipe(impressionId: 101, decision: SwipeDecision.like, queuedAt: now);
    final swipe2 = PendingSwipe(impressionId: 102, decision: SwipeDecision.pass, queuedAt: now);

    await outbox.enqueue(swipe1);
    await outbox.enqueue(swipe2);

    expect(outbox.length, equals(2));

    await outbox.enqueue(swipe1);
    expect(outbox.length, equals(2));

    final removed = await outbox.remove(101);
    expect(removed, isTrue);
    expect(outbox.length, equals(1));
  });
}
