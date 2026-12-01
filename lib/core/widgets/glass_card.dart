import 'package:flutter/material.dart';

import '../theme/loveline_colors.dart';

/// Surface translucide posée sur la lueur. Sur un fond qui ne varie que
/// doucement, un flou d'arrière-plan ne se verrait pas : un voile blanc à faible
/// opacité et un contour fin suffisent, et coûtent bien moins cher à dessiner.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    this.selected = false,
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool selected;

  /// Teinte d'accent facultative, mélangée au voile (bandeau d'avertissement).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<LovelineColors>()!;
    final fill = tint == null ? colors.glass : Color.alphaBlend(tint!.withAlpha(0x26), colors.glass);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: selected ? theme.colorScheme.primary : colors.glassBorder,
          width: selected ? 2 : 1,
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
