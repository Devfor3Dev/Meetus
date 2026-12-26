import 'package:flutter/material.dart';

/// Fond d'une carte tant que le média charge, ou quand il est indisponible : une surface noire/sombre avec icône discrète.
class ProfilePlaceholder extends StatelessWidget {
  const ProfilePlaceholder({super.key, required this.profileId, required this.initial});

  final int profileId;
  final String initial;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF141416),
      child: Center(
        child: ExcludeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_outline_rounded, size: 48, color: Colors.white24),
              if (initial.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
