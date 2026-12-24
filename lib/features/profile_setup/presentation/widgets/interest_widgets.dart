import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/loveline_colors.dart';
import '../../../../core/widgets/pressable.dart';
import '../../domain/interest_catalog.dart';

/// Pastille d'un centre d'intérêt. Choisie, elle se remplit et affiche une coche : la
/// couleur n'est pas le seul indice. Au maximum, les pastilles non choisies s'estompent
/// et ne répondent plus.
class InterestChip extends StatelessWidget {
  const InterestChip({
    super.key,
    required this.interest,
    required this.selected,
    required this.enabled,
    required this.onPressed,
  });

  final Interest interest;
  final bool selected;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Semantics(
      selected: selected,
      enabled: enabled || selected,
      child: Opacity(
        opacity: enabled || selected ? 1 : 0.4,
        child: Pressable(
          onPressed: enabled || selected
              ? () {
                  HapticFeedback.selectionClick();
                  onPressed();
                }
              : null,
          semanticLabel: interest.label,
          borderRadius: BorderRadius.circular(24),
          child: ExcludeSemantics(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: selected ? scheme.primary.withAlpha(0x33) : Colors.transparent,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outline,
                  width: selected ? 2 : 1.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    child: selected
                        ? Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(Icons.check, size: 18, color: scheme.primary),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Flexible(
                    child: Text(
                      interest.label,
                      style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurface),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un choix entre deux camps, côte à côte. Toucher le camp déjà choisi le retire.
class DuelRow extends StatelessWidget {
  const DuelRow({
    super.key,
    required this.duel,
    required this.selected,
    required this.canAdd,
    required this.onToggle,
  });

  final Duel duel;
  final Set<String> selected;
  final bool canAdd;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            Expanded(child: _Side(interest: duel.a, selected: selected, canAdd: canAdd, onToggle: onToggle)),
            const SizedBox(width: 10),
            Expanded(child: _Side(interest: duel.b, selected: selected, canAdd: canAdd, onToggle: onToggle)),
          ],
        ),
        IgnorePointer(
          child: ExcludeSemantics(
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.surface,
                border: Border.all(color: scheme.outline, width: 1),
              ),
              child: Text('ou', style: theme.textTheme.labelMedium?.copyWith(fontSize: 12)),
            ),
          ),
        ),
      ],
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({
    required this.interest,
    required this.selected,
    required this.canAdd,
    required this.onToggle,
  });

  final Interest interest;
  final Set<String> selected;
  final bool canAdd;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = theme.extension<LovelineColors>()!;
    final isSelected = selected.contains(interest.id);
    final enabled = isSelected || canAdd;

    return Semantics(
      selected: isSelected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Pressable(
          onPressed: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  onToggle(interest.id);
                }
              : null,
          semanticLabel: interest.label,
          borderRadius: BorderRadius.circular(20),
          child: ExcludeSemantics(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: isSelected ? colors.cta : null,
                color: isSelected ? null : colors.glass,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? Colors.transparent : colors.glassBorder,
                  width: 1,
                ),
              ),
              child: Text(
                interest.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: isSelected ? colors.onCta : scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
