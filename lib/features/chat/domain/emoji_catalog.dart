import 'dart:convert';

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class EmojiEntry {
  const EmojiEntry(this.glyph, this.key);

  final String glyph;
  final String key;
}

class EmojiGroup {
  const EmojiGroup(this.name, this.items);

  final String name;
  final List<EmojiEntry> items;
}

/// Les emoji viennent de Fluent Emoji 3D (Microsoft, licence MIT), pas de la police du téléphone.
/// Chaque emoji est une image `assets/emoji/<points de code>.webp`, listée par catégorie dans `index.json`.
class EmojiCatalog {
  EmojiCatalog._(this.groups, this._byGlyph);

  final List<EmojiGroup> groups;
  final Map<String, String> _byGlyph;

  static Future<EmojiCatalog> load() async {
    final raw = jsonDecode(await rootBundle.loadString('assets/emoji/index.json')) as Map<String, dynamic>;
    final byGlyph = <String, String>{};
    final groups = <EmojiGroup>[];
    for (final g in raw['groups'] as List) {
      final items = <EmojiEntry>[];
      for (final i in (g as Map)['items'] as List) {
        final glyph = (i as Map)['e'] as String;
        final key = i['k'] as String;
        items.add(EmojiEntry(glyph, key));
        byGlyph[glyph] = key;
        byGlyph[glyph.replaceAll('\uFE0F', '')] = key;
      }
      groups.add(EmojiGroup(g['name'] as String, items));
    }
    return EmojiCatalog._(groups, byGlyph);
  }

  String? keyFor(String cluster) => _byGlyph[cluster] ?? _byGlyph[cluster.replaceAll('\uFE0F', '')];

  static String assetPath(String key) => 'assets/emoji/$key.webp';

  /// Message fait uniquement d'emoji (6 au plus) : on les affiche en grand, sans bulle.
  bool isEmojiOnly(String text) {
    final clusters = text.characters.where((c) => c.trim().isNotEmpty).toList();
    if (clusters.isEmpty || clusters.length > 6) return false;
    return clusters.every((c) => keyFor(c) != null);
  }
}

final emojiCatalogProvider = FutureProvider<EmojiCatalog>((ref) => EmojiCatalog.load());
