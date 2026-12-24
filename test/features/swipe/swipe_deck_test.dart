import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/swipe/domain/swipe_deck.dart';

import '../../support/test_di.dart';

SwipeDeck deckOf(List<int> ids) => const SwipeDeck().withMore(ids.map(feedItem));

void main() {
  test('une pile vide n\'a pas de profil courant', () {
    const deck = SwipeDeck();
    expect(deck.current, isNull);
    expect(deck.next, isNull);
    expect(deck.isEmpty, isTrue);
    expect(deck.needsMore, isTrue);
  });

  test('withMore garde l\'ordre et écarte les doublons', () {
    final deck = deckOf([1, 2, 3]).withMore([feedItem(2), feedItem(4)]);
    expect(deck.items.map((i) => i.profile.id), [1, 2, 3, 4]);
    expect(deck.remaining, 4);
  });

  test('withMore ne change rien si tout est déjà connu', () {
    final deck = deckOf([1, 2]);
    expect(identical(deck.withMore([feedItem(1)]), deck), isTrue);
  });

  test('avancer retire le profil consommé mais le garde en mémoire', () {
    var deck = deckOf([1, 2, 3]);
    deck = deck.advance();
    expect(deck.current?.profile.id, 2);
    expect(deck.items, hasLength(2));
    // le profil 1 a été vu : le serveur qui le renverrait ne le fait pas revenir
    deck = deck.withMore([feedItem(1), feedItem(5)]);
    expect(deck.items.map((i) => i.profile.id), [2, 3, 5]);
  });

  test('avancer sur une pile vide ne plante pas', () {
    expect(const SwipeDeck().advance().isEmpty, isTrue);
  });

  test('needsMore dès qu\'il reste trois profils ou moins', () {
    expect(deckOf([1, 2, 3, 4]).needsMore, isFalse);
    expect(deckOf([1, 2, 3]).needsMore, isTrue);
  });

  test('upcoming rend les suivants sans le courant', () {
    final deck = deckOf([1, 2, 3, 4, 5]);
    expect(deck.upcoming(3).map((i) => i.profile.id), [2, 3, 4]);
    expect(deck.upcoming(10).map((i) => i.profile.id), [2, 3, 4, 5]);
    expect(deckOf([1]).upcoming(3), isEmpty);
  });

  test('withFront remet un profil en tête sans le doubler', () {
    var deck = deckOf([1, 2, 3]).advance(); // 1 est consommé
    deck = deck.withFront(feedItem(1));
    expect(deck.items.map((i) => i.profile.id), [1, 2, 3]);
    expect(deck.current?.profile.id, 1);
    // et si le profil était déjà dans la pile, il n'y est qu'une fois
    deck = deck.withFront(feedItem(3));
    expect(deck.items.map((i) => i.profile.id), [3, 1, 2]);
  });

  test('cleared oublie les profils chargés mais pas encore regardés', () {
    var deck = deckOf([1, 2, 3]).advance(); // 1 vu, 2 et 3 chargés
    deck = deck.cleared();
    expect(deck.isEmpty, isTrue);
    final again = deck.withMore([feedItem(1), feedItem(2), feedItem(3)]);
    expect(again.items.map((i) => i.profile.id), [2, 3]); // 1 reste exclu, 2 et 3 peuvent revenir
  });

  test('cleared(forgetSeen) repart de zéro', () {
    final deck = deckOf([1, 2]).advance().cleared(forgetSeen: true);
    expect(deck.withMore([feedItem(1)]).items, hasLength(1));
  });
}
