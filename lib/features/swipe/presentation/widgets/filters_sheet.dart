import 'package:flutter/material.dart';

import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/text_link_button.dart';
import '../../../profile_setup/domain/faculty_catalog.dart';
import '../../domain/feed_preferences.dart';

/// Feuille des filtres du swipe : tranche d'âge, profils vérifiés seulement, filières. Pas de choix du genre : un garçon voit
/// des filles et inversement, c'est la règle.
/// Retourne les nouvelles préférences, ou null si la personne ferme sans appliquer.
Future<FeedPreferences?> showFiltersSheet(BuildContext context, {required FeedPreferences current}) {
  return showModalBottomSheet<FeedPreferences>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => FiltersSheet(current: current),
  );
}

class FiltersSheet extends StatefulWidget {
  const FiltersSheet({super.key, required this.current});

  final FeedPreferences current;

  @override
  State<FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<FiltersSheet> {
  late FeedPreferences _draft = widget.current;

  void _toggleFiliere(String id, bool selected) {
    final next = {..._draft.filieres};
    selected ? next.add(id) : next.remove(id);
    setState(() => _draft = _draft.copyWith(filieres: next));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = MediaQuery.sizeOf(context).height * 0.85;

    return SizedBox(
      height: height,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              children: [
                Text('Filtres', style: theme.textTheme.displaySmall),
                const SizedBox(height: 24),
                Text('Âge : de ${_draft.ageMin} à ${_draft.ageMax}${_draft.ageMax >= FeedPreferences.maxAge ? '+' : ''} ans', style: theme.textTheme.titleLarge),
                RangeSlider(
                  values: RangeValues(_draft.ageMin.toDouble(), _draft.ageMax.toDouble()),
                  min: FeedPreferences.minAge.toDouble(),
                  max: FeedPreferences.maxAge.toDouble(),
                  divisions: FeedPreferences.maxAge - FeedPreferences.minAge,
                  labels: RangeLabels('${_draft.ageMin}', '${_draft.ageMax}'),
                  onChanged: (v) => setState(() => _draft = _draft.copyWith(ageMin: v.start.round(), ageMax: v.end.round())),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Profils vérifiés seulement', style: theme.textTheme.titleMedium),
                  subtitle: const Text('Ceux dont l’identité a été contrôlée.'),
                  value: _draft.onlyVerified,
                  onChanged: (v) => setState(() => _draft = _draft.copyWith(onlyVerified: v)),
                ),
                const SizedBox(height: 20),
                Text('Filières', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text('Aucune sélection : toutes les filières.', style: theme.textTheme.bodyMedium),
                for (final faculty in FacultyCatalog.all) ...[
                  const SizedBox(height: 16),
                  Text(faculty.sigle, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final filiere in faculty.filieres)
                        FilterChip(
                          label: Text(filiere.name),
                          selected: _draft.filieres.contains(filiere.id),
                          onSelected: (value) => _toggleFiliere(filiere.id, value),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PrimaryButton(label: 'Appliquer', onPressed: () => Navigator.of(context).pop(_draft)),
                  TextLinkButton(
                    label: 'Réinitialiser',
                    color: theme.colorScheme.primary,
                    onPressed: () => setState(() => _draft = const FeedPreferences()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
