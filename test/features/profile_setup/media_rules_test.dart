import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/profile_setup/domain/media_rules.dart';

void main() {
  const mo = 1024 * 1024;

  group('vidéos', () {
    MediaIssue? check(String path, {int bytes = 5 * mo, Duration? duration = const Duration(seconds: 10)}) {
      return MediaRules.validate(kind: MediaKind.video, path: path, bytes: bytes, duration: duration);
    }

    test('accepte mp4, mov et m4v, quelle que soit la casse', () {
      expect(check('/a/clip.mp4'), isNull);
      expect(check('/a/clip.MOV'), isNull);
      expect(check('/a/clip.m4v'), isNull);
    });

    test('refuse un autre format, dont le son seul m4a', () {
      expect(check('/a/clip.avi'), MediaIssue.badFormat);
      expect(check('/a/audio.m4a'), MediaIssue.badFormat);
      expect(check('/a/sans-extension'), MediaIssue.badFormat);
    });

    test('20 Mo passent, un octet de plus non', () {
      expect(check('/a/clip.mp4', bytes: 20 * mo), isNull);
      expect(check('/a/clip.mp4', bytes: 20 * mo + 1), MediaIssue.tooHeavy);
    });

    test('20 secondes passent, une milliseconde de plus non', () {
      expect(check('/a/clip.mp4', duration: const Duration(seconds: 20)), isNull);
      expect(
        check('/a/clip.mp4', duration: const Duration(seconds: 20, milliseconds: 1)),
        MediaIssue.tooLong,
      );
    });

    test('une durée illisible est refusée', () {
      expect(check('/a/clip.mp4', duration: null), MediaIssue.unreadable);
    });

    test('un fichier vide est illisible', () {
      expect(check('/a/clip.mp4', bytes: 0), MediaIssue.unreadable);
    });
  });

  group('photos', () {
    MediaIssue? check(String path, {int bytes = 2 * mo}) =>
        MediaRules.validate(kind: MediaKind.photo, path: path, bytes: bytes);

    test('accepte jpg, jpeg, png et gif', () {
      for (final name in ['a.jpg', 'a.JPEG', 'a.png', 'a.gif']) {
        expect(check('/p/$name'), isNull, reason: name);
      }
    });

    test('refuse webp et heic', () {
      expect(check('/p/a.webp'), MediaIssue.badFormat);
      expect(check('/p/a.heic'), MediaIssue.badFormat);
    });

    test('10 Mo passent, un octet de plus non', () {
      expect(check('/p/a.jpg', bytes: 10 * mo), isNull);
      expect(check('/p/a.jpg', bytes: 10 * mo + 1), MediaIssue.tooHeavy);
    });
  });

  group('documents', () {
    test('acceptent jpg et png seulement', () {
      MediaIssue? check(String path) =>
          MediaRules.validate(kind: MediaKind.document, path: path, bytes: mo);
      expect(check('/d/carte.jpg'), isNull);
      expect(check('/d/carte.png'), isNull);
      expect(check('/d/carte.gif'), MediaIssue.badFormat);
    });
  });

  test('les quantités maximales demandées', () {
    expect(MediaRules.maxVideos, 5);
    expect(MediaRules.maxPhotos, 5);
    expect(MediaRules.maxVideoDuration, const Duration(seconds: 20));
  });

  test('chaque refus a un message pour chaque type', () {
    for (final kind in MediaKind.values) {
      for (final issue in MediaIssue.values) {
        expect(MediaRules.messageFor(kind, issue), isNotEmpty);
      }
    }
  });
}
