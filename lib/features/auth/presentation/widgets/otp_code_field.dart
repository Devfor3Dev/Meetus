import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/otp_rules.dart';

/// Saisie d'un code à six chiffres : on a six cases , un seul champ de texte
/// transparent par-dessus. Un  seul champ e garde le collage, la saisie semi-automatique
/// du code reçu par SMS ou e-mail (`oneTimeCode`) et les lecteurs d'écran, ce que six
/// champs séparés cassent.
class OtpCodeField extends StatefulWidget {
  const OtpCodeField({
    super.key,
    required this.controller,
    required this.onCompleted,
    this.hasError = false,
    this.enabled = true,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final ValueChanged<String> onCompleted;
  final bool hasError;
  final bool enabled;
  final bool autofocus;

  @override
  State<OtpCodeField> createState() => _OtpCodeFieldState();
}

class _OtpCodeFieldState extends State<OtpCodeField> {
  final FocusNode _focus = FocusNode();
  String _lastCompleted = '';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onChanged() {
    final text = widget.controller.text;
    setState(() {});
    if (text.length == OtpRules.length && text != _lastCompleted) {
      _lastCompleted = text;
      widget.onCompleted(text);
    }
    if (text.length < OtpRules.length) _lastCompleted = '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = widget.controller.text;
    final focused = _focus.hasFocus;

    return Semantics(
      label: 'Code de vérification à ${OtpRules.length} chiffres',
      textField: true,
      child: Stack(
        children: [
          Row(
            children: [
              for (var i = 0; i < OtpRules.length; i++) ...[
                Expanded(
                  child: _Cell(
                    character: i < text.length ? text[i] : '',
                    active: focused && widget.enabled && i == text.length.clamp(0, OtpRules.length - 1),
                    error: widget.hasError,
                  ),
                ),
                if (i < OtpRules.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0.011,
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                enabled: widget.enabled,
                autofocus: widget.autofocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                enableSuggestions: false,
                autocorrect: false,
                enableInteractiveSelection: false,
                showCursor: false,
                cursorColor: Colors.transparent,
                style: TextStyle(color: scheme.onSurface, fontSize: 1),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  counterText: '',
                  isCollapsed: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(OtpRules.length),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.character, required this.active, required this.error});

  final String character;
  final bool active;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final border = error ? scheme.error : (active ? scheme.primary : scheme.outline);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: active || error ? 2 : 1.5),
        boxShadow: active
            ? [BoxShadow(color: scheme.primary.withAlpha(0x59), blurRadius: 16, spreadRadius: 0)]
            : null,
      ),
      child: ExcludeSemantics(
        child: Text(
          character,
          style: theme.textTheme.displayMedium?.copyWith(color: scheme.onSurface, height: 1),
        ),
      ),
    );
  }
}
