import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat_models.dart';
import '../screens/chat_screen.dart';
import 'emoji_text.dart';
import 'partner_avatar.dart';

/// Bannière en haut de l'écran quand un message arrive dans une discussion qu'on n'a pas ouverte.
/// Les notifications push (application fermée) demandent un serveur, voir `docs/messagerie.md`.
class ChatBannerHost extends ConsumerStatefulWidget {
  const ChatBannerHost({super.key});

  @override
  ConsumerState<ChatBannerHost> createState() => _ChatBannerHostState();
}

class _ChatBannerHostState extends ConsumerState<ChatBannerHost> {
  ChatMessage? _shown;
  Timer? _hide;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ChatMessage?>(chatBannerProvider, (_, next) {
      if (next == null) return;
      setState(() => _shown = next);
      _hide?.cancel();
      _hide = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _shown = null);
        ref.read(chatBannerProvider.notifier).state = null;
      });
    });

    final message = _shown;
    final conversations = ref.watch(chatListProvider).conversations;
    ChatConversation? conversation;
    if (message != null) {
      for (final c in conversations) {
        if (c.id == message.conversationId) conversation = c;
      }
    }
    final top = MediaQuery.paddingOf(context).top;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: AnimatedSlide(
        offset: conversation == null ? const Offset(0, -1.2) : Offset.zero,
        duration: const Duration(milliseconds: 260),
        curve: const Cubic(0.23, 1, 0.32, 1),
        child: conversation == null
            ? const SizedBox(height: 0)
            : Padding(
                padding: EdgeInsets.fromLTRB(12, top + 8, 12, 0),
                child: GestureDetector(
                  onTap: () {
                    setState(() => _shown = null);
                    Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => ChatScreen(conversationId: conversation!.id)));
                  },
                  child: Material(
                    color: const Color(0xF2161619),
                    borderRadius: BorderRadius.circular(18),
                    elevation: 8,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          PartnerAvatar(partner: conversation.partner, size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(conversation.partner.headline, style: exo(15, FontWeight.w700)),
                                EmojiText(message!.preview,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: exo(14, FontWeight.w400, color: Colors.white70)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
