import 'package:flutter/material.dart';

import '../../../../core/widgets/glass_card.dart';

/// Bandeau d'avertissement sur la vérification d'identité. Posé au début du parcours
/// et rappelé à l'étape des documents.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key, required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Semantics(
      container: true,
      child: GlassCard(
        tint: scheme.primary,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primary.withAlpha(0x2E),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(Icons.verified_user_outlined, color: scheme.primary, size: 24),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleLarge),
                  for (final line in lines) ...[
                    const SizedBox(height: 10),
                    Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
