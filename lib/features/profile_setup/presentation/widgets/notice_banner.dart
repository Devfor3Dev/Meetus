import 'package:flutter/material.dart';

class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key, required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(
            'assets/images/warning.png',
            width: double.infinity,
            height: 140,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '• $line',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: const Color(0xFFE0E0E0),
                height: 1.4,
              ),
            ),
          ),
      ],
    );
  }
}
