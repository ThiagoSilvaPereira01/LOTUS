import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import '../widgets/add_edit_category_sheet.dart';
import '../widgets/month_selector.dart';

class BudgetsPage extends StatefulWidget {
  const BudgetsPage({
    super.key,
    required this.store,
  });

  final LotusStore store;

  @override
  State<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends State<BudgetsPage> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final expenseCategories = store.categoriesByType('despesa');
    final hideBalance = store.hideBalance;

    var totalLimit = 0.0;
    var totalSpent = 0.0;
    for (final cat in expenseCategories) {
      totalLimit += cat.monthlyLimit;
      totalSpent += store.spentForCategory(cat, _selectedMonth);
    }
    final overallProgress = store.budgetProgress(totalSpent, totalLimit);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Limites',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: LotusColors.primaryText,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Row(
                children: <Widget>[
                  MonthSelector(
                    selectedMonth: _selectedMonth,
                    onChanged: (month) =>
                        setState(() => _selectedMonth = month),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () =>
                        AddEditCategoryBottomSheet.show(context, store),
                    icon: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: LotusColors.primary,
                      size: 26,
                    ),
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: EdgeInsets.zero,
                    tooltip: 'Nova categoria',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Overall Monthly Budget Card
          if (totalLimit > 0) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: LotusColors.secondaryBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: LotusColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'Orçamento total do mês',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: LotusColors.secondaryText,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(totalSpent / totalLimit * 100).round()}% usado',
                        style: TextStyle(
                          color: overallProgress >= 0.9
                              ? LotusColors.primary
                              : LotusColors.secondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    hideBalance
                        ? 'R\$ •••• de R\$ ••••'
                        : '${LotusFormatters.formatCurrency(totalSpent)} de ${LotusFormatters.formatCurrency(totalLimit)}',
                    style: const TextStyle(
                      color: LotusColors.primaryText,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: overallProgress,
                      minHeight: 8,
                      backgroundColor: LotusColors.border,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        overallProgress >= 0.9
                            ? LotusColors.primary
                            : LotusColors.secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Category Budget Cards
          const Text(
            'Toque em uma categoria para ajustar o limite',
            style: TextStyle(
              color: LotusColors.secondaryText,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 10),
          ...expenseCategories.map((cat) {
            final spent = store.spentForCategory(cat, _selectedMonth);
            final hasLimit = cat.monthlyLimit > 0;
            final progress = store.budgetProgress(spent, cat.monthlyLimit);
            final rawPct = hasLimit ? (spent / cat.monthlyLimit * 100).round() : 0;
            final isCritical = hasLimit && rawPct >= 90;
            final barColor = isCritical
                ? LotusColors.primary
                : (rawPct >= 75 ? LotusColors.warning : cat.color);

            return GestureDetector(
              onTap: () => AddEditCategoryBottomSheet.show(
                context,
                store,
                existing: cat,
              ),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: LotusColors.secondaryBackground,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isCritical
                        ? LotusColors.primary.withValues(alpha: 0.5)
                        : LotusColors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cat.color.withValues(alpha: 0.14),
                            border: Border.all(
                              color: cat.color.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            cat.icon,
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                cat.name,
                                style: const TextStyle(
                                  color: LotusColors.primaryText,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                hasLimit
                                    ? (hideBalance
                                        ? 'Limite: R\$ ••••'
                                        : 'Limite: ${LotusFormatters.formatCurrency(cat.monthlyLimit)}')
                                    : 'Sem limite mensal definido',
                                style: const TextStyle(
                                  color: LotusColors.secondaryText,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              hideBalance
                                  ? 'R\$ ••••'
                                  : LotusFormatters.formatCurrency(spent),
                              style: const TextStyle(
                                color: LotusColors.primaryText,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (hasLimit) ...<Widget>[
                              const SizedBox(height: 2),
                              Text(
                                rawPct > 100
                                    ? 'Estourou ($rawPct%)'
                                    : '$rawPct% usado',
                                style: TextStyle(
                                  color: isCritical
                                      ? LotusColors.primary
                                      : LotusColors.secondaryText,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    if (hasLimit) ...<Widget>[
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: LotusColors.border,
                          valueColor: AlwaysStoppedAnimation<Color>(barColor),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
