import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/network/api_config.dart';
import '../../../core/storage/auth_session_store.dart';
import '../../swipe/data/swipe_repository.dart';
import '../../swipe/domain/feed_preferences.dart' show ReportReason;
import '../domain/call_models.dart';
import '../domain/chat_models.dart';
import '../domain/chat_repository.dart';

/// Messagerie branchée sur l'API (`/chat/...` et le WebSocket `/chat/ws`).
///
/// Les messages d'une discussion restent en mémoire ici : l'écran reçoit la liste complète à chaque
/// changement. Un message partant est affiché tout de suite (« envoi »), puis remplacé par la version du serveur.
class HttpChatRepository implements ChatRepository {
  HttpChatRepository({required Dio dio, required AuthSessionStore session, required SwipeRepository swipe})
      : _dio = dio,
        _session = session,
        _swipe = swipe;

  final Dio _dio;
  final AuthSessionStore _session;
  final SwipeRepository _swipe;

  static const String _lockedKey = 'chat_locked_ids';

  final Map<String, List<ChatMessage>> _cache = {};
  final Map<String, ChatConversation> _conversations = {};
  final Map<String, StreamController<List<ChatMessage>>> _lists = {};
  final Map<String, StreamController<bool>> _typing = {};
  final Map<String, Timer> _typingTimers = {};
  final StreamController<ChatMessage> _incoming = StreamController<ChatMessage>.broadcast();
  final StreamController<PartnerPresence> _presence = StreamController<PartnerPresence>.broadcast();
  final StreamController<CallEvent> _calls = StreamController<CallEvent>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _retry;
  int _attempts = 0;
  bool _disposed = false;

  // --- Temps réel ------------------------------------------------------------------------------

  void _connect() {
    if (_disposed || _channel != null) return;
    final token = _session.accessToken;
    if (token == null) return;
    final base = Uri.parse(ApiConfig.baseUrl);
    final uri = base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '${base.path.replaceAll(RegExp(r'/+$'), '')}/chat/ws',
      queryParameters: {'token': token},
    );
    final channel = WebSocketChannel.connect(uri);
    _channel = channel;
    channel.ready.then((_) => _attempts = 0).catchError((Object _) {});
    _socketSub = channel.stream.listen(
      _onFrame,
      onDone: _onClosed,
      onError: (Object _) => _onClosed(),
    );
  }

  void _onClosed() {
    _socketSub?.cancel();
    _socketSub = null;
    _channel = null;
    if (_disposed) return;
    final seconds = math.min(30, 1 << math.min(_attempts++, 5));
    _retry?.cancel();
    _retry = Timer(Duration(seconds: seconds), _connect);
  }

  void _onFrame(dynamic raw) {
    final Map<String, dynamic> json;
    try {
      json = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (json['type']) {
      case 'message.new':
        final message = _message(json['message'] as Map<String, dynamic>);
        _add(message);
        _incoming.add(message);
      case 'message.status':
        _markSent('${json['conversation_id']}', (json['up_to'] as num).toInt(), json['status'] as String);
      case 'typing':
        final id = '${json['conversation_id']}';
        final typing = json['typing'] == true;
        _typingStream(id).add(typing);
        _typingTimers[id]?.cancel();
        if (typing) {
          // Si le « j'arrête d'écrire » se perd, on l'éteint de notre côté après 6 secondes.
          _typingTimers[id] = Timer(const Duration(seconds: 6), () => _typingStream(id).add(false));
        }
      case 'presence':
        _presence.add(PartnerPresence(
          partnerId: (json['user_id'] as num).toInt(),
          online: json['online'] == true,
          lastActiveAt: _date(json['last_active_at'] as String?),
        ));
      case 'call.invite':
        final call = json['call'] as Map<String, dynamic>;
        _calls.add(CallInvite(IncomingCall(
          id: call['id'] as String,
          conversationId: '${call['conversation_id']}',
          kind: call['kind'] == 'video' ? CallKind.video : CallKind.voice,
          caller: _partner(call['caller'] as Map<String, dynamic>),
        )));
      case 'call.accepted':
        _calls.add(CallAccepted(json['call_id'] as String));
      case 'call.declined':
        _calls.add(CallDeclined(json['call_id'] as String));
      case 'call.ended':
        _calls.add(CallEnded(json['call_id'] as String));
    }
  }

  // --- Mapping ---------------------------------------------------------------------------------

  DateTime? _date(String? value) => value == null ? null : DateTime.tryParse(value)?.toLocal();

  ChatPartner _partner(Map<String, dynamic> json) => ChatPartner(
        id: (json['id'] as num).toInt(),
        firstName: json['first_name'] as String? ?? '',
        age: (json['age'] as num?)?.toInt(),
        avatarUrl: json['avatar_url'] as String?,
        isOnline: json['is_online'] == true,
        lastSeenAt: _date(json['last_active_at'] as String?),
      );

  ChatMessage _message(Map<String, dynamic> json) {
    final ms = (json['duration_ms'] as num?)?.toInt();
    return ChatMessage(
      id: '${json['id']}',
      conversationId: '${json['conversation_id']}',
      fromMe: json['from_me'] == true,
      kind: MessageKind.values.byName(json['kind'] as String),
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      text: json['text'] as String?,
      mediaUrl: json['media_url'] as String?,
      duration: ms == null ? null : Duration(milliseconds: ms),
      status: switch (json['status']) {
        'read' => MessageStatus.read,
        'delivered' => MessageStatus.delivered,
        _ => MessageStatus.sent,
      },
    );
  }

  ChatException _error(DioException error) {
    final data = error.response?.data;
    final body = data is Map ? data['error'] : null;
    if (body is Map) {
      return ChatException(body['code'] as String? ?? 'error', body['message'] as String? ?? 'Erreur.');
    }
    return const ChatException('network', 'Connexion impossible pour le moment.');
  }

  // --- Cache des discussions -------------------------------------------------------------------

  StreamController<List<ChatMessage>> _listStream(String id) =>
      _lists.putIfAbsent(id, () => StreamController<List<ChatMessage>>.broadcast());

  StreamController<bool> _typingStream(String id) =>
      _typing.putIfAbsent(id, () => StreamController<bool>.broadcast());

  void _emit(String id) => _listStream(id).add(List.unmodifiable(_cache[id] ?? const []));

  void _add(ChatMessage message) {
    final list = _cache.putIfAbsent(message.conversationId, () => []);
    list.removeWhere((m) => m.id == message.id);
    list.add(message);
    _emit(message.conversationId);
  }

  void _replace(String conversationId, String oldId, ChatMessage message) {
    final list = _cache.putIfAbsent(conversationId, () => []);
    final index = list.indexWhere((m) => m.id == oldId);
    if (index < 0) {
      list.add(message);
    } else {
      list[index] = message;
    }
    _emit(conversationId);
  }

  void _markSent(String conversationId, int upTo, String status) {
    final list = _cache[conversationId];
    if (list == null) return;
    final next = status == 'read' ? MessageStatus.read : MessageStatus.delivered;
    for (var i = 0; i < list.length; i++) {
      final id = int.tryParse(list[i].id);
      if (list[i].fromMe && id != null && id <= upTo) list[i] = list[i].copyWith(status: next);
    }
    _emit(conversationId);
  }

  Future<Set<String>> _lockedIds() async =>
      ((await SharedPreferences.getInstance()).getStringList(_lockedKey) ?? const <String>[]).toSet();

  // --- ChatRepository --------------------------------------------------------------------------

  @override
  Future<List<ChatConversation>> conversations() async {
    _connect();
    try {
      final response = await _dio.get<Map<String, dynamic>>('/chat/conversations');
      final locked = await _lockedIds();
      final items = [
        for (final raw in (response.data?['items'] as List? ?? const []))
          _conversationFrom(raw as Map<String, dynamic>, locked),
      ];
      _conversations
        ..clear()
        ..addEntries(items.map((c) => MapEntry(c.id, c)));
      return items;
    } on DioException catch (error) {
      throw _error(error);
    }
  }

  ChatConversation _conversationFrom(Map<String, dynamic> json, Set<String> locked) {
    final last = json['last_message'] as Map<String, dynamic>?;
    final id = '${json['id']}';
    return ChatConversation(
      id: id,
      partner: _partner(json['partner'] as Map<String, dynamic>),
      matchedAt: DateTime.parse(json['matched_at'] as String).toLocal(),
      lastMessage: last == null ? null : _message(last),
      unread: (json['unread'] as num?)?.toInt() ?? 0,
      locked: locked.contains(id),
    );
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) async* {
    _connect();
    if (!_cache.containsKey(conversationId)) {
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          '/chat/conversations/$conversationId/messages',
          queryParameters: {'limit': 100},
        );
        _cache[conversationId] = [
          for (final raw in (response.data?['items'] as List? ?? const [])) _message(raw as Map<String, dynamic>),
        ];
      } on DioException catch (error) {
        throw _error(error);
      }
    }
    yield List.unmodifiable(_cache[conversationId] ?? const []);
    yield* _listStream(conversationId).stream;
  }

  @override
  Stream<bool> watchPartnerTyping(String conversationId) => _typingStream(conversationId).stream;

  @override
  Stream<ChatMessage> get incoming => _incoming.stream;

  @override
  Stream<PartnerPresence> get presence => _presence.stream;

  @override
  Stream<CallEvent> get callEvents {
    _connect();
    return _calls.stream;
  }

  @override
  Future<void> send(ChatMessage message) async {
    _add(message.copyWith(status: MessageStatus.sending));
    try {
      var url = message.mediaUrl;
      if (url != null && !url.startsWith('http')) {
        url = await _upload(message.conversationId, url);
      }
      final response = await _dio.post<Map<String, dynamic>>(
        '/chat/conversations/${message.conversationId}/messages',
        data: {
          'kind': message.kind.name,
          if (message.text != null) 'text': message.text,
          if (url != null) 'media_url': url,
          if (message.duration != null) 'duration_ms': message.duration!.inMilliseconds,
          'client_id': message.id,
        },
      );
      _replace(message.conversationId, message.id, _message(response.data!));
    } on DioException catch (error) {
      _replace(message.conversationId, message.id, message.copyWith(status: MessageStatus.failed));
      throw _error(error);
    }
  }

  Future<String> _upload(String conversationId, String path) async {
    final name = path.split('/').last;
    final form = FormData.fromMap({'file': await MultipartFile.fromFile(path, filename: name)});
    final response = await _dio.post<Map<String, dynamic>>(
      '/chat/conversations/$conversationId/files',
      data: form,
    );
    return response.data!['url'] as String;
  }

  @override
  Future<void> markRead(String conversationId) async {
    try {
      await _dio.post<void>('/chat/conversations/$conversationId/read');
    } on DioException catch (_) {}
  }

  @override
  Future<void> setTyping(String conversationId, bool typing) async {
    _connect();
    _channel?.sink.add(jsonEncode({
      'type': 'typing',
      'conversation_id': int.tryParse(conversationId) ?? 0,
      'typing': typing,
    }));
  }

  @override
  Future<void> clear(String conversationId) async {
    try {
      await _dio.delete<void>('/chat/conversations/$conversationId/messages');
      _cache[conversationId] = [];
      _emit(conversationId);
    } on DioException catch (error) {
      throw _error(error);
    }
  }

  int _partnerOf(String conversationId) {
    final partner = _conversations[conversationId]?.partner;
    if (partner == null) throw const ChatException('conversation_not_found', 'Discussion introuvable.');
    return partner.id;
  }

  @override
  Future<void> block(String conversationId) async {
    await _swipe.block(_partnerOf(conversationId));
    _cache.remove(conversationId);
    _conversations.remove(conversationId);
  }

  @override
  Future<void> report(String conversationId, ReportReason reason) =>
      _swipe.report(_partnerOf(conversationId), reason);

  @override
  Future<void> setLocked(String conversationId, bool locked) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList(_lockedKey) ?? const <String>[]).toSet();
    locked ? ids.add(conversationId) : ids.remove(conversationId);
    await prefs.setStringList(_lockedKey, ids.toList());
  }

  CallSession _parseCallSession(Map<String, dynamic> json) => CallSession(
        callId: json['call_id'] as String,
        conversationId: '${json['conversation_id']}',
        kind: json['kind'] == 'video' ? CallKind.video : CallKind.voice,
        room: json['room'] as String,
        livekitUrl: json['livekit_url'] as String,
        token: json['token'] as String,
      );

  @override
  Future<CallSession> startCall(String conversationId, CallKind kind) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/chat/conversations/$conversationId/calls',
        data: {'kind': kind.name},
      );
      return _parseCallSession(response.data!);
    } on DioException catch (error) {
      throw _error(error);
    }
  }

  @override
  Future<CallSession> acceptCall(String callId) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>('/chat/calls/$callId/accept');
      return _parseCallSession(response.data!);
    } on DioException catch (error) {
      throw _error(error);
    }
  }

  @override
  Future<void> declineCall(String callId) async {
    try {
      await _dio.post<void>('/chat/calls/$callId/decline');
    } on DioException catch (_) {}
  }

  @override
  Future<void> endCall(String callId) async {
    try {
      await _dio.post<void>('/chat/calls/$callId/end');
    } on DioException catch (_) {}
  }

  @override
  Future<String?> myAvatarUrl() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/chat/me');
      return response.data?['avatar_url'] as String?;
    } on DioException catch (_) {
      return null;
    }
  }

  @override
  Future<void> registerDevice(String token, String platform) async {
    try {
      await _dio.post<void>('/chat/devices', data: {'token': token, 'platform': platform});
    } on DioException catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _socketSub?.cancel();
    _channel?.sink.close();
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
  }
}
