import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/constants/app_assets.dart';
import '../../../../../core/widgets/lottie_asset.dart';
import '../../../../../core/widgets/primary_button.dart';
import '../../../../../core/widgets/text_link_button.dart';
import '../../../application/auth_flow_controller.dart';
import '../../../domain/otp_rules.dart';
import '../auth_step_scaffold.dart';
import '../otp_code_field.dart';

/// Code reçu par e-mail. Sert à confirmer une inscription comme à finir une connexion.
///
/// Le parcours attendu : « Ouvrir ma messagerie », copier le code, revenir ici et le
/// coller. Le bouton « Coller le code » lit le presse-papiers et n'accepte que six
/// chiffres. Le bouton de l'e-mail, lui, ramène dans l'application par
/// `loveline://otp`.
class OtpStep extends ConsumerStatefulWidget {
  const OtpStep({super.key});

  @override
  ConsumerState<OtpStep> createState() => _OtpStepState();
}

class _OtpStepState extends ConsumerState<OtpStep> with WidgetsBindingObserver {
  final TextEditingController _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _code.dispose();
    super.dispose();
  }

  void _submit(String code) {
    FocusScope.of(context).unfocus();
    ref.read(authFlowControllerProvider.notifier).submitOtp(code);
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final found = OtpRules.extractFrom(data?.text ?? '');
    if (!mounted) return;
    if (found == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Je ne trouve pas de code à 6 chiffres dans ce que tu as copié.")),
      );
      return;
    }
    _code.text = found;
  }

  Future<void> _openMail() async {
    final opened = await ref.read(authFlowControllerProvider.notifier).openMailApp();
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Ouvre ton application mail à la main.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(authFlowControllerProvider.select((s) => s.suggestedCode), (_, code) {
      if (code == null) return;
      _code.text = code;
      ref.read(authFlowControllerProvider.notifier).consumeSuggestedCode();
    });

    final state = ref.watch(authFlowControllerProvider);
    final controller = ref.read(authFlowControllerProvider.notifier);
    final theme = Theme.of(context);
    final canResend = state.resendSeconds == 0 && !state.isLoading;

    return AuthStepScaffold(
      title: 'Entre le code\nreçu par e-mail.',
      subtitle: 'Nous l’avons envoyé à ${state.email}. Copie-le dans ta messagerie, '
          'puis reviens le coller ici.',
      onBack: controller.back,
      errorMessage: state.errorMessage,
      infoMessage: state.infoMessage,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListenableBuilder(
            listenable: _code,
            builder: (context, _) => PrimaryButton(
              label: state.isLoading ? 'Vérification…' : 'Valider',
              onPressed: state.isLoading || _code.text.length != OtpRules.length
                  ? null
                  : () => _submit(_code.text),
            ),
          ),
          const SizedBox(height: 4),
          TextLinkButton(
            label: canResend
                ? 'Je n’ai rien reçu, renvoyer le code'
                : 'Renvoyer le code dans ${state.resendSeconds} s',
            color: theme.colorScheme.primary,
            onPressed: canResend ? controller.resendOtp : null,
          ),
          TextLinkButton(
            label: 'Modifier l’adresse',
            color: theme.colorScheme.primary,
            onPressed: controller.editEmail,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: LottieAsset(
              name: AppAssets.lottieEmail,
              height: 120,
              fallback: Icon(Icons.mark_email_read_outlined, size: 56, color: theme.colorScheme.primary),
            ),
          ),
          const SizedBox(height: 16),
          OtpCodeField(
            controller: _code,
            enabled: !state.isLoading,
            hasError: state.errorMessage != null,
            onCompleted: _submit,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextLinkButton(
                  label: 'Coller le code',
                  color: theme.colorScheme.primary,
                  onPressed: state.isLoading ? null : _paste,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextLinkButton(
                  label: 'Ouvrir ma messagerie',
                  color: theme.colorScheme.primary,

                  onPressed: _openMail,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
