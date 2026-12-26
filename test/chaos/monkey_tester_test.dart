import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Monkey Testing Harness : simule un utilisateur frénétique qui interagit
/// à très haute fréquence avec l'UI (tap rapides, glissements chaotiques, retours).
void main() {
  testWidgets('Monkey Testing UI Chaos — Rapid Interaction Stress Test', (tester) async {
    // 1. Construit un widget sous test
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView.builder(
            itemCount: 50,
            itemBuilder: (context, index) => ListTile(
              title: Text('Item $index'),
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    // 2. Simule 30 interactions rapides et aléatoires
    final finder = find.byType(ListTile);
    for (var i = 0; i < 30; i++) {
      if (finder.evaluate().isNotEmpty) {
        await tester.tap(finder.first, warnIfMissed: false);
        await tester.drag(finder.first, const Offset(0, -100), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // Doit se terminer sans Red Screen of Death ni exception de setState post-dispose
    expect(tester.takeException(), isNull);
  });
}
