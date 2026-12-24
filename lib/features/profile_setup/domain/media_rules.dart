import 'package:path/path.dart' as p;

/// Types de fichiers que la personne envoie pendant la création du profil.
enum MediaKind {
  video('video'),
  photo('photo'),
  document('document');

  const MediaKind(this.apiValue);

  final String apiValue;
}

/// Raison pour laquelle un fichier est refusé.
enum MediaIssue { badFormat, tooHeavy, tooLong, unreadable }

/// Limites des fichiers, côté application. Le serveur applique les mêmes : ce contrôle
/// évite seulement d'envoyer 20 Mo pour apprendre que le format est refusé.
abstract final class MediaRules {
  static const int maxVideos = 5;
  static const int maxPhotos = 5;
  static const int maxDocuments = 2;

  static const int minVideos = 1;
  static const int minPhotos = 1;
  static const int minDocuments = 1;

  static const Duration maxVideoDuration = Duration(seconds: 20);
  static const int maxVideoBytes = 20 * 1024 * 1024;
  static const int maxPhotoBytes = 10 * 1024 * 1024;
  static const int maxDocumentBytes = 10 * 1024 * 1024;

  /// `m4v` et `mov` : ce que filment les iPhone et certains Android, en plus du `mp4`.
  static const Set<String> videoExtensions = {'mp4', 'm4v', 'mov'};
  static const Set<String> photoExtensions = {'jpg', 'jpeg', 'png', 'gif'};
  static const Set<String> documentExtensions = {'jpg', 'jpeg', 'png'};

  static int maxCount(MediaKind kind) => switch (kind) {
        MediaKind.video => maxVideos,
        MediaKind.photo => maxPhotos,
        MediaKind.document => maxDocuments,
      };

  static int minCount(MediaKind kind) => switch (kind) {
        MediaKind.video => minVideos,
        MediaKind.photo => minPhotos,
        MediaKind.document => minDocuments,
      };

  static int maxBytes(MediaKind kind) => switch (kind) {
        MediaKind.video => maxVideoBytes,
        MediaKind.photo => maxPhotoBytes,
        MediaKind.document => maxDocumentBytes,
      };

  static Set<String> extensions(MediaKind kind) => switch (kind) {
        MediaKind.video => videoExtensions,
        MediaKind.photo => photoExtensions,
        MediaKind.document => documentExtensions,
      };

  static String extensionOf(String path) => p.extension(path).replaceFirst('.', '').toLowerCase();

  /// Contrôle un fichier choisi. [duration] ne sert qu'aux vidéos.
  static MediaIssue? validate({
    required MediaKind kind,
    required String path,
    required int bytes,
    Duration? duration,
  }) {
    if (!extensions(kind).contains(extensionOf(path))) return MediaIssue.badFormat;
    if (bytes <= 0) return MediaIssue.unreadable;
    if (bytes > maxBytes(kind)) return MediaIssue.tooHeavy;
    if (kind == MediaKind.video) {
      if (duration == null) return MediaIssue.unreadable;
      if (duration > maxVideoDuration) return MediaIssue.tooLong;
    }
    return null;
  }

  static String messageFor(MediaKind kind, MediaIssue issue) {
    final formats = extensions(kind).map((e) => e.toUpperCase()).join(', ');
    final megabytes = maxBytes(kind) ~/ (1024 * 1024);
    return switch (issue) {
      MediaIssue.badFormat => 'Format refusé. Utilise : $formats.',
      MediaIssue.tooHeavy => 'Fichier trop lourd. $megabytes Mo au maximum.',
      MediaIssue.tooLong => 'Vidéo trop longue. ${maxVideoDuration.inSeconds} secondes au maximum.',
      MediaIssue.unreadable => 'Ce fichier est illisible. Choisis-en un autre.',
    };
  }

  const MediaRules._();
}
