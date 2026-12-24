import 'package:dotlottie_flutter/dotlottie_flutter.dart';
import 'package:flutter/material.dart';

import '../animation/motion.dart';
import '../constants/app_assets.dart';

class DotLottieAsset extends StatefulWidget {
  const DotLottieAsset({
    super.key,
    required this.name,
    required this.fallback,
    this.width,
    this.height,
    this.repeat = true,
    this.fit = BoxFit.contain,
  });

  final String name;
  final Widget fallback;
  final int? width;
  final int? height;
  final bool repeat;
  final BoxFit fit;

  @override
  State<DotLottieAsset> createState() => _DotLottieAssetState();
}

class _DotLottieAssetState extends State<DotLottieAsset> {
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return SizedBox(
        width: widget.width?.toDouble(),
        height: widget.height?.toDouble(),
        child: Center(child: widget.fallback),
      );
    }

    return DotLottieView(
      sourceType: 'asset',
      source: AppAssets.dotLottieSource(widget.name),
      autoplay: !Motion.reduced(context),
      loop: widget.repeat,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      onLoadError: () {
        if (mounted) setState(() => _failed = true);
      },
    );
  }
}
