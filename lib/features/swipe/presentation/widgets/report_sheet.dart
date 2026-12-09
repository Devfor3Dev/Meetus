import 'package:flutter/material.dart';

import '../../domain/feed_preferences.dart';

/// Choix du motif d'un signalement. Retourne le motif, ou null si la personne ferme la feuille.
Future<ReportReason?> showReportSheet(BuildContext context, {required String name}) {
  return showModalBottomSheet<ReportReason>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Pourquoi signaler $name ?', style: Theme.of(context).textTheme.titleLarge),
          ),
          for (final reason in ReportReason.values)
            ListTile(
              title: Text(reason.label),
              onTap: () => Navigator.of(context).pop(reason),
            ),
        ],
      ),
    ),
  );
}

/// Confirmation avant de bloquer. Retourne true si la personne confirme.
Future<bool> confirmBlock(BuildContext context, {required String name}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Bloquer $name ?'),
      content: const Text('Vous ne vous verrez plus dans Loveline. Tu pourras toujours le signaler ensuite.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annuler')),
        TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Bloquer')),
      ],
    ),
  );
  return result ?? false;
}
