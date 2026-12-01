import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:injectable/injectable.dart';
import 'package:video_player/video_player.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

import '../domain/media_rules.dart';

/// Toute la partie concernant la galeri,  l'appareil photo et la lecture des vidéos.
/// Isolé ici pour que le reste du code puisse être testé avec une doublure.
@lazySingleton
class MediaPicker {
  final ImagePicker _picker = ImagePicker();

  Future<File?> pickVideo({required bool fromCamera}) async {
    final picked = await _picker.pickVideo(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      // Ne limite que l'enregistrement : une vidéo de la galerie est contrôlée ensuite.
      maxDuration: MediaRules.maxVideoDuration,
    );
    return picked == null ? null : File(picked.path);
  }

  /// Galerie : plusieurs photos d'un coup, dans la limite des places restantes.
  Future<List<File>> pickPhotos({required int limit}) async {
    if (limit <= 0) return const [];
    if (limit == 1) {
      final single = await _picker.pickImage(source: ImageSource.gallery);
      return single == null ? const [] : [File(single.path)];
    }
    final picked = await _picker.pickMultiImage(limit: limit);
    return picked.map((x) => File(x.path)).toList();
  }

  Future<File?> takePhoto() async {
    final picked = await _picker.pickImage(source: ImageSource.camera);
    return picked == null ? null : File(picked.path);
  }

  /// Durée d'une vidéo, après l'avoir lue, on la libère tout de suite: un décodeur vidéo coûte cher
  /// sur un petit téléphone, donc on préfère éviter d'en garder plusieurs ouverts
  Future<Duration?> videoDuration(File file) async {
    final controller = VideoPlayerController.file(file);
    try {
      await controller.initialize();
      return controller.value.duration;
    } catch (error) {
      debugPrint('Durée de vidéo illisible : $error');
      return null;
    } finally {
      await controller.dispose();
    }
  }

  /// Vignette JPEG de la première image d'une vidéo, ou null si elle échoue.
  Future<String?> videoThumbnail(File file) async {
    try {
      return await VideoThumbnail.thumbnailFile(
        video: file.path,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 360,
        quality: 75,
      );
    } catch (error) {
      debugPrint('Vignette impossible : $error');
      return null;
    }
  }
}
