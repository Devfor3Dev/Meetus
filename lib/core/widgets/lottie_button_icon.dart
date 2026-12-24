import 'package:dotlottie_flutter/dotlottie_flutter.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../animation/motion.dart';
import 'asset_lookup.dart';
import 'lottie_asset.dart';

/// Icône de bouton animée : elle joue une fois chaque fois que [trigger] augmente (le parent l'incrémente au
/// toucher). Cherche `nom.lottie` ou `nom.json` dans `assets/lottie/`.
///
/// Le lottie doit montrer son ÉTAT DE REPOS à la première image : c'est ce qu'on voit tant qu'on ne touche pas le bouton.
/// Tant que le fichier manque, l'icône Material de repli fait un petit rebond à la place, pour que le bouton réponde déjà.
class LottieButtonIcon extends StatefulWidget {
  const LottieButtonIcon({
    super.key,
    required this.name,
    required this.fallbackIcon,
    required this.color,
    this.size = 28,
    this.trigger = 0,
  });

  final String name;
  final IconData fallbackIcon;
  final Color color;
  final double size;
  final int trigger;

  @override
  State<LottieButtonIcon> createState() => _LottieButtonIconState();
}

class _LottieButtonIconState extends State<LottieButtonIcon>
    with TickerProviderStateMixin {
  late final AnimationController _lottie = AnimationController(vsync: this);
  late final AnimationController _bounce = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 320));
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
        tween: Tween<double>(begin: 1, end: 1.3)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 40),
    TweenSequenceItem(
        tween: Tween<double>(begin: 1.3, end: 1)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 60),
  ]).animate(_bounce);
  late final Future<String?> _path = AssetLookup.find(
      LottieAsset.directory, widget.name, const ['lottie', 'json']);
  bool _loaded = false;
  bool _dotLottieFailed = false;

  @override
  void didUpdateWidget(LottieButtonIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && !Motion.reduced(context)) {
      if (_loaded) {
        _lottie.forward(from: 0);
      } else {
        _bounce.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _lottie.dispose();
    _bounce.dispose();
    super.dispose();
  }

  Widget _fallback() {
    return ScaleTransition(
      scale: _scale,
      child: Icon(widget.fallbackIcon, size: widget.size, color: widget.color),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: FutureBuilder<String?>(
        future: _path,
        builder: (context, snapshot) {
          final path = snapshot.data;
          if (path == null) return _fallback();
          if (path.endsWith('.lottie')) {
            if (widget.trigger == 0 ||
                _dotLottieFailed ||
                Motion.reduced(context)) return _fallback();
            return DotLottieView(
              key: ValueKey('${widget.name}:${widget.trigger}'),
              sourceType: 'asset',
              source: path.replaceFirst('assets/', ''),
              autoplay: true,
              loop: false,
              width: widget.size.round(),
              height: widget.size.round(),
              fit: BoxFit.contain,
              onLoadError: () {
                if (mounted) {
                  setState(() => _dotLottieFailed = true);
                }
              },
            );
          }
          return Lottie.asset(
            path,
            controller: _lottie,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.contain,
            onLoaded: (composition) {
              _lottie.duration = composition.duration;
              _loaded = true;
            },
            errorBuilder: (context, error, stackTrace) => _fallback(),
          );
        },
      ),
    );
  }
}
