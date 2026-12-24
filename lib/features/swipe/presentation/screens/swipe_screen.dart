import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/glow_background.dart';
import '../../application/swipe_controller.dart';
import '../../domain/swipe_models.dart';
import '../widgets/deck_states.dart';
import '../widgets/discovery_screen.dart';
import '../widgets/filters_sheet.dart';
import '../widgets/match_overlay.dart';
import '../widgets/main_navigation_bar.dart';
import '../widgets/swipe_action_bar.dart';
import '../widgets/swipe_deck_view.dart';

/// L'écran du swipe : photo plein cadre, actions superposées et navigation en bas.
class SwipeScreen extends ConsumerStatefulWidget {
  const SwipeScreen({super.key});

  @override
  ConsumerState<SwipeScreen> createState() => _SwipeScreenState();
}

class _SwipeScreenState extends ConsumerState<SwipeScreen> {
  final GlobalKey<SwipeDeckViewState> _deck = GlobalKey<SwipeDeckViewState>();
  int _selectedTab = 0;

  SwipeController get _controller => ref.read(swipeControllerProvider.notifier);

  Future<void> _openFilters() async {
    final updated = await showFiltersSheet(context,
        current: ref.read(swipeControllerProvider).preferences);
    if (updated != null && mounted) await _controller.applyPreferences(updated);
  }

  Future<void> _boost() async {
    final state = ref.read(swipeControllerProvider);
    final e = state.entitlements;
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
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Booster')),
        ],
      ),
    );
    if (confirmed == true && mounted) await _controller.boost();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(swipeControllerProvider);

    ref.listen<String?>(swipeControllerProvider.select((s) => s.notice),
        (previous, notice) {
      if (notice == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(notice)));
      _controller.clearNotice();
    });

    final ready =
        state.status == DeckStatus.ready && state.deck.current != null;
    final entitlements = state.entitlements;
    return Scaffold(
      body: switch (_selectedTab) {
        0 => _swipeContent(state, ready, entitlements),
        2 => DiscoveryScreen(
            recommendations: state.deck.items,
            givenLikes: state.givenLikes,
            canViewLikes: entitlements.canViewLikes,
          ),
        _ => _ComingSoonScreen(title: _tabTitle(_selectedTab)),
      },
      bottomNavigationBar: MainNavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) => setState(() => _selectedTab = index),
      ),
    );
  }

  Widget _swipeContent(
    SwipeState state,
    bool ready,
    Entitlements entitlements,
  ) {
    return GlowBackground(
      progress: 0.5,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: switch (state.status) {
              DeckStatus.loading => const DeckLoading(),
              DeckStatus.error => DeckError(
                  message: state.errorMessage ?? 'Une erreur est survenue.',
                  onRetry: _controller.reload),
              DeckStatus.empty => DeckEmpty(
                  onRefresh: _controller.reload, onFilters: _openFilters),
              DeckStatus.ready => SwipeDeckView(
                  key: _deck,
                  onOpenFilters: _openFilters,
                ),
            },
          ),
          if (ready)
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: SwipeActionBar(
                enabled: !state.busy,
                superLikesRemaining: entitlements.superLikesRemaining,
                boostActive: entitlements.isBoostActive(DateTime.now()),
                onPass: () =>
                    _deck.currentState?.triggerDecision(SwipeDecision.pass),
                onLike: () =>
                    _deck.currentState?.triggerDecision(SwipeDecision.like),
                onSuperLike: () => _deck.currentState
                    ?.triggerDecision(SwipeDecision.superLike),
                onRewind: _controller.rewind,
                onBoost: _boost,
              ),
            ),
          if (state.match != null)
            Positioned.fill(
                child: MatchOverlay(
                    info: state.match!, onContinue: _controller.dismissMatch)),
        ],
      ),
    );
  }

  String _tabTitle(int index) => switch (index) {
        1 => 'Explorer',
        3 => 'Messages',
        _ => 'Profil',
      };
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
              const Icon(Icons.auto_awesome_rounded,
                  size: 38, color: Color(0xFFFF436F)),
              const SizedBox(height: 14),
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('Cette section arrive bientôt.',
                  style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}
