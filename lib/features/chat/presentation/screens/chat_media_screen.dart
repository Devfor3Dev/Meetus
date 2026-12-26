import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../swipe/presentation/widgets/swipe_metrics.dart';
import '../../domain/chat_models.dart';

/// Photos, GIF et stickers échangés dans la discussion, en grille.
class ChatMediaScreen extends StatelessWidget {
  const ChatMediaScreen({super.key, required this.messages});

  final List<ChatMessage> messages;

  @override
  Widget build(BuildContext context) {
    final media = [
      for (final m in messages.reversed)
        if (m.mediaUrl != null && m.kind != MessageKind.voice) m,
    ];
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0D),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101014),
        foregroundColor: Colors.white,
        title: Text('Médias', style: exo(18, FontWeight.w600)),
      ),
      body: media.isEmpty
          ? Center(child: Text('Aucun média échangé', style: exo(15, FontWeight.w400, color: Colors.white60)))
          : GridView.builder(
              padding: const EdgeInsets.all(4),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3, mainAxisSpacing: 3, crossAxisSpacing: 3),
              itemCount: media.length,
              itemBuilder: (context, i) {
                final url = media[i].mediaUrl!;
                return url.startsWith('http')
                    ? CachedNetworkImage(imageUrl: url, fit: BoxFit.cover)
                    : Image.file(File(url), fit: BoxFit.cover);
              },
            ),
    );
  }
}
