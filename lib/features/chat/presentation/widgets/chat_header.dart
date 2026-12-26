import 'package:flutter/material.dart';

import '../../../../core/theme/palette.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../domain/chat_models.dart';
import 'partner_avatar.dart';

enum ChatMenuAction { search, media, wallpaper, lock, clear, block, report }

/// En-tête façon WhatsApp : retour, photo, prénom comme sur la carte, présence, appels, menu.
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.partner,
    required this.typing,
    required this.locked,
    required this.onBack,
    required this.onVoiceCall,
    required this.onVideoCall,
    required this.onMenu,
  });

  final ChatPartner partner;
  final bool typing;
  final bool locked;
  final VoidCallback onBack;
  final VoidCallback onVoiceCall;
  final VoidCallback onVideoCall;
  final ValueChanged<ChatMenuAction> onMenu;

  @override
  Widget build(BuildContext context) {
    final presence = typing ? 'écrit…' : presenceText(partner, DateTime.now());
    final online = partner.isOnline && !typing;
    final menuStyle = exo(15, FontWeight.w500);

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xE6101014),
        border: Border(bottom: BorderSide(color: Color(0x1FFFFFFF))),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Retour',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              PartnerAvatar(partner: partner, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      partner.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: exo(18, FontWeight.w600, letterSpacing: 0.3),
                    ),
                    if (presence.isNotEmpty)
                      Row(
                        children: [
                          if (online) ...[
                            const DecoratedBox(
                              decoration: BoxDecoration(shape: BoxShape.circle, color: Palette.online),
                              child: SizedBox(width: 7, height: 7),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Flexible(
                            child: Text(
                              presence,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: exo(12.5, FontWeight.w400,
                                  color: typing || online ? Palette.online : Colors.white60),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Appel vidéo',
                onPressed: onVideoCall,
                icon: const Icon(Icons.videocam_rounded, color: Colors.white),
              ),
              IconButton(
                tooltip: 'Appel vocal',
                onPressed: onVoiceCall,
                icon: const Icon(Icons.call_rounded, color: Colors.white),
              ),
              PopupMenuButton<ChatMenuAction>(
                tooltip: 'Plus d’options',
                color: const Color(0xFF1C1C1E),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                onSelected: onMenu,
                itemBuilder: (context) => [
                  PopupMenuItem(value: ChatMenuAction.search, child: Text('Rechercher', style: menuStyle)),
                  PopupMenuItem(value: ChatMenuAction.media, child: Text('Médias', style: menuStyle)),
                  PopupMenuItem(value: ChatMenuAction.wallpaper, child: Text('Fond d’écran', style: menuStyle)),
                  PopupMenuItem(
                    value: ChatMenuAction.lock,
                    child: Text(locked ? 'Déverrouiller la discussion' : 'Verrouiller la discussion', style: menuStyle),
                  ),
                  PopupMenuItem(value: ChatMenuAction.clear, child: Text('Effacer la discussion', style: menuStyle)),
                  PopupMenuItem(value: ChatMenuAction.block, child: Text('Bloquer', style: menuStyle)),
                  PopupMenuItem(value: ChatMenuAction.report, child: Text('Signaler', style: menuStyle)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
