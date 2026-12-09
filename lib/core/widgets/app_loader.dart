import 'package:flutter/material.dart';

import '../constants/app_assets.dart';
import 'lottie_asset.dart';

/// Indicateur de chargement animé avec le Lottie [AppAssets.lottieLoader].
class AppLoader extends StatelessWidget {
  const AppLoader({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: LottieAsset(
        name: AppAssets.lottieLoader,
        fallback: SizedBox(
          width: size * 0.6,
          height: size * 0.6,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }
}
