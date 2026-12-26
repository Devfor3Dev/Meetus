import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/palette.dart';
import '../../../profile_setup/domain/gender.dart';
import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../application/chat_providers.dart';
import '../../domain/chat_models.dart';
import 'partner_avatar.dart';

DateTime? _lastPrompt;

/// Fenêtre « telle personne t'attend » : à l'ouverture de l'application et au retour, une fois par heure
/// au plus, pour la fille qui a des matchs auxquels elle n'a pas encore écrit. Renvoie vrai si elle veut écrire.
Future<bool> maybeShowWaitingPrompt(BuildContext context, WidgetRef ref) async {
  final me = ref.read(chatMeProvider);
  if (me.gender != Gender.female) return false;
  final now = DateTime.now();
  if (_lastPrompt != null && now.difference(_lastPrompt!) < const Duration(hours: 1)) return false;
  final waiting = ref.read(chatListProvider).waiting(now);
  if (waiting.isEmpty) return false;
  _lastPrompt = now;

  final write = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFF17171B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(
        waiting.length == 1 ? '${waiting.first.partner.firstName} t’attend' : '${waiting.length} personnes t’attendent',
        style: exo(20, FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in waiting.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  PartnerAvatar(partner: c.partner, size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.partner.headline, style: exo(15.5, FontWeight.w600)),
                        Text('Il reste ${formatRemaining(c.remaining(now))}',
                            style: exo(13, FontWeight.w500, color: Palette.flame)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'Sans message de ta part, la conversation disparaît au bout de 24 h.',
            style: exo(13.5, FontWeight.w400, color: Colors.white60, height: 1.4),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Plus tard')),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Écrire', style: TextStyle(color: Palette.flame)),
        ),
      ],
    ),
  );
  return write ?? false;
}
