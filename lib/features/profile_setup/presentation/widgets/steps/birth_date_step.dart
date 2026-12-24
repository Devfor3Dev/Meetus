import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/widgets/inline_error.dart';
import '../../../../../core/widgets/primary_button.dart';
import '../../../application/profile_setup_controller.dart';
import '../../../domain/birth_date_rules.dart';
import '../../../domain/profile_step.dart';
import '../date_wheel.dart';
import '../setup_scaffold.dart';

class BirthDateStep extends ConsumerStatefulWidget {
  const BirthDateStep({super.key});

  @override
  ConsumerState<BirthDateStep> createState() => _BirthDateStepState();
}

class _BirthDateStepState extends ConsumerState<BirthDateStep> {
  late final DateTime _today = DateTime.now();
  late DateTime _date;

  /// Tant que la personne n'a pas touché une roue, la date proposée n'est qu'une
  /// suggestion : on ne la laisse pas passer sans geste.
  late bool _touched;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(profileSetupControllerProvider).draft.birthDate;
    _touched = saved != null;
    _date = saved ?? BirthDateRules.suggestion(_today);
  }

  Future<void> _continue() async {
    final controller = ref.read(profileSetupControllerProvider.notifier);
    await controller.setBirthDate(_date);
    await controller.next();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = ref.read(profileSetupControllerProvider.notifier);
    final issue = BirthDateRules.validate(_date, _today);
    final age = BirthDateRules.ageOn(_date, _today);
    final latest = _today.year - BirthDateRules.minAge;
    final earliest = _today.year - BirthDateRules.maxAge;

    return SetupScaffold(
      step: ProfileStep.birthDate,
      title: 'Ta date\nde naissance.',
      subtitle: 'Seul ton âge sera visible sur ton profil.',
      onBack: controller.back,
      footer: PrimaryButton(
        label: 'Continuer',
        onPressed: _touched && issue == null ? _continue : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DateWheel(
            initial: _date,
            minYear: earliest,
            maxYear: latest,
            onChanged: (date) => setState(() {
              _date = date;
              _touched = true;
            }),
          ),
          const SizedBox(height: 20),
          Semantics(
            liveRegion: true,
            child: issue != null && _touched
                ? InlineError(message: BirthDateRules.messageFor(issue))
                : Text(
                    _touched ? 'Tu as $age ans.' : 'Fais défiler pour choisir.',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: _touched ? theme.colorScheme.onSurface : null,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
