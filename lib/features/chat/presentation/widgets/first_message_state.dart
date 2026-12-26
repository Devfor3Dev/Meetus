import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/palette.dart';
import '../../../../core/widgets/lottie_asset.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../domain/chat_models.dart';

/// Discussion encore vide, comme sur WhatsApp : l'animation au centre et ce qu'il faut faire.
/// La fille a 24 h après le match pour écrire, sinon la conversation disparaît.
class FirstMessageState extends StatefulWidget {
  const FirstMessageState({super.key, required this.conversation, required this.canWrite});

  final ChatConversation conversation;
  final bool canWrite;

  @override
  State<FirstMessageState> createState() => _FirstMessageStateState();
}

class _FirstMessageStateState extends State<FirstMessageState> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.conversation;
    final now = DateTime.now();
    final remaining = c.remaining(now);
    final expired = remaining <= Duration.zero;
    final fraction = (remaining.inSeconds / ConversationWindow.seconds).clamp(0.0, 1.0).toDouble();
    final name = c.partner.firstName;

    final title = expired
        ? 'Conversation expirée'
        : widget.canWrite
            ? 'À toi de jouer'
            : '$name doit écrire en premier';
    final body = expired
        ? 'Personne n’a écrit dans les 24 h qui suivaient le match.'
        : widget.canWrite
            ? '$name attend ton message. Écris-lui avant que la conversation disparaisse.'
            : 'Sur Loveline, c’est elle qui lance la conversation. Elle garde la main pendant 24 h, ensuite elle disparaît.';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LottieAsset(name: 'chat_empty', width: 300, height: 170, fallback: const SizedBox(height: 170)),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: exo(22, FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: exo(15, FontWeight.w400, color: Colors.white.withAlpha(0xB3), height: 1.45),
            ),
            if (!expired) ...[
              const SizedBox(height: 20),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  width: 220,
                  height: 4,
                  child: LinearProgressIndicator(
                    value: fraction,
                    backgroundColor: Colors.white.withAlpha(0x26),
                    valueColor: const AlwaysStoppedAnimation<Color>(Palette.flame),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Semantics(
                liveRegion: false,
                child: Text(
                  'Il reste ${formatRemaining(remaining)}',
                  style: exo(14, FontWeight.w600, color: Palette.flame),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

abstract final class ConversationWindow {
  static final int seconds = ChatConversation.firstMessageWindow.inSeconds;
}
