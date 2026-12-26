import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../services/wallpaper_store.dart';

/// Le fond de la discussion : l'image choisie, avec un voile pour garder le texte lisible, ou noir uni.
class ChatBackground extends ConsumerWidget {
  const ChatBackground({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wallpaperProvider);
    final path = state.selected.localPath;
    if (path == null) return const ColoredBox(color: Palette.darkBackground);
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.file(File(path), fit: BoxFit.cover, gaplessPlayback: true),
        ColoredBox(color: Colors.black.withAlpha((state.dim * 255).round())),
      ],
    );
  }
}
