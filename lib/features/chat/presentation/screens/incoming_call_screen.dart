import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../application/chat_providers.dart';
import '../../domain/call_models.dart';
import '../../domain/chat_repository.dart';
import '../../services/sound_service.dart';
import '../widgets/partner_avatar.dart';
import 'call_screen.dart';

/// Appel entrant plein écran : photo, nom, décrocher ou refuser. Sonne en boucle jusqu'à la réponse,
/// et se ferme tout seul si l'autre raccroche ou après 45 s.
class IncomingCallScreen extends ConsumerStatefulWidget {
  const IncomingCallScreen({super.key, required this.call});

  final IncomingCall call;

  @override
  ConsumerState<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends ConsumerState<IncomingCallScreen> {
  StreamSubscription<CallEvent>? _events;
  Timer? _ring;
  Timer? _timeout;
  late final SoundService _sound = ref.read(soundServiceProvider);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _events = ref.read(chatRepositoryProvider).callEvents.listen((event) {
      final over = (event is CallEnded && event.callId == widget.call.id) ||
          (event is CallDeclined && event.callId == widget.call.id);
      if (over && mounted) Navigator.of(context).maybePop();
    });
    unawaited(_sound.startLoop(SoundService.notify));
    _ring = Timer.periodic(const Duration(seconds: 1), (_) => HapticFeedback.heavyImpact());
    _timeout = Timer(const Duration(seconds: 45), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  void dispose() {
    _events?.cancel();
    _ring?.cancel();
    _timeout?.cancel();
    unawaited(_sound.stopLoop());
    super.dispose();
  }

  Future<void> _accept() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final session = await ref.read(chatRepositoryProvider).acceptCall(widget.call.id);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => CallScreen(
          partner: widget.call.caller,
          conversationId: widget.call.conversationId,
          kind: widget.call.kind,
          session: session,
        ),
      ));
    } on ChatException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _decline() async {
    unawaited(ref.read(chatRepositoryProvider).declineCall(widget.call.id));
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final caller = widget.call.caller;
    final video = widget.call.kind == CallKind.video;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 56, 32, 48),
          child: Column(
            children: [
              Text(video ? 'Appel vidéo entrant' : 'Appel vocal entrant',
                  style: exo(15, FontWeight.w500, color: Colors.white60)),
              const Spacer(),
              PartnerAvatar(partner: caller, size: 150),
              const SizedBox(height: 24),
              Text(caller.headline, style: exo(30, FontWeight.w600)),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _AnswerButton(
                    label: 'Refuser',
                    icon: Icons.call_end_rounded,
                    color: Palette.flame,
                    onTap: _decline,
                  ),
                  _AnswerButton(
                    label: 'Décrocher',
                    icon: video ? Icons.videocam_rounded : Icons.call_rounded,
                    color: Palette.online,
                    dark: true,
                    onTap: _accept,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.dark = false,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
              child: Icon(icon, size: 32, color: dark ? Colors.black : Colors.white),
            ),
            const SizedBox(height: 10),
            Text(label, style: exo(14, FontWeight.w500, color: Colors.white70)),
          ],
        ),
      ),
    );
  }
}
