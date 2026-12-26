import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../../../core/theme/palette.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../application/chat_providers.dart';
import '../../domain/call_models.dart';
import '../../domain/chat_models.dart';
import '../../domain/chat_repository.dart';
import '../widgets/partner_avatar.dart';

/// Appel voix ou vidéo (LiveKit). Sortant : on demande l'appel au serveur, la personne en face est sonnée.
/// Accepté depuis l'écran d'appel entrant : la salle est déjà prête (`session`).
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({
    super.key,
    required this.partner,
    required this.conversationId,
    required this.kind,
    this.session,
  });

  final ChatPartner partner;
  final String conversationId;
  final CallKind kind;

  /// Présent quand on a décroché : pas besoin de demander l'appel.
  final CallSession? session;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

enum _Phase { starting, ringing, connecting, connected, ended }

class _CallScreenState extends ConsumerState<CallScreen> {
  Room? _room;
  EventsListener<RoomEvent>? _roomEvents;
  StreamSubscription<CallEvent>? _callEvents;
  Timer? _clock;
  Timer? _giveUp;
  String? _callId;
  _Phase _phase = _Phase.starting;
  String _note = '';
  int _seconds = 0;
  bool _muted = false;
  bool _cameraOn = false;
  bool _speaker = false;
  bool _closing = false;

  bool get _video => widget.kind == CallKind.video;

  @override
  void initState() {
    super.initState();
    _cameraOn = _video;
    _speaker = _video;
    unawaited(_begin());
  }

  Future<void> _begin() async {
    final repository = ref.read(chatRepositoryProvider);
    try {
      final session = widget.session ?? await repository.startCall(widget.conversationId, widget.kind);
      if (!mounted) return;
      _callId = session.callId;
      _callEvents = repository.callEvents.listen(_onCallEvent);
      setState(() => _phase = widget.session == null ? _Phase.ringing : _Phase.connecting);
      if (widget.session == null) {
        // Personne ne décroche : on raccroche après 45 s, comme le serveur.
        _giveUp = Timer(const Duration(seconds: 45), () => _finish('Pas de réponse'));
      }
      await _join(session);
    } on ChatException catch (error) {
      _finish(error.message, hangUpOnServer: false);
    } catch (_) {
      _finish('Impossible de lancer l’appel.', hangUpOnServer: false);
    }
  }

  Future<void> _join(CallSession session) async {
    final room = Room(roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true));
    _room = room;
    _roomEvents = room.createListener()
      ..on<ParticipantConnectedEvent>((_) => _remoteJoined())
      ..on<ParticipantDisconnectedEvent>((_) => _finish('Appel terminé'))
      ..on<RoomDisconnectedEvent>((_) => _finish('Appel terminé'))
      ..on<TrackSubscribedEvent>((_) => _refresh())
      ..on<TrackUnsubscribedEvent>((_) => _refresh())
      ..on<TrackMutedEvent>((_) => _refresh())
      ..on<TrackUnmutedEvent>((_) => _refresh());
    await room.connect(session.livekitUrl, session.token);
    await room.localParticipant?.setMicrophoneEnabled(true);
    if (_video) await room.localParticipant?.setCameraEnabled(true);
    await AudioManager.instance.setSpeakerOutputPreferred(_speaker);
    if (room.remoteParticipants.isNotEmpty) _remoteJoined();
    _refresh();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _remoteJoined() {
    if (!mounted || _phase == _Phase.connected || _phase == _Phase.ended) return;
    _giveUp?.cancel();
    HapticFeedback.mediumImpact();
    setState(() => _phase = _Phase.connected);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _seconds++));
  }

  void _onCallEvent(CallEvent event) {
    switch (event) {
      case CallAccepted(:final callId) when callId == _callId:
        if (_phase == _Phase.ringing) setState(() => _phase = _Phase.connecting);
      case CallDeclined(:final callId) when callId == _callId:
        _finish('Appel refusé', hangUpOnServer: false);
      case CallEnded(:final callId) when callId == _callId:
        _finish('Appel terminé', hangUpOnServer: false);
      default:
        break;
    }
  }

  /// Ferme l'appel : prévient le serveur, coupe la salle, affiche la raison une seconde puis revient.
  Future<void> _finish(String note, {bool hangUpOnServer = true}) async {
    if (_closing) return;
    _closing = true;
    _giveUp?.cancel();
    _clock?.cancel();
    if (mounted) {
      setState(() {
        _phase = _Phase.ended;
        _note = note;
      });
    }
    final id = _callId;
    if (hangUpOnServer && id != null) unawaited(ref.read(chatRepositoryProvider).endCall(id));
    await _roomEvents?.dispose();
    _roomEvents = null;
    final room = _room;
    _room = null;
    if (room != null) {
      await room.disconnect();
      await room.dispose();
    }
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _callEvents?.cancel();
    _giveUp?.cancel();
    _clock?.cancel();
    _roomEvents?.dispose();
    final room = _room;
    if (room != null) {
      room.disconnect().then((_) => room.dispose());
    }
    super.dispose();
  }

  VideoTrack? get _remoteVideo {
    final room = _room;
    if (room == null) return null;
    for (final participant in room.remoteParticipants.values) {
      for (final publication in participant.videoTrackPublications) {
        final track = publication.track;
        if (track != null && !publication.muted) return track;
      }
    }
    return null;
  }

  VideoTrack? get _localVideo {
    final publications = _room?.localParticipant?.videoTrackPublications;
    if (publications == null || publications.isEmpty) return null;
    final publication = publications.first;
    return publication.muted ? null : publication.track;
  }

  Future<void> _toggleMute() async {
    setState(() => _muted = !_muted);
    await _room?.localParticipant?.setMicrophoneEnabled(!_muted);
  }

  Future<void> _toggleCamera() async {
    setState(() => _cameraOn = !_cameraOn);
    await _room?.localParticipant?.setCameraEnabled(_cameraOn);
    _refresh();
  }

  Future<void> _toggleSpeaker() async {
    setState(() => _speaker = !_speaker);
    await AudioManager.instance.setSpeakerOutputPreferred(_speaker);
  }

  String get _status => switch (_phase) {
        _Phase.starting => 'Démarrage…',
        _Phase.ringing => 'Ça sonne…',
        _Phase.connecting => 'Connexion…',
        _Phase.connected =>
          '${(_seconds ~/ 60).toString().padLeft(2, '0')}:${(_seconds % 60).toString().padLeft(2, '0')}',
        _Phase.ended => _note,
      };

  @override
  Widget build(BuildContext context) {
    final remote = _remoteVideo;
    final local = _localVideo;
    final safe = MediaQuery.paddingOf(context);

    return PopScope(
      canPop: _phase == _Phase.ended,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_finish('Appel terminé'));
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (remote != null) VideoTrackRenderer(remote, fit: VideoViewFit.cover),
            if (remote == null)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PartnerAvatar(partner: widget.partner, size: 140),
                    const SizedBox(height: 22),
                    Text(widget.partner.headline, style: exo(28, FontWeight.w600)),
                    const SizedBox(height: 8),
                    Text(_status, style: exo(16, FontWeight.w400, color: Colors.white70)),
                  ],
                ),
              )
            else
              Positioned(
                top: safe.top + 12,
                left: 20,
                right: 20,
                child: Column(
                  children: [
                    Text(widget.partner.headline, style: exo(20, FontWeight.w600)),
                    Text(_status, style: exo(14, FontWeight.w400, color: Colors.white70)),
                  ],
                ),
              ),
            if (_video && local != null)
              Positioned(
                top: safe.top + 70,
                right: 16,
                width: 108,
                height: 152,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: VideoTrackRenderer(local, fit: VideoViewFit.cover),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: safe.bottom + 28,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _RoundControl(
                    label: _muted ? 'Réactiver le micro' : 'Couper le micro',
                    icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    active: _muted,
                    onTap: _toggleMute,
                  ),
                  if (_video) ...[
                    const SizedBox(width: 18),
                    _RoundControl(
                      label: _cameraOn ? 'Couper la caméra' : 'Activer la caméra',
                      icon: _cameraOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                      active: !_cameraOn,
                      onTap: _toggleCamera,
                    ),
                  ],
                  const SizedBox(width: 18),
                  _RoundControl(
                    label: _speaker ? 'Haut-parleur activé' : 'Haut-parleur coupé',
                    icon: _speaker ? Icons.volume_up_rounded : Icons.volume_down_rounded,
                    active: _speaker,
                    onTap: _toggleSpeaker,
                  ),
                  const SizedBox(width: 18),
                  _RoundControl(
                    label: 'Raccrocher',
                    icon: Icons.call_end_rounded,
                    background: Palette.flame,
                    onTap: () => _finish('Appel terminé'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundControl extends StatelessWidget {
  const _RoundControl({
    required this.label,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.background,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final fill = background ?? (active ? Colors.white : const Color(0x33FFFFFF));
    final ink = background != null ? Colors.white : (active ? Colors.black : Colors.white);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
          child: Icon(icon, color: ink, size: 26),
        ),
      ),
    );
  }
}
