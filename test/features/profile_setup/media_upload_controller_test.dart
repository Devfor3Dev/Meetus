import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loveline/features/profile_setup/application/media_upload_controller.dart';
import 'package:loveline/features/profile_setup/domain/media_rules.dart';
import 'package:loveline/features/profile_setup/domain/profile_exception.dart';

import '../../support/test_di.dart';

late Directory _dir;

File _file(String name, {int bytes = 1024}) {
  final file = File('${_dir.path}/$name');
  file.writeAsBytesSync(List<int>.filled(bytes, 1));
  return file;
}

Future<(ProviderContainer, TestDependencies)> _setUp() async {
  final deps = await setUpTestDependencies(seenOnboarding: true);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return (container, deps);
}

MediaUploadController _ctl(ProviderContainer c) => c.read(mediaUploadControllerProvider.notifier);
MediaState _state(ProviderContainer c) => c.read(mediaUploadControllerProvider);

void main() {
  setUp(() => _dir = Directory.systemTemp.createTempSync('loveline_media_test'));
  tearDown(() => _dir.deleteSync(recursive: true));

  group('photos', () {
    test('une photo valide est envoyée et marquée reçue', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.photos = [_file('a.jpg')];

      await _ctl(container).addPhotos();

      expect(_state(container).uploadedCount(MediaKind.photo), 1);
      expect(deps.profileRepository.uploads, [MediaKind.photo]);
      expect(_state(container).isSatisfied(MediaKind.photo), isTrue);
    });

    test('un format refusé n’est pas envoyé et dit pourquoi', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.photos = [_file('a.webp')];

      await _ctl(container).addPhotos();

      expect(_state(container).count(MediaKind.photo), 0);
      expect(_state(container).notice, contains('Format refusé'));
      expect(deps.profileRepository.uploads, isEmpty);
    });

    test('plusieurs photos d’un coup sont toutes envoyées, dans la limite de cinq', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.photos = [for (var i = 0; i < 7; i++) _file('p$i.jpg')];

      await _ctl(container).addPhotos();

      expect(_state(container).count(MediaKind.photo), MediaRules.maxPhotos);
    });

    test('au maximum, un ajout est refusé avec un message', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.photos = [for (var i = 0; i < 5; i++) _file('p$i.jpg')];
      await _ctl(container).addPhotos();

      deps.mediaPicker.photos = [_file('de-trop.jpg')];
      await _ctl(container).takePhoto();

      expect(_state(container).count(MediaKind.photo), 5);
      expect(_state(container).notice, contains('maximum'));
    });
  });

  group('vidéos', () {
    test('une vidéo de 12 secondes est acceptée', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.video = _file('v.mp4');

      await _ctl(container).addVideo(fromCamera: false);

      final item = _state(container).of(MediaKind.video).single;
      expect(item.status, UploadStatus.uploaded);
      expect(item.duration, const Duration(seconds: 12));
    });

    test('une vidéo de plus de 20 secondes est refusée', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker
        ..video = _file('v.mp4')
        ..duration = const Duration(seconds: 25);

      await _ctl(container).addVideo(fromCamera: false);

      expect(_state(container).count(MediaKind.video), 0);
      expect(_state(container).notice, contains('trop longue'));
    });

    test('un fichier audio m4a est refusé', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.video = _file('voix.m4a');

      await _ctl(container).addVideo(fromCamera: false);

      expect(_state(container).count(MediaKind.video), 0);
      expect(_state(container).notice, contains('Format refusé'));
    });

    test('annuler le choix n’ajoute rien', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.video = null;

      await _ctl(container).addVideo(fromCamera: true);

      expect(_state(container).items, isEmpty);
      expect(_state(container).notice, isNull);
    });
  });

  group('échecs et retraits', () {
    test('un échec d’envoi marque le fichier en échec, puis réessayer le fait passer', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.photos = [_file('a.jpg')];
      deps.profileRepository.failure = ProfileException.network();

      await _ctl(container).addPhotos();
      final failed = _state(container).of(MediaKind.photo).single;
      expect(failed.status, UploadStatus.failed);
      expect(_state(container).isSatisfied(MediaKind.photo), isFalse);

      deps.profileRepository.failure = null;
      await _ctl(container).retry(failed.localId);

      expect(_state(container).of(MediaKind.photo).single.status, UploadStatus.uploaded);
    });

    test('retirer un fichier reçu le supprime aussi côté serveur', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.photos = [_file('a.jpg')];
      await _ctl(container).addPhotos();
      final item = _state(container).of(MediaKind.photo).single;

      await _ctl(container).remove(item.localId);

      expect(_state(container).count(MediaKind.photo), 0);
      expect(deps.profileRepository.deletions, [item.serverId]);
    });

    test('les fichiers reçus sont retrouvés après un redémarrage', () async {
      final (container, deps) = await _setUp();
      deps.mediaPicker.photos = [_file('a.jpg')];
      await _ctl(container).addPhotos();

      final second = ProviderContainer();
      addTearDown(second.dispose);

      expect(second.read(mediaUploadControllerProvider).uploadedCount(MediaKind.photo), 1);
    });
  });

  test('il faut au moins une vidéo et une photo', () async {
    final (container, _) = await _setUp();
    expect(_state(container).isSatisfied(MediaKind.video), isFalse);
    expect(_state(container).isSatisfied(MediaKind.photo), isFalse);
  });
}
