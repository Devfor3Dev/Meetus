import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/loveline_colors.dart';
import '../../domain/birth_date_rules.dart';

/// Trois roues : jour, mois, année. Chacune accroche sur la ligne du milieu, avec un
/// léger retour au toucher à chaque cran. Le jour est ramené au dernier jour du mois
/// si besoin (31 février devient 28 ou 29 février) et la roue des jours suit.
class DateWheel extends StatefulWidget {
  const DateWheel({
    super.key,
    required this.initial,
    required this.minYear,
    required this.maxYear,
    required this.onChanged,
  });

  final DateTime initial;
  final int minYear;
  final int maxYear;
  final ValueChanged<DateTime> onChanged;

  @override
  State<DateWheel> createState() => _DateWheelState();
}

class _DateWheelState extends State<DateWheel> {
  static const double _extent = 54;
  static const int _visibleRows = 5;

  late int _day = widget.initial.day;
  late int _month = widget.initial.month;
  late int _year = widget.initial.year.clamp(widget.minYear, widget.maxYear).toInt();

  late final FixedExtentScrollController _dayController =
      FixedExtentScrollController(initialItem: _day - 1);
  late final FixedExtentScrollController _monthController =
      FixedExtentScrollController(initialItem: _month - 1);
  late final FixedExtentScrollController _yearController =
      FixedExtentScrollController(initialItem: _year - widget.minYear);

  @override
  void dispose() {
    _dayController.dispose();
    _monthController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  void _changed() {
    HapticFeedback.selectionClick();
    final date = BirthDateRules.clamped(_year, _month, _day);
    if (date.day != _day) {
      _day = date.day;
      _dayController.animateToItem(
        _day - 1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
    widget.onChanged(date);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<LovelineColors>()!;
    final yearCount = widget.maxYear - widget.minYear + 1;

    return Semantics(
      label: 'Date de naissance, trois roues : jour, mois et année',
      child: SizedBox(
        height: _extent * _visibleRows,
        child: Stack(
          alignment: Alignment.center,
          children: [
            IgnorePointer(
              child: Container(
                height: _extent,
                decoration: BoxDecoration(
                  color: colors.glass,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.colorScheme.primary.withAlpha(0x99), width: 1.5),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _wheel(
                    controller: _dayController,
                    count: 31,
                    label: (i) => (i + 1).toString().padLeft(2, '0'),
                    onSelected: (i) {
                      _day = i + 1;
                      _changed();
                    },
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: _wheel(
                    controller: _monthController,
                    count: 12,
                    label: (i) => BirthDateRules.monthNames[i],
                    onSelected: (i) {
                      _month = i + 1;
                      _changed();
                    },
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: _wheel(
                    controller: _yearController,
                    count: yearCount,
                    label: (i) => '${widget.minYear + i}',
                    onSelected: (i) {
                      _year = widget.minYear + i;
                      _changed();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required String Function(int index) label,
    required ValueChanged<int> onSelected,
  }) {
    final style = Theme.of(context).textTheme.headlineMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w500,
        );
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: _extent,
      diameterRatio: 2.4,
      perspective: 0.003,
      overAndUnderCenterOpacity: 0.32,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: onSelected,
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: count,
        builder: (context, index) => Center(child: Text(label(index), style: style)),
      ),
    );
  }
}
