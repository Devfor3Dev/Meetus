import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../domain/swipe_models.dart';
import 'card_player.dart';
import 'media_surface.dart';
import 'profile_badge_icon.dart';

enum ProfileSheetResult { report, block, like }

/// Ouvre la fiche détaillée en plein écran.
Future<ProfileSheetResult?> showProfileSheet(BuildContext context,
    {required FeedItem item, required MediaCache cache}) {
  return Navigator.of(context).push<ProfileSheetResult>(
    PageRouteBuilder(
      pageBuilder: (context, animation, secondaryAnimation) =>
          ProfileSheet(item: item, cache: cache),
      transitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
    ),
  );
}

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({super.key, required this.item, required this.cache});

  final FeedItem item;
  final MediaCache cache;

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  final PageController _pageController = PageController();
  int _page = 0;

  SwipeProfile get profile => widget.item.profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = profile.media;
    final size = MediaQuery.sizeOf(context);
    final heroHeight = size.height * 0.58;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final footerHeight = 76 + bottomInset;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _pageController,
                  itemCount: media.length,
                  onPageChanged: (index) => setState(() => _page = index),
                  itemBuilder: (context, index) => _SheetMedia(
                    profile: profile,
                    media: media[index],
                    active: index == _page,
                    cache: widget.cache,
                  ),
                ),
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.center,
                          colors: [Colors.black54, Colors.transparent],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 12,
                  right: 12,
                  child: SafeArea(
                    bottom: false,
                    child: Row(
                      children: [
                        _HeroIconButton(
                          tooltip: 'Retour',
                          icon: Icons.arrow_back_rounded,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const Spacer(),
                        PopupMenuButton<ProfileSheetResult>(
                          tooltip: 'Plus d’options',
                          icon: const Icon(Icons.more_horiz_rounded,
                              color: Colors.white),
                          color: Colors.white,
                          onSelected: (result) =>
                              Navigator.of(context).pop(result),
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: ProfileSheetResult.report,
                              child: Text('Signaler'),
                            ),
                            PopupMenuItem(
                              value: ProfileSheetResult.block,
                              child: Text('Bloquer'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (profile.verified)
                  Positioned(
                    right: 20,
                    bottom: 42,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8A63EF),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 12),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.verified_rounded,
                              color: Colors.white, size: 20),
                          SizedBox(width: 7),
                          Text(
                            'Authentifié',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (media.length > 1)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 14,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var index = 0; index < media.length; index++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: index == _page ? 18 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: index == _page
                                  ? Colors.white
                                  : Colors.white54,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            top: heroHeight - 24,
            left: 0,
            right: 0,
            bottom: footerHeight,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: const Color(0xFF201C2B),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (profile.verified) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: Color(0xFF1D9BF0),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            'Authentifié',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFF4384B8),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ] else if (profile.badge != null) ...[
                          const SizedBox(width: 6),
                          ProfileBadgeIcon(badge: profile.badge!, size: 19),
                        ],
                        if (profile.isOnline) ...[
                          const SizedBox(width: 9),
                          const _OnlineIndicator(),
                        ],
                      ],
                    ),
                    if (profile.filiereName != null) ...[
                      const SizedBox(height: 10),
                      _ProfileDetailRow(
                        icon: Icons.school_outlined,
                        label: profile.filiereName!,
                      ),
                    ],
                    if (profile.bio.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        profile.bio,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF5E5966),
                          height: 1.4,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const _DetailSectionTitle(title: 'Photo'),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 88,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: media.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(width: 9),
                        itemBuilder: (context, index) => GestureDetector(
                          onTap: () {
                            _pageController.animateToPage(
                              index,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                            );
                          },
                          child: Container(
                            width: 78,
                            height: 88,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: index == _page
                                    ? const Color(0xFF8A63EF)
                                    : const Color(0xFFE6E2EA),
                                width: index == _page ? 2 : 1,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: MediaSurface(
                                profile: profile,
                                media: media[index],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const _DetailSectionTitle(title: 'Information'),
                    const SizedBox(height: 10),
                    if (profile.age != null)
                      _ProfileDetailRow(
                        icon: Icons.cake_outlined,
                        label: '${profile.age} ans',
                      ),
                    if (profile.filiereName != null)
                      _ProfileDetailRow(
                        icon: Icons.school_outlined,
                        label: profile.filiereName!,
                      ),
                    if (profile.interests.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Centres d’intérêt',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: const Color(0xFF625C69),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final interest in profile.interests)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xFFF2EFF7),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 7),
                                child: Text(
                                  interest.label,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: const Color(0xFF443D4F),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(color: Color(0xFFECE9EF)),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'Envoyer un salut à ${profile.firstName}',
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(28),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(28),
                            onTap: () => Navigator.of(context)
                                .pop(ProfileSheetResult.like),
                            child: Ink(
                              height: 48,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF9473F6),
                                    Color(0xFF775CE6),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(28),
                              ),
                              child: const Center(
                                child: Text(
                                  'Salut',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _DetailActionButton(
                      icon: Icons.chat_bubble_rounded,
                      label: 'Chat',
                      onPressed: () => _showUnavailable('Chat'),
                    ),
                    const SizedBox(width: 8),
                    _DetailActionButton(
                      icon: Icons.card_giftcard_rounded,
                      label: 'Cadeau',
                      onPressed: () => _showUnavailable('Les cadeaux'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showUnavailable(String feature) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('$feature arrive bientôt.')),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }
}

class _HeroIconButton extends StatelessWidget {
  const _HeroIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.black38,
        shape: BoxShape.circle,
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: Colors.white),
      ),
    );
  }
}

class _OnlineIndicator extends StatelessWidget {
  const _OnlineIndicator();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'En ligne',
      child: const ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0xFF31C77A),
            shape: BoxShape.circle,
          ),
          child: SizedBox(width: 9, height: 9),
        ),
      ),
    );
  }
}

class _DetailSectionTitle extends StatelessWidget {
  const _DetailSectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: const Color(0xFF201C2B),
            fontWeight: FontWeight.w700,
          ),
    );
  }
}

class _ProfileDetailRow extends StatelessWidget {
  const _ProfileDetailRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF777180)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF514B58),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailActionButton extends StatelessWidget {
  const _DetailActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 52,
            height: 54,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 19, color: const Color(0xFF817796)),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF817796),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Un média de la fiche. Une vidéo ne se prépare et ne joue que quand sa page est visible, et libère son lecteur ensuite :
/// jamais plusieurs décodeurs ouverts à la fois sur un petit téléphone.
class _SheetMedia extends StatefulWidget {
  const _SheetMedia(
      {required this.profile,
      required this.media,
      required this.active,
      required this.cache});

  final SwipeProfile profile;
  final SwipeMedia media;
  final bool active;
  final MediaCache cache;

  @override
  State<_SheetMedia> createState() => _SheetMediaState();
}

class _SheetMediaState extends State<_SheetMedia> {
  CardPlayer? _player;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_SheetMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  void _sync() {
    if (!widget.media.isVideo) return;
    if (widget.active) {
      _player ??= CardPlayer(media: widget.media, cache: widget.cache);
      _player!.activate();
    } else {
      _player?.deactivate();
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: player?.togglePause,
      child: MediaSurface(
          profile: widget.profile, media: widget.media, player: player),
    );
  }
}
