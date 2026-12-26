import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/animation/motion.dart';
import '../../../../core/di/injection.dart';
import '../../application/swipe_controller.dart';
import '../../data/media_cache.dart';
import '../../domain/swipe_deck.dart';
import '../../domain/swipe_models.dart';
import 'card_player.dart';
import 'profile_sheet.dart';
import 'reaction_burst.dart';
import 'report_sheet.dart';
import 'swipe_card.dart';
import 'video_pool.dart';

/// La pile de cartes. Une seule carte est visible, la suivante attend dessous, déjà préparée.
///
/// La carte garde sa place : elle ne se déplace pas, elle s'incline autour d'un point fixe (le milieu de
/// son bord bas) en suivant le doigt, un peu comme les statuts WhatsApp. Plus le doigt s'éloigne,
/// plus elle penche. Au relâchement, soit elle revient droite avec un ressort, soit elle part en finissant
/// de basculer et en s'effaçant, et la suivante est déjà là. Glisser vers le haut ouvre la fiche.
/// Pas de teinte ni de mot pendant le geste.
///
/// Les décodeurs vidéo sont plafonnés à trois par le `VideoPool` : la carte courante, la suivante (déjà initialisée,
/// calée sur sa première image) et celle qu'on vient de swiper (en pause, pour un Retour instantané). Les quatre
/// profils d'après ont leur vidéo téléchargée sur le disque, sans décodeur : on ne télécharge pas à la volée quand on swipe vite.
class SwipeDeckView extends ConsumerStatefulWidget {
  const SwipeDeckView({super.key, required this.onOpenFilters, required this.onReaction});

  final VoidCallback onOpenFilters;

  /// Appelé à chaque décision acceptée (geste ou bouton), pour lancer l'animation au centre de l'écran.
  final ValueChanged<BurstKind> onReaction;

  @override
  ConsumerState<SwipeDeckView> createState() => SwipeDeckViewState();
}

class SwipeDeckViewState extends ConsumerState<SwipeDeckView>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const Duration _exitDuration = Duration(milliseconds: 260);
  /// Photos préchargées en mémoire d'image.
  static const int _prefetchImages = 3;

  /// Vidéos téléchargées sur le disque à l'avance (sans décodeur). Montez à 5 si la data n'est pas un souci.
  static const int _prefetchVideos = 4;

  /// Radians d'inclinaison pour une largeur d'écran parcourue par le doigt.
  static const double _gain = 0.9;

  /// Inclinaison maximale pendant le geste, environ 18°.
  static const double _maxDragAngle = 0.32;

  /// Inclinaison atteinte à la sortie, environ 40°. La carte s'efface entre les deux.
  static const double _exitAngle = 0.70;

  /// Distance du doigt (en part de la largeur) au-delà de laquelle le relâchement valide le choix.
  static const double _commitShare = 0.28;

  /// Angle en radians. Contrôleur sans bornes : il passe de la main du doigt au ressort sans à-coup.
  late final AnimationController _angle = AnimationController.unbounded(vsync: this);
  late final AnimationController _enter = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 200), value: 1);
  late final MediaCache _cache = getIt<MediaCache>();
  late final VideoPool _pool = VideoPool(cache: _cache);
  FeedItem? _currentItem;
  FeedItem? _previousItem;

  SwipeDecision? _exiting;
  double _dx = 0;
  double _width = 1;
  bool _sheetOpen = false;
  int? _currentId;

  SwipeController get _controller => ref.read(swipeControllerProvider.notifier);

  CardPlayer? get _currentPlayer => _pool.peek(_currentItem?.profile.lead);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onDeck(ref.read(swipeControllerProvider).deck, initial: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pool.dispose();
    _angle.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final player = _currentPlayer;
    if (state == AppLifecycleState.resumed) {
      if (!_sheetOpen) player?.activate();
    } else {
      player?.deactivate();
    }
  }

  // --- Lecteurs et préchargement ------------------------------------------------------------

  CardPlayer? _playerFor(FeedItem item) {
    final lead = item.profile.lead;
    if (!lead.isVideo) return null;
    return _pool.playerFor(
      lead,
      onEvent: (type, payload) => _controller.track(type, item, payload: payload),
    );
  }

  void _onDeck(SwipeDeck deck, {bool initial = false}) {
    // Pendant que la fiche est ouverte, elle se sert des décodeurs : on ne touche pas à la fenêtre.
    if (_sheetOpen) return;

    final current = deck.current;
    final next = deck.next;
    final newId = current?.profile.id;
    final changed = newId != _currentId;

    if (changed) {
      final old = _currentItem;
      _currentPlayer?.deactivate();
      if (old != null && old.profile.id != newId) _previousItem = old;
      // Un Retour ramène la carte précédente : elle redevient la courante, plus la « précédente ».
      if (_previousItem?.profile.id == newId) _previousItem = null;
      _currentId = newId;
      _currentItem = current;
    }

    // Fenêtre glissante : courante, suivante, précédente. Tout le reste libère son décodeur.
    _pool.window(
      current: current?.profile.lead,
      next: next?.profile.lead,
      previous: _previousItem?.profile.lead,
    );
    if (next != null) unawaited(_playerFor(next)?.prepare());

    if (changed && current != null) {
      _controller.markShown();
      _playerFor(current)?.activate();
      // Un profil qui apparaît sans que la personne ait décidé (retour, chargement, blocage) s'affiche en fondu.
      if (_exiting == null && !initial) {
        _enter.value = 0;
        unawaited(_enter.forward());
      }
    }

    // Téléchargement à l'avance : sur le disque seulement, aucun décodeur n'est réservé.
    _cache.prefetchAll([
      for (final item in deck.upcoming(_prefetchVideos))
        if (item.profile.lead.isVideo) item.profile.lead.url,
    ]);
    for (final item in deck.upcoming(_prefetchImages)) {
      final poster = item.profile.lead.posterUrl;
      if (poster != null && poster.isNotEmpty && mounted) {
        unawaited(precacheImage(CachedNetworkImageProvider(poster), context).catchError((Object _) {}));
      }
    }
  }

  // --- Décisions ------------------------------------------------------------------------------

  /// Fait partir la carte courante. Appelé par le geste et par les boutons « Passer », « J'aime » et « Super like ».
  Future<void> triggerDecision(SwipeDecision decision) async {
    if (_exiting != null || _sheetOpen) return;
    final item = ref.read(swipeControllerProvider).deck.current;
    if (item == null) return;

    // Le super like doit d'abord être accepté par le serveur (quota, abonnement) : tant qu'il ne l'est pas, la carte reste.
    if (decision == SwipeDecision.superLike && !await _controller.trySuperLike()) return;
    if (!mounted) return;

    widget.onReaction(BurstKind.fromDecision(decision));
    HapticFeedback.mediumImpact();
    _angle.stop();
    setState(() => _exiting = decision);

    // Le super like part à droite, comme un like.
    final target = decision == SwipeDecision.pass ? -_exitAngle : _exitAngle;
    if (Motion.reduced(context)) {
      _angle.value = target;
    } else {
      await _angle.animateTo(target, duration: _exitDuration, curve: Motion.out);
    }
    if (!mounted) return;

    // On redresse la carte AVANT d'avancer : les deux changements partent dans la même image,
    // la carte suivante apparaît sans clignoter.
    _angle.value = 0;
    _enter.value = 1;
    _dx = 0;
    await _controller.decide(decision);
    if (mounted) setState(() => _exiting = null);
  }

  // --- Geste ----------------------------------------------------------------------------------

  void _onDragStart(DragStartDetails _) {
    if (_exiting != null) return;
    _angle.stop();
    // Si la carte revenait encore en place, on reprend depuis son inclinaison du moment.
    _dx = _angle.value / _gain * _width;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_exiting != null || _sheetOpen) return;
    _dx += details.delta.dx;
    _angle.value = (_dx / _width * _gain).clamp(-_maxDragAngle, _maxDragAngle).toDouble();
  }

  void _onDragEnd(DragEndDetails details) {
    if (_exiting != null) return;
    final velocity = details.primaryVelocity ?? 0;
    final far = _dx.abs() > _width * _commitShare;
    final fast = velocity.abs() > 900;
    final dx = _dx;
    _dx = 0;
    if (!far && !fast) {
      _springBack(velocity);
      return;
    }
    final rightward = (far ? dx : velocity) > 0;
    unawaited(triggerDecision(rightward ? SwipeDecision.like : SwipeDecision.pass));
  }

  void _springBack(double pixelsPerSecond) {
    const spring = SpringDescription(mass: 1, stiffness: 300, damping: 22);
    final velocity = pixelsPerSecond / _width * _gain;
    unawaited(_angle.animateWith(SpringSimulation(spring, _angle.value, 0, velocity)));
  }

  // --- Fiche, signalement, blocage ------------------------------------------------------------

  Future<void> openProfile() async {
    final item = ref.read(swipeControllerProvider).deck.current;
    if (item == null || _sheetOpen || _exiting != null) return;
    _sheetOpen = true;
    // La carte se met en pause et rend les décodeurs de la suivante et de la précédente à la fiche.
    // La vidéo de tête reste dans le pool : la première page de la fiche la reprend telle quelle.
    _currentPlayer?.deactivate();
    _pool.window(current: item.profile.lead);
    final openedAt = DateTime.now();

    final result = await showProfileSheet(context, item: item, cache: _cache, pool: _pool);

    _sheetOpen = false;
    _controller.track('profile_open', item, payload: {
      'dwell_ms': DateTime.now().difference(openedAt).inMilliseconds.clamp(0, 3600000).toInt()
    });
    if (!mounted) return;
    _onDeck(ref.read(swipeControllerProvider).deck);
    _currentPlayer?.activate();
    switch (result) {
      case ProfileSheetResult.like:
        await triggerDecision(SwipeDecision.like);
      case ProfileSheetResult.pass:
        await triggerDecision(SwipeDecision.pass);
      case ProfileSheetResult.superLike:
        await triggerDecision(SwipeDecision.superLike);
      case null:
        break;
    }
  }

  Future<void> _report() async {
    final item = ref.read(swipeControllerProvider).deck.current;
    if (item == null) return;
    final reason = await showReportSheet(context, name: item.profile.firstName);
    if (reason != null && mounted) await _controller.reportCurrent(reason);
  }

  Future<void> _block() async {
    final item = ref.read(swipeControllerProvider).deck.current;
    if (item == null) return;
    if (await confirmBlock(context, name: item.profile.firstName) && mounted) {
      await _controller.blockCurrent();
    }
  }

  void _onMenu(CardMenuAction action) {
    switch (action) {
      case CardMenuAction.report:
        unawaited(_report());
      case CardMenuAction.block:
        unawaited(_block());
      case CardMenuAction.filters:
        widget.onOpenFilters();
      case CardMenuAction.sound:
        _currentPlayer?.toggleMute();
    }
  }

  // --- Affichage ------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final deck = ref.watch(swipeControllerProvider.select((s) => s.deck));
    ref.listen<SwipeDeck>(swipeControllerProvider.select((s) => s.deck), (previous, next) => _onDeck(next));

    final current = deck.current;
    if (current == null) return const SizedBox.shrink();
    final next = deck.next;

    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth <= 0 ? 1 : constraints.maxWidth;
        return GestureDetector(
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragCancel: () {
            if (_exiting == null) _springBack(0);
          },
          onHorizontalDragEnd: _onDragEnd,
          onVerticalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0) < -700) unawaited(openProfile());
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (next != null)
                KeyedSubtree(
                  key: ValueKey<int>(next.profile.id),
                  child: SwipeCard(
                      item: next, player: _playerFor(next), onOpenProfile: () {}, onMenu: (_) {}),
                ),
              Semantics(
                customSemanticsActions: {
                  const CustomSemanticsAction(label: 'J’aime'): () =>
                      unawaited(triggerDecision(SwipeDecision.like)),
                  const CustomSemanticsAction(label: 'Passer'): () =>
                      unawaited(triggerDecision(SwipeDecision.pass)),
                  const CustomSemanticsAction(label: 'Voir le profil complet'): () =>
                      unawaited(openProfile()),
                },
                child: AnimatedBuilder(
                  key: ValueKey<int>(current.profile.id),
                  animation: Listenable.merge([_angle, _enter]),
                  builder: (context, child) {
                    final angle = _angle.value;
                    // La carte ne s'efface qu'une fois le choix validé, entre 18° et 40°.
                    final fade = _exiting == null
                        ? 1.0
                        : 1 - ((angle.abs() - _maxDragAngle) / (_exitAngle - _maxDragAngle)).clamp(0.0, 1.0);
                    return Opacity(
                      opacity: (fade * _enter.value).clamp(0.0, 1.0).toDouble(),
                      child: Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.rotationZ(angle),
                        child: child,
                      ),
                    );
                  },
                  child: SwipeCard(
                    item: current,
                    player: _playerFor(current),
                    onOpenProfile: () => unawaited(openProfile()),
                    onMenu: _onMenu,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
