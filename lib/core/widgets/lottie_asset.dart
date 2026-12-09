import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../animation/motion.dart';

/// Animation Lottie rangée dans `assets/lottie/`, trouvée par son nom, sans extension.
///
/// Dépose `nom.lottie` ou `nom.json` : le premier qui existe est utilisé. Tant que le
/// fichier manque, ou s'il est illisible, [fallback] prend la place pour que
/// l'écran reste correct et que la mise en page ne bouge pas.
class LottieAsset extends StatelessWidget {
  const LottieAsset({
    super.key,
    required this.name,
    required this.fallback,
    this.width,
    this.height,
    this.repeat = true,
    this.fit = BoxFit.contain,
  });

  static const String directory = 'assets/lottie';

  final String name;
  final Widget fallback;
  final double? width;
  final double? height;
  final bool repeat;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final animate = !Motion.reduced(context);
    final jsonPath = '$directory/$name.json';
    final lottiePath = '$directory/$name.lottie';

    return Lottie.asset(
      jsonPath,
      width: width,
      height: height,
      fit: fit,
      repeat: repeat,
      animate: animate,
      errorBuilder: (context, error, stackTrace) {
        return Lottie.asset(
          lottiePath,
          width: width,
          height: height,
          fit: fit,
          repeat: repeat,
          animate: animate,
          errorBuilder: (context, error, stackTrace) =>
              SizedBox(width: width, height: height, child: Center(child: fallback)),
        );
      },
    );
  }
}
