import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../swipe/presentation/widgets/profile_placeholder.dart';
import '../../domain/chat_models.dart';

/// Photo ronde du profil, ou son dégradé avec l'initiale tant qu'elle manque.
class PartnerAvatar extends StatelessWidget {
  const PartnerAvatar({super.key, required this.partner, this.size = 40});

  final ChatPartner partner;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = partner.avatarUrl;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: url == null || url.isEmpty
            ? ProfilePlaceholder(profileId: partner.id, initial: partner.firstName.characters.first)
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (context, _) => ProfilePlaceholder(profileId: partner.id, initial: partner.firstName),
                errorWidget: (context, _, __) => ProfilePlaceholder(profileId: partner.id, initial: partner.firstName),
              ),
      ),
    );
  }
}
