import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat_models.dart';
import '../../domain/emoji_catalog.dart';
import '../../services/gif_provider.dart';

/// Panneau sous le champ de saisie : emoji (Fluent 3D), GIF et stickers.
class EmojiGifPanel extends ConsumerStatefulWidget {
  const EmojiGifPanel({super.key, required this.onEmoji, required this.onBackspace, required this.onMedia});

  final ValueChanged<String> onEmoji;
  final VoidCallback onBackspace;
  final void Function(MessageKind kind, String url) onMedia;

  @override
  ConsumerState<EmojiGifPanel> createState() => _EmojiGifPanelState();
}

class _EmojiGifPanelState extends ConsumerState<EmojiGifPanel> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xF2101013)),
      child: Column(
        children: [
          Expanded(
            child: switch (_tab) {
              0 => _EmojiTab(onEmoji: widget.onEmoji),
              1 => _MediaTab(
                  key: const ValueKey('gif'),
                  stickers: false,
                  onPick: (url) => widget.onMedia(MessageKind.gif, url),
                ),
              _ => _MediaTab(
                  key: const ValueKey('sticker'),
                  stickers: true,
                  onPick: (url) => widget.onMedia(MessageKind.sticker, url),
                ),
            },
          ),
          SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: 8),
                for (final (i, label) in const ['Emoji', 'GIF', 'Stickers'].indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => setState(() => _tab = i),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: _tab == i ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(label,
                            style: exo(13.5, FontWeight.w600, color: _tab == i ? Colors.black : Colors.white70)),
                      ),
                    ),
                  ),
                const Spacer(),
                if (_tab == 0)
                  IconButton(
                    tooltip: 'Effacer',
                    onPressed: widget.onBackspace,
                    icon: const Icon(Icons.backspace_outlined, color: Colors.white70, size: 22),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmojiTab extends ConsumerStatefulWidget {
  const _EmojiTab({required this.onEmoji});

  final ValueChanged<String> onEmoji;

  @override
  ConsumerState<_EmojiTab> createState() => _EmojiTabState();
}

class _EmojiTabState extends ConsumerState<_EmojiTab> {
  int _group = 0;

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(emojiCatalogProvider);
    return catalog.when(
      loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2, color: Palette.flame)),
      error: (_, __) => Center(child: Text('Emoji indisponibles', style: exo(14, FontWeight.w400))),
      data: (data) {
        final group = data.groups[_group.clamp(0, data.groups.length - 1)];
        return Column(
          children: [
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: data.groups.length,
                separatorBuilder: (context, _) => const SizedBox(width: 14),
                itemBuilder: (context, i) => GestureDetector(
                  onTap: () => setState(() => _group = i),
                  behavior: HitTestBehavior.opaque,
                  child: Center(
                    child: Text(
                      data.groups[i].name,
                      style: exo(13.5, FontWeight.w600, color: i == _group ? Palette.flame : Colors.white54),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: GridView.builder(
                key: PageStorageKey<String>('emoji-${group.name}'),
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 46),
                itemCount: group.items.length,
                itemBuilder: (context, i) {
                  final entry = group.items[i];
                  return GestureDetector(
                    onTap: () => widget.onEmoji(entry.glyph),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Image.asset(
                        EmojiCatalog.assetPath(entry.key),
                        cacheWidth: 96,
                        filterQuality: FilterQuality.medium,
                        gaplessPlayback: true,
                        excludeFromSemantics: true,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MediaTab extends ConsumerStatefulWidget {
  const _MediaTab({super.key, required this.stickers, required this.onPick});

  final bool stickers;
  final ValueChanged<String> onPick;

  @override
  ConsumerState<_MediaTab> createState() => _MediaTabState();
}

class _MediaTabState extends ConsumerState<_MediaTab> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  List<RemoteMedia> _items = const [];
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final provider = ref.read(gifProvider);
    if (!provider.ready) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final items = await provider.fetch(stickers: widget.stickers, query: _query.text);
      if (mounted) setState(() => _items = items);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = ref.watch(gifProvider);
    if (!provider.ready) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Ajoutez votre clé GIPHY au lancement : --dart-define=GIPHY_API_KEY=...',
            textAlign: TextAlign.center,
            style: exo(14, FontWeight.w400, color: Colors.white70, height: 1.4),
          ),
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          child: SizedBox(
            height: 38,
            child: TextField(
              controller: _query,
              style: exo(14.5, FontWeight.w400),
              cursorColor: Palette.flame,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _load);
              },
              decoration: InputDecoration(
                hintText: widget.stickers ? 'Rechercher des stickers' : 'Rechercher des GIF',
                hintStyle: exo(14.5, FontWeight.w400, color: Colors.white38),
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Colors.white54),
                filled: true,
                fillColor: const Color(0xFF1E1E22),
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(19), borderSide: BorderSide.none),
              ),
            ),
          ),
        ),
        Expanded(
          child: _failed
              ? Center(child: Text('Impossible de charger', style: exo(14, FontWeight.w400, color: Colors.white70)))
              : _loading && _items.isEmpty
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2, color: Palette.flame))
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                      ),
                      itemCount: _items.length,
                      itemBuilder: (context, i) {
                        final item = _items[i];
                        return GestureDetector(
                          onTap: () => widget.onPick(item.url),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: ColoredBox(
                              color: const Color(0xFF1A1A1E),
                              child: CachedNetworkImage(imageUrl: item.previewUrl, fit: BoxFit.cover),
                            ),
                          ),
                        );
                      },
                    ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text('Powered by GIPHY', style: exo(10.5, FontWeight.w400, color: Colors.white38)),
        ),
      ],
    );
  }
}
