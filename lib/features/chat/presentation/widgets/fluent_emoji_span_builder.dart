import 'package:extended_text_library/extended_text_library.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../domain/emoji_catalog.dart';

/// Fait afficher les emoji du champ de saisie avec les images Fluent 3D, comme dans les bulles.
///
/// Le texte du champ reste de l'Unicode normal (copier, coller, supprimer, curseur marchent) : chaque emoji
/// est montré par une `ImageSpan` qui garde son texte réel dans `actualText`.
class FluentEmojiSpanBuilder extends SpecialTextSpanBuilder {
  FluentEmojiSpanBuilder(this.catalog);

  final EmojiCatalog catalog;

  @override
  TextSpan build(String data, {TextStyle? textStyle, SpecialTextGestureTapCallback? onTap}) {
    if (data.isEmpty) return TextSpan(text: '', style: textStyle);
    final size = (textStyle?.fontSize ?? 16) * 1.35;
    final spans = <InlineSpan>[];
    final buffer = StringBuffer();
    var index = 0;

    void flush() {
      if (buffer.isEmpty) return;
      spans.add(TextSpan(text: buffer.toString(), style: textStyle));
      buffer.clear();
    }

    for (final cluster in data.characters) {
      final key = catalog.keyFor(cluster);
      if (key == null) {
        buffer.write(cluster);
      } else {
        flush();
        spans.add(ImageSpan(
          AssetImage(EmojiCatalog.assetPath(key)),
          imageWidth: size,
          imageHeight: size,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          start: index,
          actualText: cluster,
          fit: BoxFit.contain,
        ));
      }
      index += cluster.length;
    }
    flush();
    return TextSpan(children: spans, style: textStyle);
  }

  @override
  SpecialText? createSpecialText(
    String flag, {
    TextStyle? textStyle,
    SpecialTextGestureTapCallback? onTap,
    required int index,
  }) =>
      null;
}
