import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/injection.dart';
import '../data/media_picker.dart';
import '../data/profile_draft_store.dart';
import '../data/profile_repository.dart';
import '../domain/media_rules.dart';
import '../domain/profile_draft.dart';
import '../domain/profile_exception.dart';
import 'profile_setup_controller.dart';

enum UploadStatus { uploading, uploaded, failed }

/// Un fichier choisi par la personne, du moment où cette personne choisi
/// jusqu'au moment où le serveur l'a reçu
@immutable
class MediaItem {
  const MediaItem({
    required this.localId,
    required this.kind,
    required this.path,
    required this.status,
    this.thumbPath,
    this.progress = 0,
    this.serverId,
    this.error,
    this.duration,
  });

  final String localId;
  final MediaKind kind;
  final String path;
  final String? thumbPath;
  final UploadStatus status;
  final double progress;
  final String? serverId;
  final String? error;
  final Duration? duration;

  MediaItem copyWith({
    UploadStatus? status,
    double? progress,
    String? serverId,
    String? error,
    bool clearError = false,
  }) {
    return MediaItem(
      localId: localId,
      kind: kind,
      path: path,
      thumbPath: thumbPath,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      serverId: serverId ?? this.serverId,
      error: clearError ? null : (error ?? this.error),
      duration: duration,
    );
  }
}

@immutable
class MediaState {
  const MediaState({this.items = const [], this.notice});

  final List<MediaItem> items;

  /// Message passager : fichier refusé, limite atteinte.
  final String? notice;

  List<MediaItem> of(MediaKind kind) => items.where((i) => i.kind == kind).toList();

  int count(MediaKind kind) => items.where((i) => i.kind == kind).length;

  int uploadedCount(MediaKind kind) =>
      items.where((i) => i.kind == kind && i.status == UploadStatus.uploaded).length;

  bool isUploading(MediaKind kind) =>
      items.any((i) => i.kind == kind && i.status == UploadStatus.uploading);

  bool hasFailed(MediaKind kind) =>
      items.any((i) => i.kind == kind && i.status == UploadStatus.failed);

  /// Assez de fichiers reçus par le serveur, et plus aucun en cours ni en échec.
  bool isSatisfied(MediaKind kind) =>
      uploadedCount(kind) >= MediaRules.minCount(kind) &&
      !isUploading(kind) &&
      !hasFailed(kind);

  MediaState copyWith({List<MediaItem>? items, String? notice, bool clearNotice = false}) {
    return MediaState(
      items: items ?? this.items,
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }
}

/// Choisit, contrôle et envoie les vidéos, les photos et les documents. L'envoi commence
/// dès le choix, un fichier à la fois par vignette, avec sa progression :
class MediaUploadController extends Notifier<MediaState> {
  MediaPicker get _picker => getIt<MediaPicker>();
  ProfileRepository get _repository => getIt<ProfileRepository>();
  ProfileDraftStore get _store => getIt<ProfileDraftStore>();

  final Map<String, CancelToken> _cancelTokens = {};
  int _counter = 0;

  @override
  MediaState build() {
    ref.onDispose(() {
      for (final token in _cancelTokens.values) {
        token.cancel();
      }
    });
    final stored = _store.loadMedia();
    return MediaState(
      items: [
        for (final media in stored)
          MediaItem(
            localId: 'stored-${media.serverId}',
            kind: media.kind,
            path: media.path,
            thumbPath: media.thumbPath,
            status: UploadStatus.uploaded,
            progress: 1,
            serverId: media.serverId,
          ),
      ],
    );
  }

  void clearNotice() => state = state.copyWith(clearNotice: true);

  Future<void> addVideo({required bool fromCamera}) async {
    if (!_hasRoom(MediaKind.video)) return;
    final file = await _picker.pickVideo(fromCamera: fromCamera);
    if (file != null) await _ingest(MediaKind.video, file);
  }

  Future<void> addPhotos() async {
    final room = MediaRules.maxCount(MediaKind.photo) - state.count(MediaKind.photo);
    if (!_hasRoom(MediaKind.photo)) return;
    final files = await _picker.pickPhotos(limit: room);
    for (final file in files) {
      if (!_hasRoom(MediaKind.photo)) break;
      await _ingest(MediaKind.photo, file);
    }
  }

  Future<void> takePhoto() async {
    if (!_hasRoom(MediaKind.photo)) return;
    final file = await _picker.takePhoto();
    if (file != null) await _ingest(MediaKind.photo, file);
  }

  Future<void> addDocument({required bool fromCamera}) async {
    if (!_hasRoom(MediaKind.document)) return;
    final File? file;
    if (fromCamera) {
      file = await _picker.takePhoto();
    } else {
      final files = await _picker.pickPhotos(limit: 1);
      file = files.isEmpty ? null : files.first;
    }
    if (file != null) await _ingest(MediaKind.document, file);
  }

  bool _hasRoom(MediaKind kind) {
    if (state.count(kind) < MediaRules.maxCount(kind)) return true;
    state = state.copyWith(notice: 'Tu as atteint le maximum (${MediaRules.maxCount(kind)}).');
    return false;
  }

  Future<void> _ingest(MediaKind kind, File file) async {
    state = state.copyWith(clearNotice: true);
    final bytes = await file.length();
    final duration = kind == MediaKind.video ? await _picker.videoDuration(file) : null;

    final issue = MediaRules.validate(
      kind: kind,
      path: file.path,
      bytes: bytes,
      duration: duration,
    );
    if (issue != null) {
      state = state.copyWith(notice: MediaRules.messageFor(kind, issue));
      return;
    }

    final thumb = kind == MediaKind.video ? await _picker.videoThumbnail(file) : null;
    final item = MediaItem(
      localId: 'local-${_counter++}',
      kind: kind,
      path: file.path,
      thumbPath: thumb,
      status: UploadStatus.uploading,
      duration: duration,
    );
    state = state.copyWith(items: [...state.items, item]);
    await _upload(item.localId);
  }

  Future<void> retry(String localId) async {
    _replace(localId, (item) => item.copyWith(status: UploadStatus.uploading, progress: 0, clearError: true));
    await _upload(localId);
  }

  Future<void> remove(String localId) async {
    final item = _find(localId);
    if (item == null) return;
    _cancelTokens.remove(localId)?.cancel();
    state = state.copyWith(items: state.items.where((i) => i.localId != localId).toList());

    final serverId = item.serverId;
    if (serverId != null) {
      try {
        await _repository.deleteMedia(kind: item.kind, id: serverId);
      } on ProfileException catch (error) {
        // Le fichier reste côté serveur : après  la personne pourra réessayer.
        state = state.copyWith(notice: error.publicMessage);
      }
    }
    await _persist();
  }

  Future<void> _upload(String localId) async {
    final item = _find(localId);
    if (item == null) return;
    final token = CancelToken();
    _cancelTokens[localId] = token;
    try {
      final result = await _repository.upload(
        kind: item.kind,
        file: File(item.path),
        docType: ref.read(profileSetupControllerProvider).draft.docType,
        cancelToken: token,
        onProgress: (value) =>
            _replace(localId, (current) => current.copyWith(progress: value)),
      );
      _replace(
        localId,
        (current) => current.copyWith(
          status: UploadStatus.uploaded,
          progress: 1,
          serverId: result.id,
          clearError: true,
        ),
      );
      await _persist();
    } on ProfileException catch (error) {
      // Un fichier retiré pendant l'envoi n'est plus dans la liste : rien à marquer.
      _replace(localId, (current) => current.copyWith(status: UploadStatus.failed, error: error.publicMessage));
    } finally {
      _cancelTokens.remove(localId);
    }
  }

  MediaItem? _find(String localId) {
    for (final item in state.items) {
      if (item.localId == localId) return item;
    }
    return null;
  }

  void _replace(String localId, MediaItem Function(MediaItem) change) {
    state = state.copyWith(
      items: [for (final item in state.items) item.localId == localId ? change(item) : item],
    );
  }

  Future<void> _persist() {
    final stored = [
      for (final item in state.items)
        if (item.status == UploadStatus.uploaded && item.serverId != null)
          StoredMedia(
            serverId: item.serverId!,
            kind: item.kind,
            path: item.path,
            thumbPath: item.thumbPath,
          ),
    ];
    return _store.saveMedia(stored);
  }
}

final mediaUploadControllerProvider =
    NotifierProvider<MediaUploadController, MediaState>(MediaUploadController.new);
