import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/palette.dart';
import '../../../../core/widgets/glow_background.dart';
import '../../domain/swipe_models.dart';

class DiscoveryScreen extends StatefulWidget {
  const DiscoveryScreen({
    super.key,
    required this.recommendations,
    required this.givenLikes,
    required this.canViewLikes,
  });

  final List<FeedItem> recommendations;
  final List<SwipeProfile> givenLikes;
  final bool canViewLikes;

  @override
  State<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends State<DiscoveryScreen> {
  bool _showLikes = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.recommendations
        .where((item) =>
            item.profile.isOnline || item.profile.lastActiveAt != null)
        .toList()
      ..sort((a, b) => (b.profile.lastActiveAt ?? DateTime(0))
          .compareTo(a.profile.lastActiveAt ?? DateTime(0)));

    return GlowBackground(
      progress: 0.62,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _SectionPill(
                  label: 'Likes reçus',
                  icon: widget.canViewLikes
                      ? Icons.favorite_rounded
                      : Icons.lock_rounded,
                  selected: _showLikes,
                  onTap: () => setState(() => _showLikes = true),
                ),
                const SizedBox(width: 8),
                _SectionPill(
                  label: 'Top Picks',
                  icon: Icons.auto_awesome_rounded,
                  selected: !_showLikes,
                  onTap: () => setState(() => _showLikes = false),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _showLikes ? _likesContent() : _topPicksContent(active),
            ),
          ],
        ),
      ),
    );
  }

  Widget _likesContent() {
    if (!widget.canViewLikes) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_rounded, size: 42, color: Palette.flame),
              const SizedBox(height: 16),
              const Text(
                'Découvre qui t’a liké',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Cette liste est réservée aux abonnés.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withAlpha(0xB3)),
              ),
            ],
          ),
        ),
      );
    }

    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Text(
          'Les likes reçus ne sont pas encore fournis par le service.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _topPicksContent(List<FeedItem> active) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeading(title: 'Recently Active'),
          const SizedBox(height: 12),
          if (active.isEmpty)
            const _EmptySection(
                message:
                    'Les statuts apparaîtront ici dès que les profils seront actifs.')
          else
            SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: active.length,
                separatorBuilder: (context, index) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _ProfileTile(
                  profile: active[index].profile,
                  width: 142,
                ),
              ),
            ),
          const SizedBox(height: 24),
          const _SectionHeading(title: 'Recommended'),
          const SizedBox(height: 12),
          if (widget.recommendations.isEmpty)
            const _EmptySection(
                message: 'Il n’y a pas encore de profils à afficher.')
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: widget.recommendations.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (context, index) => _ProfileTile(
                profile: widget.recommendations[index].profile,
              ),
            ),
          const SizedBox(height: 24),
          const _SectionHeading(title: 'Tes likes'),
          const SizedBox(height: 12),
          if (widget.givenLikes.isEmpty)
            const _EmptySection(
                message: 'Les profils que tu aimes apparaîtront ici.')
          else
            SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.givenLikes.length,
                separatorBuilder: (context, index) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _ProfileTile(
                  profile: widget.givenLikes[index],
                  width: 142,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionPill extends StatelessWidget {
  const _SectionPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Colors.white : const Color(0xFF262629),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 15, color: selected ? Colors.black : Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.black : Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF171719),
        borderRadius: BorderRadius.circular(16),
      ),
      child:
          Text(message, style: TextStyle(color: Colors.white.withAlpha(0xB3))),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({required this.profile, this.width});

  final SwipeProfile profile;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final poster = profile.media.first.posterUrl;
    return SizedBox(
      width: width,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (poster != null && poster.isNotEmpty)
              CachedNetworkImage(
                imageUrl: poster,
                fit: BoxFit.cover,
                errorWidget: (context, url, error) => _placeholder(),
              )
            else
              _placeholder(),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xE6000000)],
                ),
              ),
            ),
            if (presenceLabel(profile) case final String label)
              Positioned(
                top: 8,
                left: 8,
                child: _PresenceBadge(label: label, online: profile.isOnline),
              ),
            Positioned(
              left: 10,
              right: 8,
              bottom: 10,
              child: Text(
                profile.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() => const ColoredBox(
        color: Color(0xFF29292D),
        child: Center(
            child:
                Icon(Icons.person_rounded, size: 42, color: Color(0xFF85858A))),
      );
}

class _PresenceBadge extends StatelessWidget {
  const _PresenceBadge({required this.label, required this.online});

  final String label;
  final bool online;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xCC0B0B0C),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (online) ...[
            const Icon(Icons.circle, size: 7, color: Palette.online),
            const SizedBox(width: 4),
          ],
          Text(label,
              style:
                  const TextStyle(fontSize: 10, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

String? presenceLabel(SwipeProfile profile, {DateTime? now}) {
  if (profile.isOnline) return 'En ligne';
  final lastActive = profile.lastActiveAt;
  if (lastActive == null) return null;

  final elapsed = (now ?? DateTime.now()).difference(lastActive);
  if (elapsed.isNegative || elapsed.inMinutes < 1) return 'Actif à l’instant';
  if (elapsed.inHours < 1) return 'Actif il y a ${elapsed.inMinutes} min';
  if (elapsed.inHours < 24) return 'Vu il y a ${elapsed.inHours} h';

  final local = lastActive.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return 'Vu le $day/$month à $hour:$minute';
}
