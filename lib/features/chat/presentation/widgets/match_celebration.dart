import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/animation/motion.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/storage/auth_session_store.dart';
import '../../../profile_setup/domain/gender.dart';
import '../../../swipe/application/swipe_controller.dart';
import '../../../swipe/presentation/widgets/media_surface.dart';
import '../../../swipe/presentation/widgets/profile_placeholder.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../application/chat_providers.dart';
import '../../services/sound_service.dart';
import 'glitch_transition.dart';

/// Le match, en trois temps :
/// 1. l'effet glitch de votre première vidéo (0,55 s) ;
/// 2. un écran noir, rien du tout, pendant 2 secondes ;
/// 3. la musique démarre et l'animation tourne en boucle avec elle, jusqu'à ce que la personne touche un bouton.
///
/// L'animation est **la vidéo d'origine** (`assets/video/match_animation.mp4`, 4,9 s, bouclée sans coupure) : le
/// cœur, l'anneau, les confettis, le flash et les rayons sont ceux de la vidéo, tels quels. On en a seulement
/// retiré ce qui change : les deux photos, le titre, le filigrane, la date et le bouton. Par-dessus, l'application
/// pose les vraies photos (la sienne et celle du match, qui suivent la trajectoire mesurée dans la vidéo), le texte
/// et les boutons, calés sur les mêmes positions.
///
/// La chanson est `assets/audio/match_song.mp3` : tant qu'elle manque, la boucle reste silencieuse.
class MatchCelebration extends ConsumerStatefulWidget {
  const MatchCelebration({
    super.key,
    required this.info,
    required this.captureKey,
    required this.onContinue,
    required this.onStartChat,
  });

  final MatchInfo info;

  /// Clé du `RepaintBoundary` de l'écran à capturer pour l'effet glitch.
  final GlobalKey captureKey;
  final VoidCallback onContinue;
  final VoidCallback onStartChat;

  @override
  ConsumerState<MatchCelebration> createState() => _MatchCelebrationState();
}

enum _Phase { glitch, black, show }

/// Repères de la vidéo (pixels de la vidéo d'origine, 398 × 642).
abstract final class _Video {
  static const double width = 398;
  static const double height = 642;

  /// 146 images à 30 par seconde : la boucle (les 15 premières images sont reprises en fondu à la fin).
  static const int frames = 146;
  static const int skipped = 15;
  static const int blend = 15;
  static const double seconds = frames / 30;

  static const double avatarY = 309.5;
  static const double avatarRadius = 31;

  /// Trajectoire des deux photos d'origine : (temps d'origine en s, centre gauche, centre droit).
  static const List<List<double>> keys = [
    [0, 178, 220],
    [0.07, 178, 220],
    [0.10, 169, 228],
    [0.13, 157.5, 240],
    [0.17, 150.5, 247],
    [0.20, 145.5, 251.5],
    [0.23, 142.5, 254.5],
    [0.27, 140.5, 256.5],
    [0.30, 139.5, 258.5],
    [0.37, 139, 259],
    [0.60, 139, 259],
    [0.67, 140.5, 257.5],
    [0.73, 143, 254.5],
    [0.77, 146, 252.5],
    [0.80, 150, 248.5],
    [0.83, 156.5, 241],
    [0.87, 168, 230.5],
    [0.90, 178, 220],
    [9, 178, 220],
  ];

  static const double titleSwapFrom = 2.83;
  static const double titleSwapTo = 3.5;
  static const double buttonFrom = 3.23;

  /// Boîtes du texte et du bouton, comme dans la vidéo d'origine.
  static const Rect buttonRect = Rect.fromLTRB(30, 562, 365, 609);
}

class _Pose {
  const _Pose(this.left, this.right, this.second);

  final double left;
  final double right;

  /// 0 : premier texte, 1 : second texte.
  final double second;

  static _Pose lerp(_Pose a, _Pose b, double t) => _Pose(
        ui.lerpDouble(a.left, b.left, t)!,
        ui.lerpDouble(a.right, b.right, t)!,
        ui.lerpDouble(a.second, b.second, t)!,
      );

  /// La pose de la vidéo d'origine à l'instant `t` (secondes).
  static _Pose at(double t) {
    double key(int column) {
      final keys = _Video.keys;
      if (t <= keys.first[0]) return keys.first[column];
      for (var i = 1; i < keys.length; i++) {
        if (t <= keys[i][0]) {
          final span = keys[i][0] - keys[i - 1][0];
          final f = span == 0 ? 1.0 : (t - keys[i - 1][0]) / span;
          return ui.lerpDouble(keys[i - 1][column], keys[i][column], f)!;
        }
      }
      return keys.last[column];
    }

    final raw = ((t - _Video.titleSwapFrom) / (_Video.titleSwapTo - _Video.titleSwapFrom)).clamp(0.0, 1.0);
    return _Pose(key(1), key(2), raw * raw * (3 - 2 * raw));
  }

  /// La pose à l'instant `u` de la boucle, fondu de fin compris.
  static _Pose inLoop(double u) {
    final k = u * 30;
    final base = at((_Video.skipped + k) / 30);
    if (k < _Video.frames - _Video.blend) return base;
    final a = ((k - (_Video.frames - _Video.blend) + 1) / _Video.blend).clamp(0.0, 1.0);
    return lerp(base, at((k - (_Video.frames - _Video.blend)).clamp(0.0, 99.0) / 30), a);
  }
}

class _MatchCelebrationState extends ConsumerState<MatchCelebration> with TickerProviderStateMixin {
  static const Duration _glitchDuration = Duration(milliseconds: 550);
  static const Duration _silence = Duration(seconds: 2);
  static const Color _cream = Color(0xFFFEF5BD);

  late final AnimationController _glitch = AnimationController(vsync: this, duration: _glitchDuration);
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_Video.seconds * 1000).round()),
  );
  late final SoundService _sound = ref.read(soundServiceProvider);
  VideoPlayerController? _video;
  ui.Image? _snapshot;
  _Phase _phase = _Phase.glitch;
  bool _buttons = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_prepareVideo());
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  /// La vidéo se prépare pendant le glitch et le noir : elle est prête quand la musique démarre.
  Future<void> _prepareVideo() async {
    final controller = VideoPlayerController.asset(
      'assets/video/match_animation.mp4',
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _video = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _run() async {
    if (!mounted) return;
    if (!Motion.reduced(context)) {
      try {
        final boundary = widget.captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        _snapshot = await boundary?.toImage(pixelRatio: 1);
      } catch (_) {}
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      await _glitch.forward();
    }
    if (!mounted) return;
    setState(() => _phase = _Phase.black);
    _timer = Timer(_silence, _start);
  }

  Future<void> _start() async {
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    unawaited(_sound.startLoop(SoundService.matchSong));
    final video = _video;
    if (video != null && video.value.isInitialized) {
      await video.seekTo(Duration.zero);
      await video.play();
    }
    if (!mounted) return;
    setState(() => _phase = _Phase.show);
    _clock.addListener(() {
      if (!_buttons && _clock.value * _Video.seconds > _Video.buttonFrom - _Video.skipped / 30) {
        setState(() => _buttons = true);
      }
    });
    unawaited(_clock.repeat());
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_sound.stopLoop());
    _glitch.dispose();
    _clock.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.info.profile.firstName;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'C’est un match avec $name',
      child: Material(
        color: Colors.black,
        child: switch (_phase) {
          _Phase.glitch => GlitchTransition(progress: _glitch, snapshot: _snapshot),
          _Phase.black => const SizedBox.expand(),
          _Phase.show => _show(context),
        },
      ),
    );
  }

  Widget _show(BuildContext context) {
    final profile = widget.info.profile;
    final girl = ref.watch(chatMeProvider).gender == Gender.female;
    final myUrl = ref.watch(myAvatarProvider).valueOrNull;
    final myInitial = (getIt<AuthSessionStore>().currentUser.value?.firstName ?? '?').characters.first;
    final now = DateTime.now();
    final date = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
    final video = _video;

    final Widget mine = myUrl == null
        ? ProfilePlaceholder(profileId: 0, initial: myInitial)
        : CachedNetworkImage(
            imageUrl: myUrl,
            fit: BoxFit.cover,
            errorWidget: (context, _, __) => ProfilePlaceholder(profileId: 0, initial: myInitial),
          );
    final Widget theirs = profile.lead.posterUrl == null
        ? ProfilePlaceholder(profileId: profile.id, initial: profile.firstName)
        : MediaSurface(profile: profile, media: profile.lead);

    return LayoutBuilder(
      builder: (context, box) {
        // La vidéo remplit l'écran (cover) ; on convertit ses pixels en pixels d'écran.
        final s = (box.maxWidth / _Video.width) > (box.maxHeight / _Video.height)
            ? box.maxWidth / _Video.width
            : box.maxHeight / _Video.height;
        final dx = (box.maxWidth - _Video.width * s) / 2;
        final dy = (box.maxHeight - _Video.height * s) / 2;

        Rect place(double left, double top, double width, double height) =>
            Rect.fromLTWH(dx + left * s, dy + top * s, width * s, height * s);

        Widget at(Rect r, Widget child) =>
            Positioned(left: r.left, top: r.top, width: r.width, height: r.height, child: child);

        return Stack(
          fit: StackFit.expand,
          children: [
            if (video != null && video.value.isInitialized)
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: video.value.size.width,
                  height: video.value.size.height,
                  child: VideoPlayer(video),
                ),
              )
            else
              const ColoredBox(color: Color(0xFFFF791D)),
            AnimatedBuilder(
              animation: _clock,
              builder: (context, _) {
                final pose = _Pose.inLoop(_clock.value * _Video.seconds);
                const r = _Video.avatarRadius;

                Widget avatar(double cx, Widget photo) => at(
                      place(cx - r, _Video.avatarY - r, 2 * r, 2 * r),
                      Container(
                        padding: EdgeInsets.all(2.6 * s),
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: _cream),
                        child: ClipOval(child: photo),
                      ),
                    );

                Widget line(double centerY, double fontSize, FontWeight weight, String text, double opacity) => at(
                      place(49, centerY - 20, 300, 40),
                      Opacity(
                        opacity: opacity.clamp(0.0, 1.0),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              text,
                              maxLines: 1,
                              style: exo(fontSize * s, weight, color: _cream, height: 1.1)
                                  .copyWith(fontStyle: FontStyle.italic),
                            ),
                          ),
                        ),
                      ),
                    );

                final name = profile.firstName;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    avatar(pose.left, mine),
                    avatar(pose.right, theirs),
                    line(383, 19, FontWeight.w500, 'Vous avez débloqué', 1 - pose.second),
                    line(412, 31, FontWeight.w700, 'Un nouveau match', 1 - pose.second),
                    line(383, 19, FontWeight.w500, '$name et vous', pose.second),
                    line(412, 31, FontWeight.w700, 'C’est un match !', pose.second),
                    at(
                      place(49, 471, 300, 24),
                      Center(
                        child: Text('— $date —',
                            style: exo(13 * s, FontWeight.w400, color: _cream.withAlpha(0xCC))),
                      ),
                    ),
                    at(
                      place(49, 498, 300, 26),
                      Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            girl ? 'Tu as 24 h pour lui écrire' : '$name a 24 h pour t’écrire',
                            style: exo(14 * s, FontWeight.w500, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            Positioned.fill(
              child: AnimatedOpacity(
                opacity: _buttons ? 1 : 0,
                duration: const Duration(milliseconds: 370),
                child: IgnorePointer(
                  ignoring: !_buttons,
                  child: Stack(
                    children: [
                      if (girl)
                        at(
                          place(_Video.buttonRect.left, 528, _Video.buttonRect.width, 30),
                          Semantics(
                            button: true,
                            label: 'Continuer à swiper',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onContinue,
                              child: Center(
                                child: Text(
                                  'Continuer à swiper',
                                  style: exo(15 * s, FontWeight.w600, color: Colors.white)
                                      .copyWith(decoration: TextDecoration.underline, decorationColor: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                      at(
                        place(_Video.buttonRect.left, _Video.buttonRect.top, _Video.buttonRect.width,
                            _Video.buttonRect.height),
                        Semantics(
                          button: true,
                          label: girl ? 'Écrire à ${profile.firstName}' : 'Continuer à swiper',
                          child: GestureDetector(
                            onTap: girl ? widget.onStartChat : widget.onContinue,
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.circular(_Video.buttonRect.height * s),
                              ),
                              child: Text(
                                girl ? 'Écrire à ${profile.firstName}' : 'Continuer à swiper',
                                style: exo(16 * s, FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
