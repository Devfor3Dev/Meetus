import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../../profile_setup/domain/gender.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat_models.dart';
import '../widgets/emoji_text.dart';
import '../widgets/partner_avatar.dart';
import 'chat_screen.dart';

/// L'onglet Messages : les nouveaux matchs en haut (avec le temps qu'il reste pour écrire), puis les discussions.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  void _open(BuildContext context, ChatConversation c) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(conversationId: c.id)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(chatListProvider);
    final me = ref.watch(chatMeProvider);
    final now = DateTime.now();
    final waiting = state.waiting(now);
    final started = state.started;
    final top = MediaQuery.paddingOf(context).top;

    return ColoredBox(
      color: Palette.darkBackground,
      child: ListView(
        padding: EdgeInsets.only(top: top + 12, bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SwipeMetrics.screenPadding),
            child: Text('Messages', style: exo(28, FontWeight.w700)),
          ),
          if (waiting.isNotEmpty) ...[
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SwipeMetrics.screenPadding),
              child: Text(
                me.gender == Gender.female ? 'À toi d’écrire' : 'En attente de leur premier message',
                style: exo(14, FontWeight.w600, color: Colors.white60),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: SwipeMetrics.screenPadding),
                itemCount: waiting.length,
                separatorBuilder: (context, _) => const SizedBox(width: 16),
                itemBuilder: (context, i) => _WaitingMatch(conversation: waiting[i], onTap: () => _open(context, waiting[i])),
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (state.loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: Palette.flame)),
            )
          else if (started.isEmpty && waiting.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 60, 32, 0),
              child: Text(
                'Vos discussions apparaîtront ici dès votre premier match.',
                textAlign: TextAlign.center,
                style: exo(15, FontWeight.w400, color: Colors.white60, height: 1.4),
              ),
            )
          else
            for (final c in started) _Row(conversation: c, onTap: () => _open(context, c)),
        ],
      ),
    );
  }
}

/// Un match sans message : la photo avec un anneau qui se vide au fil des 24 h.
class _WaitingMatch extends StatelessWidget {
  const _WaitingMatch({required this.conversation, required this.onTap});

  final ChatConversation conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final remaining = conversation.remaining(now);
    final fraction = (remaining.inSeconds / ChatConversation.firstMessageWindow.inSeconds).clamp(0.0, 1.0).toDouble();
    return Semantics(
      button: true,
      label: '${conversation.partner.firstName}, il reste ${formatRemaining(remaining)}',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 72,
          child: Column(
            children: [
              SizedBox(
                width: 68,
                height: 68,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 68,
                      height: 68,
                      child: CircularProgressIndicator(
                        value: fraction,
                        strokeWidth: 3,
                        backgroundColor: Colors.white.withAlpha(0x26),
                        valueColor: const AlwaysStoppedAnimation<Color>(Palette.flame),
                      ),
                    ),
                    PartnerAvatar(partner: conversation.partner, size: 56),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(conversation.partner.firstName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: exo(13, FontWeight.w600)),
              Text(formatRemaining(remaining),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: exo(11, FontWeight.w400, color: Palette.flame)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends ConsumerWidget {
  const _Row({required this.conversation, required this.onTap});

  final ChatConversation conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = conversation;
    final last = c.lastMessage;
    final unread = c.unread > 0;
    final preview = c.locked ? 'Discussion verrouillée' : (last?.preview ?? '');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: SwipeMetrics.screenPadding, vertical: 10),
        child: Row(
          children: [
            Stack(
              children: [
                PartnerAvatar(partner: c.partner, size: 54),
                if (c.partner.isOnline)
                  const Positioned(
                    right: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Palette.online,
                        border: Border.fromBorderSide(BorderSide(color: Palette.darkBackground, width: 2)),
                      ),
                      child: SizedBox(width: 13, height: 13),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.partner.headline, style: exo(17, FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (c.locked) const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(Icons.lock_rounded, size: 14, color: Colors.white54),
                      ),
                      if (!c.locked && last != null && last.fromMe)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            last.status == MessageStatus.read ? Icons.done_all_rounded : Icons.done_rounded,
                            size: 16,
                            color: last.status == MessageStatus.read ? const Color(0xFF53BDEB) : Colors.white54,
                          ),
                        ),
                      Expanded(
                        child: EmojiText(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: exo(14.5, unread ? FontWeight.w600 : FontWeight.w400,
                              color: unread ? Colors.white : Colors.white60),
                          emojiSize: 17,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (last != null)
                  Text(clock(last.createdAt),
                      style: exo(12, FontWeight.w400, color: unread ? Palette.flame : Colors.white54)),
                const SizedBox(height: 6),
                if (unread)
                  Container(
                    constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Palette.flame, shape: BoxShape.circle),
                    child: Text('${c.unread}', style: exo(11.5, FontWeight.w700, height: 1)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
