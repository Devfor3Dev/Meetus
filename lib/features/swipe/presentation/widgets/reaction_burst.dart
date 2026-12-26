import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../../../core/animation/motion.dart';
import '../../../../core/constants/app_assets.dart';
import '../../domain/swipe_models.dart';

enum BurstKind {
  like(AppAssets.popLike),
  pass(AppAssets.popPass),
  superLike(AppAssets.popSuper),
  boost(AppAssets.popBoost),
  rewind(AppAssets.popRewind);

  const BurstKind(this.asset);

  final String asset;

  static BurstKind fromDecision(SwipeDecision decision) => switch (decision) {
        SwipeDecision.like => BurstKind.like,
        SwipeDecision.pass => BurstKind.pass,
        SwipeDecision.superLike => BurstKind.superLike,
      };
}

/// Animation jouée au milieu de l'écran à chaque swipe ou appui sur un bouton : cœur, croix, étoile,
/// éclair ou flèche selon l'action. Elle ne capte aucun geste.
///
/// Le parent la pilote avec une `GlobalKey<ReactionBurstState>` : `key.currentState?.play(kind)`.
/// Si une animation est déjà en cours, la nouvelle repart de zéro. Avec « réduire les animations »,
/// rien n'est joué.
class ReactionBurst extends StatefulWidget {
  const ReactionBurst({super.key});

  @override
  State<ReactionBurst> createState() => ReactionBurstState();
}

class ReactionBurstState extends State<ReactionBurst> with SingleTickerProviderStateMixin {
  static const double size = 150;

  late final AnimationController _controller = AnimationController(vsync: this);
  BurstKind? _kind;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    // Charge les cinq fichiers tout de suite : le premier swipe ne doit pas attendre le disque.
    for (final kind in BurstKind.values) {
      AssetLottie(kind.asset).load().then<void>((_) {}, onError: (Object _) {});
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void play(BurstKind kind) {
    if (!mounted || Motion.reduced(context)) return;
    setState(() {
      _kind = kind;
      _run++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    if (kind == null) return const SizedBox.shrink();

    return IgnorePointer(
      child: ExcludeSemantics(
        child: Center(
          child: SizedBox(
            width: size,
            height: size,
            child: Lottie.asset(
              kind.asset,
              key: ValueKey<int>(_run),
              controller: _controller,
              repeat: false,
              fit: BoxFit.contain,
              onLoaded: (composition) {
                _controller
                  ..duration = composition.duration
                  ..forward(from: 0).whenComplete(() {
                    if (mounted) setState(() => _kind = null);
                  });
              },
              errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
