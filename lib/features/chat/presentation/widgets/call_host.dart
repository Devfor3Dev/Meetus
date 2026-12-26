import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chat_providers.dart';
import '../../domain/call_models.dart';
import '../screens/incoming_call_screen.dart';

/// Écoute les invitations d'appel et ouvre l'écran d'appel entrant par-dessus l'application.
/// À placer une fois, sous le `Navigator`, par exemple dans le `Stack` de l'écran principal.
class CallHost extends ConsumerStatefulWidget {
  const CallHost({super.key});

  @override
  ConsumerState<CallHost> createState() => _CallHostState();
}

class _CallHostState extends ConsumerState<CallHost> {
  String? _ringing;

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<CallEvent>>(callEventsProvider, (_, next) {
      final event = next.valueOrNull;
      if (event is! CallInvite || event.call.id == _ringing) return;
      _ringing = event.call.id;
      Navigator.of(context)
          .push(MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => IncomingCallScreen(call: event.call),
          ))
          .whenComplete(() => _ringing = null);
    });
    return const SizedBox.shrink();
  }
}
