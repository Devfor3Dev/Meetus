import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../../../core/widgets/glow_background.dart';
import '../../../chat/application/chat_providers.dart';
import '../../../chat/presentation/screens/chat_screen.dart';
import '../../../chat/presentation/screens/messages_screen.dart';
import '../../../chat/presentation/widgets/call_host.dart';
import '../../../chat/presentation/widgets/chat_banner_host.dart';
import '../../../chat/presentation/widgets/match_celebration.dart';
import '../../../chat/presentation/widgets/waiting_prompt.dart';
import '../../application/swipe_controller.dart';
import '../../domain/swipe_models.dart';
import '../widgets/deck_states.dart';
import '../widgets/discovery_screen.dart';
import '../widgets/filters_sheet.dart';
import '../widgets/main_navigation_bar.dart';
import '../widgets/reaction_burst.dart';
import '../widgets/swipe_action_bar.dart';
import '../widgets/swipe_deck_view.dart';
import '../widgets/swipe_metrics.dart';

/// L'écran du swipe : la carte en plein cadre, les cinq boutons par-dessus, la navigation en bas.
///
/// Quatre onglets : Swipe, Explorer, Messages, Profil. L'ancien onglet Top Picks est retiré ; sa liste
/// (actifs récemment, recommandés, tes likes) s'affiche maintenant dans Explorer.
class SwipeScreen extends ConsumerStatefulWidget {
  const SwipeScreen({super.key});

  @override
  ConsumerState<SwipeScreen> createState() => _SwipeScreenState();
}

class _SwipeScreenState extends ConsumerState<SwipeScreen> with WidgetsBindingObserver {
  /// L'écran capturé pour l'effet glitch du match.
  final GlobalKey _capture = GlobalKey();
  final GlobalKey<SwipeDeckViewState> _deck = GlobalKey<SwipeDeckViewState>();
  final GlobalKey<ReactionBurstState> _burst = GlobalKey<ReactionBurstState>();
  int _selectedTab = 0;

  SwipeController get _controller => ref.read(swipeControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Laisse le temps à la liste des discussions de se charger, puis rappelle qui attend un message.
    Future<void>.delayed(const Duration(seconds: 2), _remindWaiting);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _remindWaiting();
  }

  Future<void> _remindWaiting() async {
    if (!mounted || ref.read(swipeControllerProvider).match != null) return;
    final write = await maybeShowWaitingPrompt(context, ref);
    if (write && mounted) setState(() => _selectedTab = 2);
  }

  void _play(BurstKind kind) => _burst.currentState?.play(kind);

  Future<void> _openFilters() async {
    final updated = await showFiltersSheet(context, current: ref.read(swipeControllerProvider).preferences);
    if (updated != null && mounted) await _controller.applyPreferences(updated);
  }

  Future<void> _rewind() async {
    final before = ref.read(swipeControllerProvider).deck.current?.profile.id;
    await _controller.rewind();
    if (!mounted) return;
    // L'animation ne part que si la carte est vraiment revenue : pas de flèche quand il n'y a rien à annuler.
    final after = ref.read(swipeControllerProvider).deck.current?.profile.id;
    if (after != null && after != before) _play(BurstKind.rewind);
  }

  Future<void> _boost() async {
    final e = ref.read(swipeControllerProvider).entitlements;
    // Boost déjà actif ou épuisé : le contrôleur explique pourquoi, inutile de demander confirmation.
    if (e.isBoostActive(DateTime.now()) || e.boostExhausted) {
      await _controller.boost();
      return;
    }
    final left = e.boostRemaining;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Booster ton profil ?'),
        content: Text(
          'Ton profil sera poussé dans les fils des autres pendant ${e.boostMinutes} minutes.'
          '${left == null ? '' : ' Il te reste $left boost${left > 1 ? 's' : ''} ce mois-ci.'}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Booster')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _controller.boost();
    if (!mounted) return;
    if (ref.read(swipeControllerProvider).entitlements.isBoostActive(DateTime.now())) {
      _play(BurstKind.boost);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(swipeControllerProvider);

    ref.listen<String?>(swipeControllerProvider.select((s) => s.notice), (previous, notice) {
      if (notice == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(notice)));
      _controller.clearNotice();
    });

    final ready = state.status == DeckStatus.ready && state.deck.current != null;
    final entitlements = state.entitlements;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Palette.darkBackground,
        body: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              key: _capture,
              child: switch (_selectedTab) {
                0 => _swipeContent(state, ready, entitlements),
                1 => DiscoveryScreen(
                    recommendations: state.deck.items,
                    givenLikes: state.givenLikes,
                    canViewLikes: entitlements.canViewLikes,
                  ),
                2 => const MessagesScreen(),
                _ => _ComingSoonScreen(title: _tabTitle(_selectedTab)),
              },
            ),
            const ChatBannerHost(),
            const CallHost(),
            if (state.match != null)
              Positioned.fill(
                child: MatchCelebration(
                  key: ValueKey<int?>(state.match!.matchId ?? state.match!.profile.id),
                  info: state.match!,
                  captureKey: _capture,
                  onContinue: _controller.dismissMatch,
                  onStartChat: () async {
                    final matchId = state.match?.matchId;
                    _controller.dismissMatch();
                    await ref.read(chatListProvider.notifier).load();
                    if (!mounted) return;
                    setState(() => _selectedTab = 2);
                    if (matchId != null) {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ChatScreen(conversationId: '$matchId'),
                        ),
                      );
                    }
                  },
                ),
              ),
          ],
        ),
        bottomNavigationBar: MainNavigationBar(
          selectedIndex: _selectedTab,
          badges: {2: ref.watch(chatListProvider).totalUnread},
          onDestinationSelected: (index) => setState(() => _selectedTab = index),
        ),
      ),
    );
  }

  Widget _swipeContent(SwipeState state, bool ready, Entitlements entitlements) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: switch (state.status) {
            DeckStatus.loading => const DeckLoading(),
            DeckStatus.error => DeckError(
                message: state.errorMessage ?? 'Une erreur est survenue.', onRetry: _controller.reload),
            DeckStatus.empty => DeckEmpty(onRefresh: _controller.reload, onFilters: _openFilters),
            DeckStatus.ready => SwipeDeckView(key: _deck, onOpenFilters: _openFilters, onReaction: _play),
          },
        ),
        if (ready)
          Positioned(
            left: 0,
            right: 0,
            bottom: SwipeMetrics.buttonsBottom,
            child: SwipeActionBar(
              enabled: !state.busy,
              superLikesRemaining: entitlements.superLikesRemaining,
              boostActive: entitlements.isBoostActive(DateTime.now()),
              onPass: () => _deck.currentState?.triggerDecision(SwipeDecision.pass),
              onLike: () => _deck.currentState?.triggerDecision(SwipeDecision.like),
              onSuperLike: () => _deck.currentState?.triggerDecision(SwipeDecision.superLike),
              onRewind: _rewind,
              onBoost: _boost,
            ),
          ),
        ReactionBurst(key: _burst),
      ],
    );
  }

  String _tabTitle(int index) => 'Profil';
}

class _ComingSoonScreen extends StatelessWidget {
  const _ComingSoonScreen({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return GlowBackground(
      progress: 0.65,
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.auto_awesome_rounded, size: 38, color: Palette.flame),
              const SizedBox(height: 14),
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('Cette section arrive bientôt.', style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}
