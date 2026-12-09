import 'package:flutter/material.dart';

import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/text_link_button.dart';

/// Premier chargement du fil.
class DeckLoading extends StatelessWidget {
  const DeckLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: 'Recherche de profils',
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(height: 16),
            Text('On cherche des profils pour toi…', style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// Plus personne à montrer pour le moment.
class DeckEmpty extends StatelessWidget {
  const DeckEmpty({super.key, required this.onRefresh, required this.onFilters});

  final VoidCallback onRefresh;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_empty_rounded, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text('Plus personne pour le moment.', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Reviens un peu plus tard, de nouveaux profils arrivent chaque jour. Tu peux aussi élargir tes filtres.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            PrimaryButton(label: 'Actualiser', onPressed: onRefresh),
            TextLinkButton(label: 'Modifier les filtres', color: theme.colorScheme.primary, onPressed: onFilters),
          ],
        ),
      ),
    );
  }
}

/// Le fil n'a pas pu être chargé.
class DeckError extends StatelessWidget {
  const DeckError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off_rounded, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 24),
            PrimaryButton(label: 'Réessayer', onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}
