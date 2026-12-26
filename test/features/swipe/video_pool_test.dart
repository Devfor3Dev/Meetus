import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/swipe/domain/swipe_models.dart';
import 'package:loveline/features/swipe/presentation/widgets/video_pool.dart';

import '../../support/test_di.dart';

SwipeMedia video(int id) => SwipeMedia(id: id, kind: SwipeMediaKind.video, url: 'https://m/$id.mp4');
SwipeMedia photo(int id) => SwipeMedia(id: id, kind: SwipeMediaKind.photo, url: 'https://m/$id.jpg');

void main() {
  late VideoPool pool;

  setUp(() => pool = VideoPool(cache: FakeMediaCache()));
  tearDown(() => pool.dispose());

  test('ne dépasse jamais trois lecteurs, le moins récent part en premier', () {
    final first = pool.playerFor(video(1));
    pool
      ..playerFor(video(2))
      ..playerFor(video(3))
      ..playerFor(video(4));

    expect(pool.length, 3);
    expect(first.disposed, isTrue);
    expect(pool.contains(video(1)), isFalse);
    expect(pool.contains(video(4)), isTrue);
  });

  test('redemander un lecteur le rend le plus récent', () {
    final one = pool.playerFor(video(1));
    pool
      ..playerFor(video(2))
      ..playerFor(video(3))
      ..playerFor(video(1)) // 1 redevient le plus récent : 2 est maintenant le plus ancien
      ..playerFor(video(4));

    expect(one.disposed, isFalse);
    expect(pool.contains(video(2)), isFalse);
  });

  test('la fenêtre garde courante, suivante et précédente, et libère le reste', () {
    final players = [for (var i = 1; i <= 3; i++) pool.playerFor(video(i))];

    pool.window(current: video(2), next: video(3), previous: null);

    expect(players[0].disposed, isTrue); // 1 est sorti de la fenêtre
    expect(players[1].disposed, isFalse);
    expect(players[2].disposed, isFalse);
    expect(pool.length, 2);
  });

  test('la carte courante est épinglée : le plafond ne la libère pas', () {
    final current = pool.playerFor(video(1));
    pool.window(current: video(1), next: video(2), previous: video(3));
    pool
      ..playerFor(video(2))
      ..playerFor(video(3))
      ..playerFor(video(4))
      ..playerFor(video(5));

    expect(current.disposed, isFalse);
    expect(pool.length, 3);
  });

  test('release rend le décodeur, sauf pour la vidéo épinglée', () {
    final lead = pool.playerFor(video(1));
    final other = pool.playerFor(video(2));
    pool.window(current: video(1), next: video(2));

    pool
      ..release(video(1))
      ..release(video(2));

    expect(lead.disposed, isFalse);
    expect(other.disposed, isTrue);
  });

  test('une photo n\'a pas de lecteur : elle compte pour rien dans la fenêtre', () {
    pool.playerFor(video(1));
    pool.window(current: photo(9), next: video(1));

    expect(pool.contains(video(1)), isTrue);
    expect(pool.peek(photo(9)), isNull);
  });

  test('dispose libère tout', () {
    final players = [for (var i = 1; i <= 3; i++) pool.playerFor(video(i))];
    pool.dispose();
    expect(players.every((p) => p.disposed), isTrue);
    expect(pool.length, 0);
  });
}
