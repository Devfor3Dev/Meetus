import 'package:flutter/material.dart';

import '../../../../core/widgets/brand_logo.dart';
import '../../../../core/widgets/inline_error.dart';
import '../../../../core/widgets/text_link_button.dart';
import '../../domain/profile_step.dart';

/// Gabarit commun aux étapes du profil : logo et retour en haut, barre de progression
/// segmentée, titre, sous-titre, contenu qui défile, puis pied de page fixe (le bouton
/// principal) qui remonte avec le clavier.
class SetupScaffold extends StatelessWidget {
  const SetupScaffold({
    super.key,
    required this.step,
    required this.title,
    required this.child,
    required this.footer,
    this.subtitle,
    this.onBack,
    this.errorMessage,
    this.footerNote,
  });

  final ProfileStep step;
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget footer;
  final VoidCallback? onBack;
  final String? errorMessage;

  /// Petite ligne au-dessus du bouton (le compteur d'intérêts, par exemple).
  final String? footerNote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = step.progressIndex;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 12, 0),
            child: Row(
              children: [
                const BrandLogo(),
                const Spacer(),
                if (onBack != null)
                  TextLinkButton(label: 'Retour', color: theme.colorScheme.primary, onPressed: onBack),
              ],
            ),
          ),
          if (progress != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: StepProgressBar(total: ProfileStep.counted.length, current: progress),
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.displayMedium),
                  if (subtitle != null) ...[
                    const SizedBox(height: 12),
                    Text(subtitle!, style: theme.textTheme.bodyLarge),
                  ],
                  const SizedBox(height: 28),
                  child,
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (errorMessage != null) ...[
                  InlineError(message: errorMessage!),
                  const SizedBox(height: 12),
                ],
                if (footerNote != null) ...[
                  Text(footerNote!, style: theme.textTheme.labelMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                ],
                footer,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Barre de progression en segments, un par étape. Le texte lu par les lecteurs d'écran
/// donne le numéro de l'étape : la couleur n'est jamais le seul indice.
class StepProgressBar extends StatelessWidget {
  const StepProgressBar({super.key, required this.total, required this.current});

  final int total;

  /// Index de l'étape courante, à partir de zéro.
  final int current;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Étape ${current + 1} sur $total',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < total; i++) ...[
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                height: 4,
                decoration: BoxDecoration(
                  color: i <= current ? scheme.primary : scheme.outline.withAlpha(0x59),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            if (i < total - 1) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}
