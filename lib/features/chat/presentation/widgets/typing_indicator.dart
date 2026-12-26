import 'package:flutter/material.dart';

import '../../../../core/widgets/lottie_asset.dart';
import 'glass_bubble.dart';

/// « Elle écrit… » : le Lottie des deux bulles dans une petite bulle de verre, côté reçu.
class TypingIndicator extends StatelessWidget {
  const TypingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          label: 'Écrit un message',
          child: GlassBubble(
            fromMe: false,
            child: const SizedBox(
              width: 34,
              height: 22,
              child: LottieAsset(name: 'chat_typing', width: 34, height: 34, fallback: SizedBox.shrink()),
            ),
          ),
        ),
      ),
    );
  }
}
