import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// La peau de la bulle : l'image 3D fournie, dont le fond est transparent et l'intérieur rendu translucide
/// (le liseré irisé reste, le fond d'écran se voit au travers). Générée à partir de l'image Pngtree, voir
/// `assets/images/chat/bubble_skin.png` (220 × 167 px, soit 73 × 56 dp à 3x).
class BubbleSkin {
  static Future<ui.Image>? _loading;

  static Future<ui.Image> load() => _loading ??= () async {
        final data = await rootBundle.load('assets/images/chat/bubble_skin.png');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        return (await codec.getNextFrame()).image;
      }();

  /// L'image est au 3x.
  static const double pixelsPerDp = 3;

  /// Zone qui s'étire, en pixels de l'image : 50 px de coin à gauche et en haut, la queue (70 px à droite,
  /// 71 px en bas) reste à sa taille.
  static const Rect center = Rect.fromLTRB(50, 50, 150, 96);

  /// Hauteur de la queue sous le corps de la bulle, en dp (27 px).
  static const double tail = 9;
  static const double minWidth = 40;
  static const double minHeight = 41;
}

class GlassBubble extends StatefulWidget {
  const GlassBubble({super.key, required this.fromMe, required this.child});

  /// Envoyé : queue à droite, couleurs un peu atténuées. Reçu : queue à gauche, couleurs plus calmes.
  final bool fromMe;
  final Widget child;

  @override
  State<GlassBubble> createState() => _GlassBubbleState();
}

class _GlassBubbleState extends State<GlassBubble> {
  ui.Image? _skin;

  @override
  void initState() {
    super.initState();
    BubbleSkin.load().then((image) {
      if (mounted) setState(() => _skin = image);
    });
  }

  static ColorFilter _saturation(double s) => ColorFilter.matrix(<double>[
        0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0,
        0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0,
        0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0,
        0, 0, 0, 1, 0,
      ]);

  static final ColorFilter _sent = _saturation(0.8);
  static final ColorFilter _received = _saturation(0.35);

  @override
  Widget build(BuildContext context) {
    final skin = _skin;
    return CustomPaint(
      painter: skin == null
          ? null
          : _BubblePainter(skin, mirrored: !widget.fromMe, filter: widget.fromMe ? _sent : _received),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: BubbleSkin.minWidth, minHeight: BubbleSkin.minHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8 + BubbleSkin.tail),
          child: widget.child,
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(this.image, {required this.mirrored, required this.filter});

  final ui.Image image;
  final bool mirrored;
  final ColorFilter filter;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (mirrored) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.scale(1 / BubbleSkin.pixelsPerDp);
    final destination =
        Rect.fromLTWH(0, 0, size.width * BubbleSkin.pixelsPerDp, size.height * BubbleSkin.pixelsPerDp);
    canvas.drawImageNine(
      image,
      BubbleSkin.center,
      destination,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = filter,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.image != image || old.mirrored != mirrored || old.filter != filter;
}
