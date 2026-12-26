import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

/// Les sons du chat et la musique du match. Un fichier manquant ne casse rien : on reste silencieux.
class SoundService {
  SoundService() {
    unawaited(_fx.setPlayerMode(PlayerMode.lowLatency));
  }

  static const String send = 'audio/chat_send.mp3';
  static const String receive = 'audio/chat_receive.mp3';
  static const String notify = 'audio/chat_notify.mp3';
  static const String matchSong = 'audio/match_song.mp3';

  final AudioPlayer _fx = AudioPlayer();
  final AudioPlayer _loop = AudioPlayer();

  /// Réglage utilisateur (paramètres du chat).
  bool enabled = true;

  Future<void> playSend() => _play(send);
  Future<void> playReceive() => _play(receive);
  Future<void> playNotify() => _play(notify);

  Future<void> _play(String asset) async {
    if (!enabled) return;
    try {
      await _fx.stop();
      await _fx.play(AssetSource(asset));
    } catch (_) {}
  }

  /// Musique en boucle (match). Se coupe avec [stopLoop].
  Future<void> startLoop(String asset, {double volume = 1}) async {
    if (!enabled) return;
    try {
      await _loop.setReleaseMode(ReleaseMode.loop);
      await _loop.setVolume(volume);
      await _loop.play(AssetSource(asset));
    } catch (_) {}
  }

  Future<void> stopLoop() async {
    try {
      await _loop.stop();
    } catch (_) {}
  }

  void dispose() {
    unawaited(_fx.dispose());
    unawaited(_loop.dispose());
  }
}
