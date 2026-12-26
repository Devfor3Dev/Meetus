import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../../data/media_cache.dart';
import '../../domain/swipe_models.dart';

/// Lecteur d'une vidéo de profil. Il est créé et libéré par le `VideoPool`, jamais directement par un widget.
///
/// Boucle en silence (le son se réactive d'un bouton), se prépare avant d'être visible pour démarrer sans attente, et
/// lit depuis le disque quand le fichier est en cache : une vidéo vue plusieurs fois n'est téléchargée qu'une fois.
/// Un appui met en pause. Les signaux d'usage (lecture, pause, vidéo vue en entier) sont remontés par [onEvent].
class CardPlayer extends ChangeNotifier {
  CardPlayer({required this.media, required MediaCache cache, this.onEvent}) : _cache = cache;

  final SwipeMedia media;
  final MediaCache _cache;
  final void Function(String type, Map<String, Object?> payload)? onEvent;

  VideoPlayerController? _controller;
  bool _initializing = false;
  bool _failed = false;
  bool _disposed = false;
  bool _active = false;
  bool _userPaused = false;
  bool _muted = true;
  bool _playLogged = false;
  bool _completeLogged = false;

  VideoPlayerController? get controller => _controller;

  bool get ready => _controller?.value.isInitialized ?? false;

  bool get failed => _failed;

  bool get initializing => _initializing;

  bool get userPaused => _userPaused;

  bool get muted => _muted;

  bool get disposed => _disposed;

  /// Télécharge (ou retrouve en cache) la vidéo et initialise le décodeur, sans la lancer. Le lecteur est calé
  /// sur la première image : le jour où la carte devient visible, `play()` démarre sans écran noir.
  Future<void> prepare() async {
    if (!media.isVideo || _controller != null || _initializing || _disposed || _failed) return;
    if (media.url.isEmpty) {
      _failed = true;
      notifyListeners();
      return;
    }
    _initializing = true;
    notifyListeners();
    try {
      final file = await _cache.fileFor(media.url);
      final controller = file != null
          ? VideoPlayerController.file(file)
          : VideoPlayerController.networkUrl(Uri.parse(media.url));
      await controller.initialize();
      if (_disposed) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(_muted ? 0 : 1);
      // Force le rendu de la première image : sans ça, certains Android affichent du noir jusqu'au `play()`.
      await controller.seekTo(Duration.zero);
      if (_disposed) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      _controller = controller;
      if (_active && !_userPaused) await _play();
    } catch (error) {
      debugPrint('Lecture impossible : $error');
      _failed = true;
    } finally {
      _initializing = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// La carte devient visible : on lance la lecture, sauf si la personne l'a mise en pause.
  void activate() {
    if (_disposed) return;
    _active = true;
    if (!ready) {
      unawaited(prepare());
    } else if (!_userPaused) {
      unawaited(_play());
    }
  }

  /// La carte n'est plus visible (changement de profil, application en arrière-plan, fiche ouverte).
  /// Le décodeur reste alloué : c'est le pool qui décide de le libérer.
  void deactivate() {
    _active = false;
    _controller?.pause();
  }

  void togglePause() {
    _userPaused = !_userPaused;
    if (_userPaused) {
      _controller?.pause();
      onEvent?.call('video_pause', {'media_id': media.id, 'position_ms': _positionMs});
    } else if (_active) {
      unawaited(_play());
    }
    notifyListeners();
  }

  void toggleMute() {
    _muted = !_muted;
    _controller?.setVolume(_muted ? 0 : 1);
    notifyListeners();
  }

  int get _positionMs => _controller?.value.position.inMilliseconds.clamp(0, 3600000).toInt() ?? 0;

  Future<void> _play() async {
    final controller = _controller;
    if (controller == null || _disposed) return;
    await controller.play();
    if (!_playLogged) {
      _playLogged = true;
      onEvent?.call('video_play', {'media_id': media.id, 'position_ms': 0});
    }
  }

  void _onTick() {
    final value = _controller?.value;
    if (value == null || _completeLogged || !value.isPlaying) return;
    final duration = value.duration.inMilliseconds;
    // La vidéo boucle : on note UNE fois qu'elle a été vue en entier, à quelques instants de la fin.
    if (duration > 0 && value.position.inMilliseconds >= duration - 250) {
      _completeLogged = true;
      onEvent?.call('video_complete', {'media_id': media.id, 'watched_ms': duration});
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }
}
