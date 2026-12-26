import 'dart:async';

import 'package:extended_text_field/extended_text_field.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/palette.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../domain/chat_models.dart';
import '../../services/voice_recorder.dart';
import '../../domain/emoji_catalog.dart';
import 'emoji_gif_panel.dart';
import 'fluent_emoji_span_builder.dart';

/// La barre de saisie, comme WhatsApp : emoji à gauche, champ, pièce jointe et appareil photo, puis un
/// bouton rond qui est un micro tant que le champ est vide (on le maintient pour enregistrer, on glisse
/// vers la gauche pour annuler) et un avion en papier dès qu'il y a du texte.
class ChatComposer extends ConsumerStatefulWidget {
  const ChatComposer({
    super.key,
    required this.onSendText,
    required this.onSendMedia,
    required this.onSendVoice,
    required this.onTyping,
  });

  final ValueChanged<String> onSendText;
  final void Function(MessageKind kind, String url) onSendMedia;
  final ValueChanged<VoiceClip> onSendVoice;
  final ValueChanged<bool> onTyping;

  @override
  ConsumerState<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends ConsumerState<ChatComposer> {
  FluentEmojiSpanBuilder? _spans;
  EmojiCatalog? _spansFor;

  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  final VoiceRecorder _recorder = VoiceRecorder();
  final ImagePicker _picker = ImagePicker();

  bool _panel = false;
  bool _recording = false;
  int _seconds = 0;
  Timer? _timer;

  bool get _hasText => _text.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      widget.onTyping(_hasText);
      setState(() {});
    });
    _focus.addListener(() {
      if (_focus.hasFocus && _panel) setState(() => _panel = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    _focus.dispose();
    _recorder.dispose();
    super.dispose();
  }

  void _togglePanel() {
    if (_panel) {
      setState(() => _panel = false);
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      setState(() => _panel = true);
    }
  }

  void _insert(String glyph) {
    final value = _text.value;
    final sel = value.selection;
    final start = sel.isValid ? sel.start : value.text.length;
    final end = sel.isValid ? sel.end : value.text.length;
    final next = value.text.replaceRange(start, end, glyph);
    _text.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: start + glyph.length));
  }

  void _backspace() {
    final value = _text.value;
    if (value.text.isEmpty) return;
    final sel = value.selection;
    final cursor = sel.isValid && sel.isCollapsed ? sel.start : value.text.length;
    if (cursor == 0) return;
    final before = value.text.substring(0, cursor).characters.skipLast(1).toString();
    final after = value.text.substring(cursor);
    _text.value = TextEditingValue(text: before + after, selection: TextSelection.collapsed(offset: before.length));
  }

  void _send() {
    if (!_hasText) return;
    widget.onSendText(_text.text);
    _text.clear();
  }

  Future<void> _startRecording() async {
    HapticFeedback.mediumImpact();
    final ok = await _recorder.start();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Autorisez le micro dans les réglages pour envoyer un vocal.')));
      return;
    }
    setState(() {
      _recording = true;
      _seconds = 0;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _seconds++));
  }

  Future<void> _finishRecording() async {
    _timer?.cancel();
    final clip = await _recorder.stop();
    if (!mounted) return;
    setState(() => _recording = false);
    if (clip != null && clip.duration >= const Duration(seconds: 1)) widget.onSendVoice(clip);
  }

  Future<void> _cancelRecording() async {
    _timer?.cancel();
    HapticFeedback.lightImpact();
    await _recorder.cancel();
    if (mounted) setState(() => _recording = false);
  }

  Future<void> _pick(ImageSource source) async {
    final file = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 85);
    if (file != null) widget.onSendMedia(MessageKind.image, file.path);
  }

  void _attach() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF17171B),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: Colors.white),
              title: Text('Galerie', style: exo(16, FontWeight.w500)),
              onTap: () {
                Navigator.pop(context);
                _pick(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded, color: Colors.white),
              title: Text('Appareil photo', style: exo(16, FontWeight.w500)),
              onTap: () {
                Navigator.pop(context);
                _pick(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_panel,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _panel) setState(() => _panel = false);
      },
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: _recording ? _RecordingBar(seconds: _seconds) : _inputPill()),
                  const SizedBox(width: 8),
                  _actionButton(),
                ],
              ),
            ),
            if (_panel)
              SizedBox(
                height: 300,
                child: EmojiGifPanel(
                  onEmoji: _insert,
                  onBackspace: _backspace,
                  onMedia: (kind, url) => widget.onSendMedia(kind, url),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Les emoji du champ s'affichent en Fluent 3D dès que le catalogue est chargé.
  FluentEmojiSpanBuilder? _emojiSpans() {
    final catalog = ref.watch(emojiCatalogProvider).valueOrNull;
    if (catalog == null) return null;
    if (_spansFor != catalog) {
      _spansFor = catalog;
      _spans = FluentEmojiSpanBuilder(catalog);
    }
    return _spans;
  }

  Widget _inputPill() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xD917171B),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0x22FFFFFF)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            tooltip: _panel ? 'Clavier' : 'Emoji, GIF et stickers',
            onPressed: _togglePanel,
            icon: Icon(_panel ? Icons.keyboard_rounded : Icons.emoji_emotions_outlined, color: Colors.white70),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: ExtendedTextField(
                controller: _text,
                focusNode: _focus,
                minLines: 1,
                maxLines: 5,
                cursorColor: Palette.flame,
                textCapitalization: TextCapitalization.sentences,
                style: exo(16, FontWeight.w400, height: 1.25),
                specialTextSpanBuilder: _emojiSpans(),
                decoration: InputDecoration.collapsed(
                  hintText: 'Message',
                  hintStyle: exo(16, FontWeight.w400, color: Colors.white38),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Joindre',
            onPressed: _attach,
            icon: const Icon(Icons.attach_file_rounded, color: Colors.white70),
          ),
          if (!_hasText)
            IconButton(
              tooltip: 'Appareil photo',
              onPressed: () => _pick(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined, color: Colors.white70),
            ),
        ],
      ),
    );
  }

  Widget _actionButton() {
    final send = _hasText;
    final button = Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _recording ? Colors.white : Palette.flame,
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(0, 3))],
      ),
      child: Icon(
        send ? Icons.send_rounded : Icons.mic_rounded,
        color: _recording ? Palette.flame : Colors.white,
        size: _recording ? 28 : 24,
      ),
    );
    if (send) {
      return Semantics(
        button: true,
        label: 'Envoyer',
        child: GestureDetector(onTap: _send, child: button),
      );
    }
    return Semantics(
      button: true,
      label: 'Maintenir pour enregistrer un message vocal',
      child: GestureDetector(
        onTap: () => ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Maintenez le micro pour enregistrer.'))),
        onLongPressStart: (_) => _startRecording(),
        onLongPressMoveUpdate: (d) {
          if (_recording && d.offsetFromOrigin.dx < -110) _cancelRecording();
        },
        onLongPressEnd: (_) {
          if (_recording) _finishRecording();
        },
        child: button,
      ),
    );
  }
}

class _RecordingBar extends StatelessWidget {
  const _RecordingBar({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final time = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xD917171B),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0x22FFFFFF)),
      ),
      child: Row(
        children: [
          const Icon(Icons.fiber_manual_record_rounded, color: Palette.flame, size: 16),
          const SizedBox(width: 8),
          Text(time, style: exo(16, FontWeight.w500)),
          const Spacer(),
          const Icon(Icons.chevron_left_rounded, color: Colors.white60, size: 20),
          Text('Glissez pour annuler', style: exo(13.5, FontWeight.w400, color: Colors.white60)),
        ],
      ),
    );
  }
}
