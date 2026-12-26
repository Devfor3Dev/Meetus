import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class VoiceClip {
  const VoiceClip({required this.path, required this.duration});

  final String path;
  final Duration duration;
}

/// Enregistrement des messages vocaux (AAC, fichier temporaire).
class VoiceRecorder {
  final AudioRecorder _recorder = AudioRecorder();
  DateTime? _startedAt;

  /// Faux si la permission du micro est refusée.
  Future<bool> start() async {
    if (!await _recorder.hasPermission()) return false;
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    _startedAt = DateTime.now();
    return true;
  }

  Future<VoiceClip?> stop() async {
    final started = _startedAt;
    final path = await _recorder.stop();
    _startedAt = null;
    if (path == null || started == null) return null;
    return VoiceClip(path: path, duration: DateTime.now().difference(started));
  }

  Future<void> cancel() async {
    final path = await _recorder.stop();
    _startedAt = null;
    if (path != null) {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    }
  }

  Stream<double> level() => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 120))
      .map((a) => ((a.current + 50) / 50).clamp(0.0, 1.0).toDouble());

  Future<void> dispose() => _recorder.dispose();
}
