import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/emoji_catalog.dart';

/// Texte dont les emoji sont dessinés par les images Fluent 3D, pas par la police du téléphone.
class EmojiText extends ConsumerWidget {
  const EmojiText(
    this.text, {
    super.key,
    required this.style,
    this.emojiSize,
    this.trailing,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle style;
  final double? emojiSize;

  /// Espace réservé en fin de texte (l'heure et les coches de la bulle viennent s'y poser).
  final InlineSpan? trailing;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(emojiCatalogProvider).valueOrNull;
    final size = emojiSize ?? (style.fontSize ?? 16) * 1.3;
    return Text.rich(
      TextSpan(style: style, children: [...emojiSpans(text, catalog, size), if (trailing != null) trailing!]),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

List<InlineSpan> emojiSpans(String text, EmojiCatalog? catalog, double size) {
  if (catalog == null) return [TextSpan(text: text)];
  final spans = <InlineSpan>[];
  final buffer = StringBuffer();
  void flush() {
    if (buffer.isEmpty) return;
    spans.add(TextSpan(text: buffer.toString()));
    buffer.clear();
  }

  for (final cluster in text.characters) {
    final key = catalog.keyFor(cluster);
    if (key == null) {
      buffer.write(cluster);
      continue;
    }
    flush();
    spans.add(WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Image.asset(
          EmojiCatalog.assetPath(key),
          width: size,
          height: size,
          cacheWidth: (size * 3).round(),
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          excludeFromSemantics: true,
        ),
      ),
    ));
  }
  flush();
  return spans;
}
