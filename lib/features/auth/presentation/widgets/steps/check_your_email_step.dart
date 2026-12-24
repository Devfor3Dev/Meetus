import 'package:flutter/material.dart';

import 'otp_step.dart';

/// Redirige vers [OtpStep] pour que la saisie du code à 6 chiffres soit toujours disponible.
class CheckYourEmailStep extends StatelessWidget {
  const CheckYourEmailStep({super.key});

  @override
  Widget build(BuildContext context) {
    return const OtpStep();
  }
}
