import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'asset_lookup.dart';

/// Icône rangée dans `assets/icons/`, en `.svg` ou en `.png`, trouvée par son nom.
/// [fallback] s'affiche tant que le fichier n'existe pas.
class AssetIcon extends StatelessWidget {
  const AssetIcon({
    super.key,
    required this.name,
    required this.fallback,
    this.size = 40,
    this.directory = 'assets/icons',
  });

  final String name;
  final Widget fallback;
  final double size;
  final String directory;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: FutureBuilder<String?>(
        future: AssetLookup.find(directory, name, const ['svg', 'png', 'webp']),
        builder: (context, snapshot) {
          final path = snapshot.data;
          if (path == null) return Center(child: fallback);
          if (path.endsWith('.svg')) {
            return SvgPicture.asset(path, width: size, height: size, fit: BoxFit.contain);
          }
          return Image.asset(
            path,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => Center(child: fallback),
          );
        },
      ),
    );
  }
}
