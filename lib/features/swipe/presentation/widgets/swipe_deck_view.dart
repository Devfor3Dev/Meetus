import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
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
import 'report_sheet.dart';
import 'swipe_card.dart';

/// La pile de cartes. Une seule carte est visible, la suivante attend dessous, déjà préparée.
///
/// La carte NE SUIT PAS le doigt et ne se balade pas dans tous les sens : elle reste en place. Un geste horizontal
/// (ou un bouton) la fait partir sur le côté, à droite pour « j'aime », à gauche pour « passer », puis la suivante
/// est déjà là. Glisser vers le haut ouvre la fiche complète. Pas de teinte ni de mot pendant le geste.
///
/// Seuls deux lecteurs vidéo existent à la fois (la carte courante et la suivante). Les trois profils d'après ont
/// leur média préchargé sur le disque, sans décodeur : on ne télécharge pas à la volée quand on swipe vite.
class SwipeDeckView extends ConsumerStatefulWidget {
  const SwipeDeckView({super.key, required this.onOpenFilters});

  final VoidCallback onOpenFilters;

  @override
  ConsumerState<SwipeDeckView> createState() => SwipeDeckViewState();
}

class SwipeDeckViewState extends ConsumerState<SwipeDeckView>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const Duration _exitDuration = Duration(milliseconds: 240);
  static const int _prefetchAhead = 3;

  late final AnimationController _exit =
      AnimationController(vsync: this, duration: _exitDuration);
  late final AnimationController _enter = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 200), value: 1);
  late final MediaCache _cache = getIt<MediaCache>();
  final Map<int, CardPlayer> _players = {};

  SwipeDecision? _exiting;
  double _dx = 0;
  bool _sheetOpen = false;
  int? _currentId;

  SwipeController get _controller => ref.read(swipeControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        _onDeck(ref.read(swipeControllerProvider).deck, initial: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final player in _players.values) {
      player.dispose();
    }
    _players.clear();
    _exit.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final player = _players[_currentId];
    if (state == AppLifecycleState.resumed) {
      if (!_sheetOpen) player?.activate();
    } else {
      player?.deactivate();
    }
  }

  // --- Lecteurs et préchargement ------------------------------------------------------------

  CardPlayer? _playerFor(FeedItem item) {
    if (!item.profile.lead.isVideo) return null;
    return _players.putIfAbsent(
      item.profile.id,
      () => CardPlayer(
        media: item.profile.lead,
        cache: _cache,
        onEvent: (type, payload) =>
            _controller.track(type, item, payload: payload),
      ),
    );
  }

  void _onDeck(SwipeDeck deck, {bool initial = false}) {
    final current = deck.current;
    final next = deck.next;
    final keep = {
      if (current != null) current.profile.id,
      if (next != null) next.profile.id
    };

    for (final id in _players.keys.where((id) => !keep.contains(id)).toList()) {
      _players.remove(id)?.dispose();
    }
    if (next != null) unawaited(_playerFor(next)?.prepare());

    final newId = current?.profile.id;
    if (newId != _currentId) {
      _players[_currentId]?.deactivate();
      _currentId = newId;
      if (current != null) {
        _controller.markShown();
        if (!_sheetOpen) _playerFor(current)?.activate();
      }
      // Un profil qui apparaît sans que la personne ait décidé (retour, chargement, blocage) s'affiche en fondu.
      if (_exiting == null && !initial) {
        _enter.value = 0;
        unawaited(_enter.forward());
      }
    }

    for (final item in deck.upcoming(_prefetchAhead)) {
      final lead = item.profile.lead;
      if (lead.isVideo) _cache.prefetch(lead.url);
      final poster = lead.posterUrl;
      if (poster != null && poster.isNotEmpty && mounted) {
        unawaited(precacheImage(CachedNetworkImageProvider(poster), context)
            .catchError((Object _) {}));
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
    if (decision == SwipeDecision.superLike &&
        !await _controller.trySuperLike()) return;
    if (!mounted) return;

    HapticFeedback.mediumImpact();
    setState(() => _exiting = decision);
    if (!Motion.reduced(context)) await _exit.forward(from: 0);
    if (!mounted) return;

    // On remet la carte en place AVANT d'avancer : les deux changements partent dans la même image, la carte suivante apparaît sans clignoter.
    _exit.value = 0;
    _enter.value = 1;
    await _controller.decide(decision);
    if (mounted) setState(() => _exiting = null);
  }

  void _onHorizontalEnd(DragEndDetails details, double width) {
    final velocity = details.primaryVelocity ?? 0;
    final far = _dx.abs() > width * 0.22;
    final fast = velocity.abs() > 900;
    final dx = _dx;
    _dx = 0;
    if (!far && !fast) return;
    final rightward = (far ? dx : velocity) > 0;
    unawaited(
        triggerDecision(rightward ? SwipeDecision.like : SwipeDecision.pass));
  }

  // --- Fiche, signalement, blocage ------------------------------------------------------------

  Future<void> openProfile() async {
    final item = ref.read(swipeControllerProvider).deck.current;
    if (item == null || _sheetOpen || _exiting != null) return;
    _sheetOpen = true;
    _players[_currentId]?.deactivate();
    final openedAt = DateTime.now();

    final result = await showProfileSheet(context, item: item, cache: _cache);

    _sheetOpen = false;
    _controller.track('profile_open', item, payload: {
      'dwell_ms': DateTime.now()
          .difference(openedAt)
          .inMilliseconds
          .clamp(0, 3600000)
          .toInt()
    });
    if (!mounted) return;
    _players[_currentId]?.activate();
    switch (result) {
      case ProfileSheetResult.report:
        await _report();
      case ProfileSheetResult.block:
        await _block();
      case ProfileSheetResult.like:
        await triggerDecision(SwipeDecision.like);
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
    if (await confirmBlock(context, name: item.profile.firstName) && mounted)
      await _controller.blockCurrent();
  }

  void _onMenu(CardMenuAction action) {
    switch (action) {
      case CardMenuAction.report:
        unawaited(_report());
      case CardMenuAction.block:
        unawaited(_block());
      case CardMenuAction.filters:
        widget.onOpenFilters();
    }
  }

  // --- Affichage ------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final deck = ref.watch(swipeControllerProvider.select((s) => s.deck));
    ref.listen<SwipeDeck>(swipeControllerProvider.select((s) => s.deck),
        (previous, next) => _onDeck(next));

    final current = deck.current;
    if (current == null) return const SizedBox.shrink();
    final next = deck.next;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          onHorizontalDragStart: (_) => _dx = 0,
          onHorizontalDragUpdate: (details) => _dx += details.delta.dx,
          onHorizontalDragCancel: () => _dx = 0,
          onHorizontalDragEnd: (details) => _onHorizontalEnd(details, width),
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
                      item: next,
                      player: _playerFor(next),
                      onOpenProfile: () {},
                      onMenu: (_) {}),
                ),
              Semantics(
                customSemanticsActions: {
                  const CustomSemanticsAction(label: 'J’aime'): () =>
                      unawaited(triggerDecision(SwipeDecision.like)),
                  const CustomSemanticsAction(label: 'Passer'): () =>
                      unawaited(triggerDecision(SwipeDecision.pass)),
                  const CustomSemanticsAction(label: 'Voir le profil complet'):
                      () => unawaited(openProfile()),
                },
                child: AnimatedBuilder(
                  key: ValueKey<int>(current.profile.id),
                  animation: Listenable.merge([_exit, _enter]),
                  builder: (context, child) {
                    final t = Motion.out.transform(_exit.value);
                    final direction =
                        _exiting == SwipeDecision.pass ? -1.0 : 1.0;
                    return Opacity(
                      opacity:
                          ((1 - t) * _enter.value).clamp(0.0, 1.0).toDouble(),
                      child: Transform.translate(
                          offset: Offset(direction * t * width * 1.1, 0),
                          child: child),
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
