import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';

import '../../../core/di/injection.dart';
import '../../../core/storage/auth_session_store.dart';
import '../../profile_setup/domain/gender.dart';
import '../../swipe/data/swipe_repository.dart';
import '../data/http_chat_repository.dart';
import '../domain/call_models.dart';
import '../domain/chat_models.dart';
import '../domain/chat_repository.dart';
import '../services/gif_provider.dart';
import '../services/reminder_service.dart';
import '../services/sound_service.dart';
import '../services/voice_recorder.dart';

/// L'utilisateur connecté, tiré de la session : son genre décide qui écrit en premier.
final chatMeProvider = Provider<ChatMe>((ref) {
  final store = getIt<AuthSessionStore>();
  void onChange() => ref.invalidateSelf();
  store.currentUser.addListener(onChange);
  ref.onDispose(() => store.currentUser.removeListener(onChange));
  final profile = store.currentUser.value;
  return ChatMe(id: profile?.id ?? '', gender: Gender.fromApi(profile?.gender));
});

/// Messagerie branchée sur l'API (la sandbox FastAPI aujourd'hui, Django ensuite : mêmes routes).
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final repository = HttpChatRepository(
    dio: getIt<Dio>(),
    session: getIt<AuthSessionStore>(),
    swipe: getIt<SwipeRepository>(),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// Ma photo d'inscription, pour l'écran du match.
final myAvatarProvider = FutureProvider<String?>((ref) => ref.watch(chatRepositoryProvider).myAvatarUrl());

/// Évènements d'appel (invitation, réponse, fin).
final callEventsProvider = StreamProvider<CallEvent>((ref) => ref.watch(chatRepositoryProvider).callEvents);

final soundServiceProvider = Provider<SoundService>((ref) {
  final service = SoundService();
  ref.onDispose(service.dispose);
  return service;
});

final reminderServiceProvider = Provider<ReminderService>((ref) => ReminderService());
final gifProvider = Provider<GifProvider>((ref) => GifProvider());

/// Conversation ouverte à l'écran (pour ne pas notifier ce qu'on est déjà en train de lire).
final openChatIdProvider = StateProvider<String?>((ref) => null);

/// Dernier message reçu hors de sa conversation : la bannière en haut de l'écran.
final chatBannerProvider = StateProvider<ChatMessage?>((ref) => null);

class ChatListState {
  const ChatListState({this.conversations = const [], this.loading = true});

  final List<ChatConversation> conversations;
  final bool loading;

  int get totalUnread => conversations.fold(0, (sum, c) => sum + c.unread);

  /// Conversations sans message, encore dans leurs 24 h.
  List<ChatConversation> waiting(DateTime now) =>
      [for (final c in conversations) if (!c.hasMessages && !c.expired(now)) c];

  List<ChatConversation> get started => [for (final c in conversations) if (c.hasMessages) c];
}

class ChatListController extends StateNotifier<ChatListState> {
  ChatListController(this._ref) : super(const ChatListState()) {
    unawaited(load());
    _sub = _repo.incoming.listen(_onIncoming);
    _presenceSub = _repo.presence.listen(_onPresence);
  }

  final Ref _ref;
  StreamSubscription<ChatMessage>? _sub;
  StreamSubscription<PartnerPresence>? _presenceSub;

  ChatRepository get _repo => _ref.read(chatRepositoryProvider);

  Future<void> load() async {
    final list = await _repo.conversations();
    if (!mounted) return;
    state = ChatListState(conversations: list, loading: false);
    final me = _ref.read(chatMeProvider);
    if (me.gender != Gender.female) return;
    final now = DateTime.now();
    for (final c in list) {
      if (!c.hasMessages && !c.expired(now)) {
        unawaited(_ref.read(reminderServiceProvider).scheduleFor(c).catchError((Object _) {}));
      }
    }
  }

  void _onPresence(PartnerPresence presence) {
    state = ChatListState(
      loading: false,
      conversations: [
        for (final c in state.conversations)
          c.partner.id == presence.partnerId
              ? c.copyWith(partner: c.partner.copyWith(isOnline: presence.online, lastSeenAt: presence.lastActiveAt))
              : c,
      ],
    );
  }

  void _onIncoming(ChatMessage message) {
    final open = _ref.read(openChatIdProvider) == message.conversationId;
    onMessage(message, unreadDelta: open ? 0 : 1);
    if (!open) {
      _ref.read(soundServiceProvider).playNotify();
      _ref.read(chatBannerProvider.notifier).state = message;
    }
  }

  /// Met à jour l'aperçu et le compteur d'une conversation.
  void onMessage(ChatMessage message, {int unreadDelta = 0}) {
    state = ChatListState(
      loading: false,
      conversations: [
        for (final c in state.conversations)
          if (c.id == message.conversationId)
            c.copyWith(lastMessage: message, unread: c.unread + unreadDelta)
          else
            c,
      ]..sort((a, b) => (b.lastMessage?.createdAt ?? b.matchedAt).compareTo(a.lastMessage?.createdAt ?? a.matchedAt)),
    );
  }

  void markOpened(String id) {
    state = ChatListState(
      loading: false,
      conversations: [for (final c in state.conversations) c.id == id ? c.copyWith(unread: 0) : c],
    );
  }

  void remove(String id) {
    state = ChatListState(loading: false, conversations: [for (final c in state.conversations) if (c.id != id) c]);
  }

  Future<void> setLocked(String id, bool locked) async {
    await _repo.setLocked(id, locked);
    state = ChatListState(
      loading: false,
      conversations: [for (final c in state.conversations) c.id == id ? c.copyWith(locked: locked) : c],
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _presenceSub?.cancel();
    super.dispose();
  }
}

final chatListProvider =
    StateNotifierProvider<ChatListController, ChatListState>((ref) => ChatListController(ref));

class RoomState {
  const RoomState({this.messages = const [], this.partnerTyping = false, this.error});

  final List<ChatMessage> messages;
  final bool partnerTyping;

  /// Dernier refus du serveur (« C'est à elle d'écrire en premier »…), à afficher une fois.
  final String? error;

  RoomState copyWith({List<ChatMessage>? messages, bool? partnerTyping, String? error, bool clearError = false}) =>
      RoomState(
        messages: messages ?? this.messages,
        partnerTyping: partnerTyping ?? this.partnerTyping,
        error: clearError ? null : (error ?? this.error),
      );
}

class ChatRoomController extends StateNotifier<RoomState> {
  ChatRoomController(this._ref, this.conversationId) : super(const RoomState()) {
    final repo = _ref.read(chatRepositoryProvider);
    _subs.add(repo.watchMessages(conversationId).listen((m) => state = state.copyWith(messages: m)));
    _subs.add(repo.watchPartnerTyping(conversationId).listen((t) => state = state.copyWith(partnerTyping: t)));
    _subs.add(repo.incoming.where((m) => m.conversationId == conversationId).listen((_) {
      _ref.read(soundServiceProvider).playReceive();
      unawaited(repo.markRead(conversationId));
    }));
    unawaited(repo.markRead(conversationId));
  }

  final Ref _ref;
  final String conversationId;
  final List<StreamSubscription<Object?>> _subs = [];
  bool _typingSent = false;

  Future<void> sendText(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    await _send(MessageKind.text, text: text);
  }

  Future<void> sendMedia(MessageKind kind, String url) => _send(kind, mediaUrl: url);

  Future<void> sendVoice(VoiceClip clip) => _send(MessageKind.voice, mediaUrl: clip.path, duration: clip.duration);

  Future<void> _send(MessageKind kind, {String? text, String? mediaUrl, Duration? duration}) async {
    final message = ChatMessage(
      id: 'local_${DateTime.now().microsecondsSinceEpoch}',
      conversationId: conversationId,
      fromMe: true,
      kind: kind,
      createdAt: DateTime.now(),
      text: text,
      mediaUrl: mediaUrl,
      duration: duration,
      status: MessageStatus.sending,
    );
    _ref.read(soundServiceProvider).playSend();
    _ref.read(chatListProvider.notifier).onMessage(message);
    _typingSent = false;
    try {
      await _ref.read(chatRepositoryProvider).send(message);
    } on ChatException catch (error) {
      if (mounted) state = state.copyWith(error: error.message);
      return;
    }
    unawaited(_ref.read(reminderServiceProvider).cancelFor(conversationId).catchError((Object _) {}));
  }

  /// Prévient l'autre qu'on écrit, une seule fois par saisie.
  void typing(bool hasText) {
    if (hasText == _typingSent) return;
    _typingSent = hasText;
    unawaited(_ref.read(chatRepositoryProvider).setTyping(conversationId, hasText));
  }

  void errorShown() => state = state.copyWith(clearError: true);

  Future<void> clear() => _ref.read(chatRepositoryProvider).clear(conversationId);

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

final chatRoomProvider = StateNotifierProvider.autoDispose.family<ChatRoomController, RoomState, String>(
  (ref, id) => ChatRoomController(ref, id),
);
