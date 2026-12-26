import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../../swipe/presentation/widgets/report_sheet.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../application/chat_providers.dart';
import '../../domain/call_models.dart';
import '../../domain/chat_models.dart';
import '../../services/chat_lock_service.dart';
import '../widgets/chat_background.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_header.dart';
import '../widgets/first_message_state.dart';
import '../widgets/message_bubble.dart';
import '../widgets/typing_indicator.dart';
import 'call_screen.dart';
import 'chat_media_screen.dart';
import 'wallpaper_screen.dart';

/// Une discussion. Les règles : la fille écrit en premier, dans les 24 h suivant le match.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  bool _unlocked = false;
  Timer? _tick;
  late final ProviderContainer _container;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    Future.microtask(() async {
      if (!mounted) return;
      ref.read(openChatIdProvider.notifier).state = widget.conversationId;
      if (ref.read(chatListProvider).conversations.isEmpty) {
        await ref.read(chatListProvider.notifier).load();
      }
      ref.read(chatListProvider.notifier).markOpened(widget.conversationId);
      final locked = _conversation()?.locked ?? false;
      if (locked) {
        final ok = await ChatLockService().unlock();
        if (!mounted) return;
        if (!ok) {
          Navigator.of(context).pop();
          return;
        }
      }
      setState(() => _unlocked = true);
    });
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _search.dispose();
    Future.microtask(() => _container.read(openChatIdProvider.notifier).state = null);
    super.dispose();
  }

  ChatConversation? _conversation() {
    for (final c in ref.read(chatListProvider).conversations) {
      if (c.id == widget.conversationId) return c;
    }
    return null;
  }

  void _call(ChatConversation c, CallKind kind) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => CallScreen(partner: c.partner, conversationId: c.id, kind: kind),
    ));
  }

  Future<void> _onMenu(ChatMenuAction action, ChatConversation c) async {
    final list = ref.read(chatListProvider.notifier);
    switch (action) {
      case ChatMenuAction.search:
        setState(() => _searching = true);
      case ChatMenuAction.media:
        final messages = ref.read(chatRoomProvider(c.id)).messages;
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatMediaScreen(messages: messages)));
      case ChatMenuAction.wallpaper:
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WallpaperScreen()));
      case ChatMenuAction.lock:
        await list.setLocked(c.id, !c.locked);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(c.locked ? 'Discussion déverrouillée.' : 'Discussion verrouillée. Elle demandera votre empreinte ou votre code.'),
        ));
      case ChatMenuAction.clear:
        final ok = await _confirm('Effacer la discussion ?', 'Tous les messages seront supprimés de cette discussion.', 'Effacer');
        if (ok && mounted) await ref.read(chatRoomProvider(c.id).notifier).clear();
      case ChatMenuAction.block:
        if (await confirmBlock(context, name: c.partner.firstName) && mounted) {
          await ref.read(chatRepositoryProvider).block(c.id);
          list.remove(c.id);
          if (mounted) Navigator.of(context).pop();
        }
      case ChatMenuAction.report:
        final reason = await showReportSheet(context, name: c.partner.firstName);
        if (reason != null && mounted) {
          await ref.read(chatRepositoryProvider).report(c.id, reason);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Merci, le signalement est envoyé.')));
          }
        }
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        title: Text(title, style: exo(18, FontWeight.w700)),
        content: Text(body, style: exo(15, FontWeight.w400, color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action, style: const TextStyle(color: Palette.flame)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final conversation = ref.watch(chatListProvider).conversations.where((c) => c.id == widget.conversationId);
    if (conversation.isEmpty || !_unlocked) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: Palette.flame),
        ),
      );
    }
    final c = conversation.first;
    final room = ref.watch(chatRoomProvider(c.id));
    ref.listen<RoomState>(chatRoomProvider(c.id), (previous, next) {
      final error = next.error;
      if (error != null && error != previous?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
        ref.read(chatRoomProvider(c.id).notifier).errorShown();
      }
    });
    final me = ref.watch(chatMeProvider);
    final now = DateTime.now();
    final canWrite = c.canWrite(me.gender, now) || room.messages.isNotEmpty;

    final query = _search.text.trim().toLowerCase();
    final messages = _searching && query.isNotEmpty
        ? [for (final m in room.messages) if ((m.text ?? '').toLowerCase().contains(query)) m]
        : room.messages;

    // Du plus récent au plus ancien (la liste est inversée) ; le séparateur de jour vient après le premier message du jour.
    final entries = <Object>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      entries.add(messages[i]);
      final older = i > 0 ? messages[i - 1] : null;
      if (older == null || !_sameDay(older.createdAt, messages[i].createdAt)) entries.add(messages[i].createdAt);
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ChatBackground(),
          Column(
            children: [
              _searching
                  ? _SearchBar(
                      controller: _search,
                      onChanged: () => setState(() {}),
                      onClose: () => setState(() {
                        _searching = false;
                        _search.clear();
                      }),
                    )
                  : ChatHeader(
                      partner: c.partner,
                      typing: room.partnerTyping,
                      locked: c.locked,
                      onBack: () => Navigator.of(context).pop(),
                      onVoiceCall: () => _call(c, CallKind.voice),
                      onVideoCall: () => _call(c, CallKind.video),
                      onMenu: (a) => _onMenu(a, c),
                    ),
              Expanded(
                child: room.messages.isEmpty
                    ? FirstMessageState(conversation: c, canWrite: canWrite)
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: entries.length,
                        itemBuilder: (context, i) {
                          final entry = entries[i];
                          if (entry is DateTime) return _DaySeparator(label: dayLabel(entry, now));
                          return MessageBubble(message: entry as ChatMessage);
                        },
                      ),
              ),
              if (room.partnerTyping) const TypingIndicator(),
              if (canWrite)
                ChatComposer(
                  onSendText: (t) => ref.read(chatRoomProvider(c.id).notifier).sendText(t),
                  onSendMedia: (kind, url) => ref.read(chatRoomProvider(c.id).notifier).sendMedia(kind, url),
                  onSendVoice: (clip) => ref.read(chatRoomProvider(c.id).notifier).sendVoice(clip),
                  onTyping: (t) => ref.read(chatRoomProvider(c.id).notifier).typing(t),
                )
              else
                _WaitingBanner(name: c.partner.firstName, expired: c.expired(now)),
            ],
          ),
        ],
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: const Color(0x8C000000), borderRadius: BorderRadius.circular(12)),
        child: Text(label, style: exo(12.5, FontWeight.w500, color: Colors.white70)),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.onChanged, required this.onClose});

  final TextEditingController controller;
  final VoidCallback onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xE6101014)),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Fermer la recherche',
                onPressed: onClose,
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  cursorColor: Palette.flame,
                  style: exo(16, FontWeight.w400),
                  onChanged: (_) => onChanged(),
                  decoration: InputDecoration.collapsed(
                    hintText: 'Rechercher dans la discussion',
                    hintStyle: exo(16, FontWeight.w400, color: Colors.white38),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaitingBanner extends StatelessWidget {
  const _WaitingBanner({required this.name, required this.expired});

  final String name;
  final bool expired;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xD917171B),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x22FFFFFF)),
        ),
        child: Text(
          expired ? 'Cette conversation a expiré.' : 'Vous pourrez répondre dès que $name aura écrit.',
          textAlign: TextAlign.center,
          style: exo(14.5, FontWeight.w500, color: Colors.white70),
        ),
      ),
    );
  }
}
