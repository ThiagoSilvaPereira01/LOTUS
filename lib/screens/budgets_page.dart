import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import '../widgets/add_edit_category_sheet.dart';
import '../widgets/month_selector.dart';
import '../widgets/split_currency_text.dart';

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
    final overallPct =
        totalLimit > 0 ? (totalSpent / totalLimit * 100).round() : 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = constraints.maxWidth >= 760 ? 24.0 : 20.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Clean header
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
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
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
                          Icons.add_rounded,
                          color: LotusColors.primaryText,
                          size: 22,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: LotusColors.secondaryBackground,
                          side: const BorderSide(color: LotusColors.border),
                          fixedSize: const Size(34, 34),
                          padding: EdgeInsets.zero,
                        ),
                        tooltip: 'Nova categoria',
                      ),
                    ],
                  ),
                ],
              ),

              // Editorial budget total directly on #0A0A0A
              if (totalLimit > 0) ...<Widget>[
                const SizedBox(height: 28),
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
                      '$overallPct% usado',
                      style: TextStyle(
                        color: overallProgress >= 0.9
                            ? LotusColors.primary
                            : LotusColors.secondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: LotusColors.tabularFigures,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    SplitCurrencyText(
                      value: totalSpent,
                      fontSize: 32,
                      fontWeight: FontWeight.w600,
                      hide: hideBalance,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        hideBalance
                            ? '/ R\$ ••••'
                            : '/ ${LotusFormatters.formatCurrency(totalLimit)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: LotusColors.mutedText,
                          fontSize: 14,
                          fontFeatures: LotusColors.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: overallProgress,
                    minHeight: 4,
                    backgroundColor: LotusColors.border,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      overallProgress >= 0.9
                          ? LotusColors.primary
                          : LotusColors.primaryText,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 28),

              const Text(
                'Por categoria (toque para editar)',
                style: TextStyle(
                  color: LotusColors.mutedText,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 10),

              // Single clean grouped list with razor-thin progress bars
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: LotusColors.secondaryBackground,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: LotusColors.border),
                ),
                child: Column(
                  children: List<Widget>.generate(
                    expenseCategories.length,
                    (index) {
                      final cat = expenseCategories[index];
                      final spent = store.spentForCategory(cat, _selectedMonth);
                      final hasLimit = cat.monthlyLimit > 0;
                      final progress =
                          store.budgetProgress(spent, cat.monthlyLimit);
                      final rawPct = hasLimit
                          ? (spent / cat.monthlyLimit * 100).round()
                          : 0;
                      final isCritical = hasLimit && rawPct >= 90;
                      final barColor =
                          isCritical ? LotusColors.primary : cat.color;

                      return Column(
                        children: <Widget>[
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => AddEditCategoryBottomSheet.show(
                                context,
                                store,
                                existing: cat,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 15,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        Text(
                                          cat.icon,
                                          style: const TextStyle(fontSize: 18),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            cat.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: LotusColors.primaryText,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          hideBalance
                                              ? 'R\$ ••••'
                                              : LotusFormatters.formatCurrency(
                                                  spent,
                                                ),
                                          style: const TextStyle(
                                            color: LotusColors.primaryText,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            fontFeatures:
                                                LotusColors.tabularFigures,
                                          ),
                                        ),
                                        if (hasLimit) ...<Widget>[
                                          const SizedBox(width: 6),
                                          Text(
                                            hideBalance
                                                ? '/ ••••'
                                                : '/ ${LotusFormatters.formatCurrency(cat.monthlyLimit)}',
                                            style: TextStyle(
                                              color: isCritical
                                                  ? LotusColors.primary
                                                  : LotusColors.mutedText,
                                              fontSize: 12,
                                              fontFeatures:
                                                  LotusColors.tabularFigures,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (hasLimit) ...<Widget>[
                                      const SizedBox(height: 10),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(3),
                                        child: LinearProgressIndicator(
                                          value: progress,
                                          minHeight: 3.5,
                                          backgroundColor:
                                              LotusColors.borderSubtle,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                            barColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (index != expenseCategories.length - 1)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16),
                              child: Divider(
                                height: 1,
                                thickness: 0.6,
                                color: LotusColors.border,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
