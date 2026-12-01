import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/theme/loveline_colors.dart';
import '../../../../../core/widgets/glass_card.dart';
import '../../../../../core/widgets/glow_background.dart';
import '../../../../../core/widgets/pressable.dart';
import '../../../../../core/widgets/primary_button.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/faculty_catalog.dart';
import '../../../domain/profile_step.dart';
import '../faculty_logo.dart';
import '../setup_scaffold.dart';

/// Deux niveaux : on touche le logo d'une faculté, une feuille s'ouvre avec ses
/// filières, on en choisit une. Seul l'identifiant de la filière part au serveur.
class FacultyStep extends ConsumerWidget {
  const FacultyStep({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref, Faculty faculty) async {
    await HapticFeedback.selectionClick();
    if (!context.mounted) return;
    final selected = ref.read(profileSetupControllerProvider).draft.filiereId;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _FiliereSheet(faculty: faculty, selectedId: selected),
    );
    if (picked != null) {
      await ref.read(profileSetupControllerProvider.notifier).selectFiliere(picked);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profileSetupControllerProvider);
    final controller = ref.read(profileSetupControllerProvider.notifier);
    final selectedId = state.draft.filiereId;
    final selectedFiliere = selectedId == null ? null : FacultyCatalog.filiereById(selectedId);
    final selectedFaculty = selectedId == null ? null : FacultyCatalog.facultyOfFiliere(selectedId);

    return SetupScaffold(
      step: ProfileStep.faculty,
      title: 'Ta filière.',
      subtitle: 'Touche ta faculté, puis choisis ta filière.',
      onBack: controller.back,
      errorMessage: state.errorMessage,
      footerNote: selectedFiliere == null || selectedFaculty == null
          ? null
          : '${selectedFaculty.sigle} · ${selectedFiliere.name}',
      footer: PrimaryButton(
        label: 'Continuer',
        onPressed: controller.canContinue(ProfileStep.faculty) ? controller.next : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 12.0;
          final width = (constraints.maxWidth - gap) / 2;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final faculty in FacultyCatalog.all)
                SizedBox(
                  width: width,
                  child: _FacultyTile(
                    faculty: faculty,
                    selectedFiliereName: selectedFaculty?.id == faculty.id ? selectedFiliere?.name : null,
                    onPressed: () => _open(context, ref, faculty),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FacultyTile extends StatelessWidget {
  const _FacultyTile({
    required this.faculty,
    required this.selectedFiliereName,
    required this.onPressed,
  });

  final Faculty faculty;

  /// Nom de la filière choisie dans cette faculté, ou null si elle n'est pas choisie.
  final String? selectedFiliereName;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = selectedFiliereName != null;

    return Pressable(
      onPressed: onPressed,
      semanticLabel: selected
          ? '${faculty.sigle}, ${faculty.name}. Filière choisie : $selectedFiliereName'
          : '${faculty.sigle}, ${faculty.name}',
      borderRadius: BorderRadius.circular(22),
      child: ExcludeSemantics(
        child: GlassCard(
          selected: selected,
          radius: 22,
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 16),
          child: SizedBox(
            height: 148,
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    FacultyLogo(faculty: faculty, size: 72),
                    if (selected)
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: scheme.primary,
                            border: Border.all(color: scheme.surface, width: 2),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(3),
                            child: Icon(Icons.check, size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  faculty.sigle,
                  style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurface),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: Text(
                    selectedFiliereName ?? faculty.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected ? scheme.primary : null,
                    ),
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

class _FiliereSheet extends StatelessWidget {
  const _FiliereSheet({required this.faculty, required this.selectedId});

  final Faculty faculty;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: GlowBackground(
          progress: 0.15,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outline.withAlpha(0x80),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                  child: Row(
                    children: [
                      FacultyLogo(faculty: faculty, size: 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(faculty.sigle, style: theme.textTheme.titleLarge),
                            Text(faculty.name, style: theme.textTheme.bodyMedium),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    children: [
                      for (final filiere in faculty.filieres)
                        _FiliereRow(
                          filiere: filiere,
                          selected: filiere.id == selectedId,
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).pop(filiere.id);
                          },
                        ),
                    ],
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

class _FiliereRow extends StatelessWidget {
  const _FiliereRow({required this.filiere, required this.selected, required this.onPressed});

  final Filiere filiere;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = theme.extension<LovelineColors>()!;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: Pressable(
          onPressed: onPressed,
          semanticLabel: filiere.name,
          borderRadius: BorderRadius.circular(16),
          child: ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: selected ? scheme.primary.withAlpha(0x26) : colors.glass,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? scheme.primary : colors.glassBorder,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      filiere.name,
                      style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurface),
                    ),
                  ),
                  if (selected) Icon(Icons.check_circle, color: scheme.primary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
