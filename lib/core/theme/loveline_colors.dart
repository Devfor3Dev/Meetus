import 'package:flutter/material.dart';

import 'palette.dart';

/// Couleurs sémantiques qui ne sont pas gérés par ColorScheme.
///
/// On les lit avec `Theme.of(context).extension<LovelineColors>()!`.
@immutable
class LovelineColors extends ThemeExtension<LovelineColors> {
  const LovelineColors({
    required this.cta,
    required this.onCta,
    required this.accent,
    required this.focusRing,
    required this.superLike,
    required this.online,
    required this.glowPrimary,
    required this.glowPrimaryAlpha,
    required this.glowSecondary,
    required this.glowSecondaryAlpha,
    required this.glass,
    required this.glassBorder,
  });

  final LinearGradient cta;
  final Color onCta;
  final Color accent;
  final Color focusRing;
  final Color superLike;
  final Color online;

  /// Tache principale de la lueur et son opacité au point le plus intense.
  final Color glowPrimary;
  final double glowPrimaryAlpha;

  /// Reflet plus clair, plus petit et plus décalé.
  final Color glowSecondary;
  final double glowSecondaryAlpha;

  /// Surface translucide posée sur la lueur (cartes, bandeaux) et son contour.
  final Color glass;
  final Color glassBorder;

  static const LinearGradient _ctaGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Palette.ctaStart, Palette.ctaEnd],
  );

  static const LovelineColors dark = LovelineColors(
    cta: _ctaGradient,
    onCta: Colors.white,
    accent: Palette.flame,
    focusRing: Colors.white,
    superLike: Palette.superLike,
    online: Palette.online,
    glowPrimary: Palette.glowWine,
    glowPrimaryAlpha: 0.22,
    glowSecondary: Palette.glowFlame,
    glowSecondaryAlpha: 0.12,
    glass: Color(0x0FFFFFFF),
    glassBorder: Color(0x1AFFFFFF),
  );

  static const LovelineColors light = LovelineColors(
    cta: _ctaGradient,
    onCta: Colors.white,
    accent: Palette.lightPrimary,
    focusRing: Palette.lightText,
    superLike: Palette.superLike,
    online: Palette.online,
    glowPrimary: Palette.glowLightPrimary,
    glowPrimaryAlpha: 0.20,
    glowSecondary: Palette.glowLightSecondary,
    glowSecondaryAlpha: 0.34,
    glass: Color(0xB3FFFFFF),
    glassBorder: Color(0x268C6B77),
  );

  @override
  LovelineColors copyWith({
    LinearGradient? cta,
    Color? onCta,
    Color? accent,
    Color? focusRing,
    Color? superLike,
    Color? online,
    Color? glowPrimary,
    double? glowPrimaryAlpha,
    Color? glowSecondary,
    double? glowSecondaryAlpha,
    Color? glass,
    Color? glassBorder,
  }) {
    return LovelineColors(
      cta: cta ?? this.cta,
      onCta: onCta ?? this.onCta,
      accent: accent ?? this.accent,
      focusRing: focusRing ?? this.focusRing,
      superLike: superLike ?? this.superLike,
      online: online ?? this.online,
      glowPrimary: glowPrimary ?? this.glowPrimary,
      glowPrimaryAlpha: glowPrimaryAlpha ?? this.glowPrimaryAlpha,
      glowSecondary: glowSecondary ?? this.glowSecondary,
      glowSecondaryAlpha: glowSecondaryAlpha ?? this.glowSecondaryAlpha,
      glass: glass ?? this.glass,
      glassBorder: glassBorder ?? this.glassBorder,
    );
  }

  @override
  LovelineColors lerp(ThemeExtension<LovelineColors>? other, double t) {
    if (other is! LovelineColors) return this;
    return LovelineColors(
      cta: LinearGradient.lerp(cta, other.cta, t) ?? cta,
      onCta: Color.lerp(onCta, other.onCta, t) ?? onCta,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      focusRing: Color.lerp(focusRing, other.focusRing, t) ?? focusRing,
      superLike: Color.lerp(superLike, other.superLike, t) ?? superLike,
      online: Color.lerp(online, other.online, t) ?? online,
      glowPrimary: Color.lerp(glowPrimary, other.glowPrimary, t) ?? glowPrimary,
      glowPrimaryAlpha: glowPrimaryAlpha + (other.glowPrimaryAlpha - glowPrimaryAlpha) * t,
      glowSecondary: Color.lerp(glowSecondary, other.glowSecondary, t) ?? glowSecondary,
      glowSecondaryAlpha:
          glowSecondaryAlpha + (other.glowSecondaryAlpha - glowSecondaryAlpha) * t,
      glass: Color.lerp(glass, other.glass, t) ?? glass,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t) ?? glassBorder,
    );
  }
}
