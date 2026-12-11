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
    final p = context.lotus;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            onPressed: () =>
                onChanged(LotusFormatters.changeMonth(selectedMonth, -1)),
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
            color: p.textSecondary,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            tooltip: 'Mês anterior',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              LotusFormatters.formatMonthYear(selectedMonth),
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: () =>
                onChanged(LotusFormatters.changeMonth(selectedMonth, 1)),
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            color: p.textSecondary,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            tooltip: 'Próximo mês',
          ),
        ],
      ),
    );
  }
}
