import 'package:material_ui/material_ui.dart';

import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

class MonthSelector extends StatelessWidget {
  const MonthSelector({
    super.key,
    required this.selectedMonth,
    required this.onChanged,
  });

  final DateTime selectedMonth;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: LotusColors.secondaryBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: LotusColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            onPressed: () =>
                onChanged(LotusFormatters.changeMonth(selectedMonth, -1)),
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
            color: LotusColors.secondaryText,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            padding: EdgeInsets.zero,
            splashRadius: 16,
            tooltip: 'Mês anterior',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              LotusFormatters.formatMonthYear(selectedMonth),
              style: const TextStyle(
                color: LotusColors.primaryText,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: () =>
                onChanged(LotusFormatters.changeMonth(selectedMonth, 1)),
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            color: LotusColors.secondaryText,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            padding: EdgeInsets.zero,
            splashRadius: 16,
            tooltip: 'Próximo mês',
          ),
        ],
      ),
    );
  }
}
