import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../domain/chat_models.dart';
import '../../domain/emoji_catalog.dart';
import 'emoji_text.dart';
import 'glass_bubble.dart';

/// Une ligne de la discussion : bulle de verre pour le texte et le vocal, image nue pour les GIF, stickers,
/// photos et emoji seuls.
class MessageBubble extends ConsumerWidget {
  const MessageBubble({super.key, required this.message, this.highlight = ''});

  final ChatMessage message;

  /// Texte recherché : le message reste affiché normalement, c'est la liste qui filtre.
  final String highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;
    final catalog = ref.watch(emojiCatalogProvider).valueOrNull;
    final fromMe = message.fromMe;

    Widget content;
    switch (message.kind) {
      case MessageKind.text:
        final text = message.text ?? '';
        if (catalog != null && catalog.isEmojiOnly(text)) {
          content = _Bare(
            message: message,
            child: EmojiText(text, style: exo(34, FontWeight.w400), emojiSize: 46),
          );
        } else {
          content = GlassBubble(
            fromMe: fromMe,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth - 28),
              child: Stack(
                children: [
                  EmojiText(
                    text,
                    style: exo(16, FontWeight.w400, height: 1.3),
                    trailing: WidgetSpan(child: SizedBox(width: fromMe ? 62 : 40, height: 14)),
                  ),
                  Positioned(right: 0, bottom: 0, child: _Meta(message: message)),
                ],
              ),
            ),
          );
        }
      case MessageKind.voice:
        content = GlassBubble(fromMe: fromMe, child: _VoiceContent(message: message));
      case MessageKind.sticker:
        content = _Bare(
          message: message,
          child: _RemoteImage(url: message.mediaUrl, width: 130, radius: 0),
        );
      case MessageKind.gif:
        content = _Bare(
          message: message,
          overlayMeta: true,
          child: _RemoteImage(url: message.mediaUrl, width: 200, radius: 16),
        );
      case MessageKind.image:
        content = _Bare(
          message: message,
          overlayMeta: true,
          child: _RemoteImage(url: message.mediaUrl, width: 220, radius: 16),
        );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(fromMe ? 48 : 10, 2, fromMe ? 10 : 48, 2),
      child: Align(alignment: fromMe ? Alignment.centerRight : Alignment.centerLeft, child: content),
    );
  }
}

/// Contenu sans bulle (emoji, sticker, GIF, photo).
class _Bare extends StatelessWidget {
  const _Bare({required this.message, required this.child, this.overlayMeta = false});

  final ChatMessage message;
  final Widget child;
  final bool overlayMeta;

  @override
  Widget build(BuildContext context) {
    if (overlayMeta) {
      return Stack(
        children: [
          child,
          Positioned(
            right: 8,
            bottom: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(10)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: _Meta(message: message),
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: message.fromMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [child, _Meta(message: message)],
    );
  }
}

/// Heure et coches.
class _Meta extends StatelessWidget {
  const _Meta({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final color = Colors.white.withAlpha(0x99);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(clock(message.createdAt), style: exo(11, FontWeight.w400, color: color)),
        if (message.fromMe) ...[
          const SizedBox(width: 3),
          switch (message.status) {
            MessageStatus.sending => Icon(Icons.schedule_rounded, size: 14, color: color),
            MessageStatus.sent => Icon(Icons.done_rounded, size: 15, color: color),
            MessageStatus.delivered => Icon(Icons.done_all_rounded, size: 15, color: color),
            MessageStatus.read => const Icon(Icons.done_all_rounded, size: 15, color: Color(0xFF53BDEB)),
            MessageStatus.failed => const Icon(Icons.error_outline_rounded, size: 15, color: Palette.flame),
          },
        ],
      ],
    );
  }
}

class _RemoteImage extends StatelessWidget {
  const _RemoteImage({required this.url, required this.width, required this.radius});

  final String? url;
  final double width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final source = url;
    Widget image;
    if (source == null || source.isEmpty) {
      image = SizedBox(width: width, height: width * 0.75);
    } else if (source.startsWith('http')) {
      image = CachedNetworkImage(
        imageUrl: source,
        width: width,
        fit: BoxFit.fitWidth,
        placeholder: (context, _) => SizedBox(width: width, height: width * 0.75),
        errorWidget: (context, _, __) => SizedBox(
          width: width,
          height: width * 0.75,
          child: const Icon(Icons.broken_image_outlined, color: Colors.white54),
        ),
      );
    } else {
      image = Image.file(File(source), width: width, fit: BoxFit.fitWidth);
    }
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: image);
  }
}

/// Lecteur d'un message vocal : bouton, forme d'onde, durée. Le lecteur audio n'existe que pendant l'écoute.
class _VoiceContent extends StatefulWidget {
  const _VoiceContent({required this.message});

  final ChatMessage message;

  @override
  State<_VoiceContent> createState() => _VoiceContentState();
}

class _VoiceContentState extends State<_VoiceContent> {
  AudioPlayer? _player;
  StreamSubscription<Object?>? _subs;
  Duration _position = Duration.zero;
  bool _playing = false;

  Duration get _total => widget.message.duration ?? const Duration(seconds: 1);

  Future<void> _toggle() async {
    final url = widget.message.mediaUrl;
    if (url == null) return;
    if (_player == null) {
      final player = AudioPlayer();
      _player = player;
      _subs = player.onPositionChanged.listen((p) => setState(() => _position = p));
      player.onPlayerComplete.listen((_) => setState(() {
            _playing = false;
            _position = Duration.zero;
          }));
      await player.play(url.startsWith('http') ? UrlSource(url) : DeviceFileSource(url));
      setState(() => _playing = true);
      return;
    }
    if (_playing) {
      await _player!.pause();
    } else {
      await _player!.resume();
    }
    setState(() => _playing = !_playing);
  }

  @override
  void dispose() {
    _subs?.cancel();
    _player?.dispose();
    super.dispose();
  }

  /// Hauteurs des barres dérivées de l'identifiant : la même forme à chaque affichage.
  List<double> _bars() {
    var seed = widget.message.id.hashCode;
    return List.generate(26, (i) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return 5 + (seed % 100) / 100 * 17;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bars = _bars();
    final progress = (_position.inMilliseconds / _total.inMilliseconds).clamp(0.0, 1.0);
    final shown = _playing || _position > Duration.zero ? _position : _total;
    return SizedBox(
      width: 210,
      child: Row(
        children: [
          GestureDetector(
            onTap: _toggle,
            behavior: HitTestBehavior.opaque,
            child: Semantics(
              button: true,
              label: _playing ? 'Pause' : 'Écouter le message vocal',
              child: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 30, color: Colors.white),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SizedBox(
              height: 26,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < bars.length; i++)
                    Container(
                      width: 2.5,
                      height: bars[i],
                      decoration: BoxDecoration(
                        color: i / bars.length <= progress ? Colors.white : Colors.white.withAlpha(0x66),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(_fmt(shown), style: exo(11.5, FontWeight.w400, color: Colors.white.withAlpha(0xB3))),
        ],
      ),
    );
  }

  static String _fmt(Duration d) =>
      '${d.inMinutes}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';
}
