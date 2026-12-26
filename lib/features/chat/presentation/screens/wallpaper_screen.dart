import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../services/wallpaper_store.dart';

/// Fond d'écran des discussions : dégradés intégrés, images à télécharger, et réglage du voile.
class WallpaperScreen extends ConsumerWidget {
  const WallpaperScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wallpaperProvider);
    final controller = ref.read(wallpaperProvider.notifier);
    final items = state.all;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0D),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101014),
        foregroundColor: Colors.white,
        title: Text('Fond d’écran', style: exo(18, FontWeight.w600)),
      ),
      body: Column(
        children: [
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(state.error!, style: exo(13.5, FontWeight.w400, color: Palette.flame)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                Text('Voile', style: exo(15, FontWeight.w500)),
                Expanded(
                  child: Slider(
                    value: state.dim.clamp(0.0, 0.8).toDouble(),
                    max: 0.8,
                    activeColor: Palette.flame,
                    onChanged: controller.setDim,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.62,
              ),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final w = items[i];
                final selected = w.id == state.selectedId;
                final busy = state.downloading.contains(w.id);
                return GestureDetector(
                  onTap: () => w.isImage && !w.downloaded ? controller.download(w) : controller.select(w.id),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: w.downloaded
                            ? Image.file(File(w.localPath!), fit: BoxFit.cover)
                            : w.thumbUrl != null
                                ? CachedNetworkImage(imageUrl: w.thumbUrl!, fit: BoxFit.cover)
                                : const ColoredBox(color: Palette.darkBackground),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: selected ? Palette.flame : const Color(0x22FFFFFF), width: selected ? 2.5 : 1),
                        ),
                      ),
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 8,
                        child: Text(w.title, style: exo(12.5, FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      if (busy) const Center(child: CircularProgressIndicator(strokeWidth: 2, color: Palette.flame)),
                      if (w.isImage && !w.downloaded && !busy)
                        const Center(child: Icon(Icons.download_rounded, color: Colors.white, size: 28)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
