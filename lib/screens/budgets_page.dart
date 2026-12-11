import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import '../widgets/add_edit_category_sheet.dart';
import '../widgets/add_edit_goal_sheet.dart';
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
  int _section = 0; // 0 = Limites mensais, 1 = Metas (Caixinhas)

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final store = widget.store;
    final hideBalance = store.hideBalance;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = constraints.maxWidth >= 760 ? 24.0 : 18.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(hPad, 18, hPad, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _section == 0 ? 'Limites' : 'Metas',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (_section == 0) ...<Widget>[
                        MonthSelector(
                          selectedMonth: _selectedMonth,
                          onChanged: (month) =>
                              setState(() => _selectedMonth = month),
                        ),
                        const SizedBox(width: 8),
                      ],
                      IconButton(
                        onPressed: () {
                          if (_section == 0) {
                            AddEditCategoryBottomSheet.show(context, store);
                          } else {
                            AddEditGoalSheet.show(context, store);
                          }
                        },
                        icon: Icon(
                          Icons.add_rounded,
                          color: p.textPrimary,
                          size: 22,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: p.surface,
                          side: BorderSide(color: p.border),
                          fixedSize: const Size(36, 36),
                          padding: EdgeInsets.zero,
                        ),
                        tooltip:
                            _section == 0 ? 'Nova categoria' : 'Nova meta',
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Segmented switcher: Limites mensais | Metas (Caixinhas)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: <Widget>[
                    _SectionPill(
                      label: 'Limites mensais',
                      selected: _section == 0,
                      onTap: () => setState(() => _section = 0),
                    ),
                    _SectionPill(
                      label: 'Metas (Caixinhas)',
                      selected: _section == 1,
                      onTap: () => setState(() => _section = 1),
                    ),
                  ],
                ),
              ),

              if (_section == 0)
                _buildBudgetsSection(context, store, hideBalance)
              else
                _buildGoalsSection(context, store, hideBalance),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBudgetsSection(
    BuildContext context,
    LotusStore store,
    bool hideBalance,
  ) {
    final p = context.lotus;
    final expenseCategories = store.categoriesByType('despesa');
    var totalLimit = 0.0;
    var totalSpent = 0.0;
    for (final cat in expenseCategories) {
      totalLimit += cat.monthlyLimit;
      totalSpent += store.spentForCategory(cat, _selectedMonth);
    }
    final overallProgress = store.budgetProgress(totalSpent, totalLimit);
    final overallPct =
        totalLimit > 0 ? (totalSpent / totalLimit * 100).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (totalLimit > 0) ...<Widget>[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Orçamento total do mês',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$overallPct% usado',
                      style: TextStyle(
                        color: overallProgress >= 0.9 ? p.expense : p.income,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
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
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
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
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 14,
                          fontFeatures: LotusColors.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: overallProgress,
                    minHeight: 6,
                    backgroundColor: p.border,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      overallProgress >= 0.9 ? p.expense : p.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'Por categoria (toque para editar)',
          style: TextStyle(color: p.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 10),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: p.border),
          ),
          child: Column(
            children: List<Widget>.generate(
              expenseCategories.length,
              (index) {
                final cat = expenseCategories[index];
                final spent = store.spentForCategory(cat, _selectedMonth);
                final hasLimit = cat.monthlyLimit > 0;
                final progress = store.budgetProgress(spent, cat.monthlyLimit);
                final rawPct =
                    hasLimit ? (spent / cat.monthlyLimit * 100).round() : 0;
                final isCritical = hasLimit && rawPct >= 90;
                final barColor = isCritical ? p.expense : cat.color;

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
                            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    hideBalance
                                        ? 'R\$ ••••'
                                        : LotusFormatters.formatCurrency(spent),
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: LotusColors.tabularFigures,
                                    ),
                                  ),
                                  if (hasLimit) ...<Widget>[
                                    const SizedBox(width: 6),
                                    Text(
                                      hideBalance
                                          ? '/ ••••'
                                          : '/ ${LotusFormatters.formatCurrency(cat.monthlyLimit)}',
                                      style: TextStyle(
                                        color:
                                            isCritical ? p.expense : p.textMuted,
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
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 4.5,
                                    backgroundColor: p.borderSubtle,
                                    valueColor:
                                        AlwaysStoppedAnimation<Color>(barColor),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (index != expenseCategories.length - 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Divider(
                          height: 1,
                          thickness: 0.7,
                          color: p.borderSubtle,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGoalsSection(
    BuildContext context,
    LotusStore store,
    bool hideBalance,
  ) {
    final p = context.lotus;
    final goals = store.goals;
    final totalSaved = store.totalGoalsSaved;
    final totalTarget = store.totalGoalsTarget;
    final overallProgress =
        totalTarget > 0 ? (totalSaved / totalTarget).clamp(0.0, 1.0) : 0.0;
    final overallPct =
        totalTarget > 0 ? (totalSaved / totalTarget * 100).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Total guardado nas caixinhas',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$overallPct% da meta',
                    style: TextStyle(
                      color: p.income,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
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
                    value: totalSaved,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: p.income,
                    decimalColor: p.income.withValues(alpha: 0.55),
                    hide: hideBalance,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      hideBalance
                          ? '/ R\$ ••••'
                          : '/ ${LotusFormatters.formatCurrency(totalTarget)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 14,
                        fontFeatures: LotusColors.tabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: overallProgress,
                  minHeight: 6,
                  backgroundColor: p.border,
                  valueColor: AlwaysStoppedAnimation<Color>(p.income),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Toque na meta para editar ou em "+ Aporte" para guardar',
          style: TextStyle(color: p.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 10),
        if (goals.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: p.border),
            ),
            child: Text(
              'Nenhuma meta criada ainda. Toque no "+" acima para criar sua primeira caixinha.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.textMuted, fontSize: 13),
            ),
          )
        else
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: List<Widget>.generate(goals.length, (index) {
                final goal = goals[index];
                return Column(
                  children: <Widget>[
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => AddEditGoalSheet.show(
                          context,
                          store,
                          existing: goal,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 15,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Text(
                                    goal.icon,
                                    style: const TextStyle(fontSize: 19),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          goal.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          hideBalance
                                              ? 'R\$ •••• de R\$ ••••'
                                              : '${LotusFormatters.formatCurrency(goal.currentAmount)} de ${LotusFormatters.formatCurrency(goal.targetAmount)} · ${goal.percentage}%',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textMuted,
                                            fontSize: 12,
                                            fontFeatures:
                                                LotusColors.tabularFigures,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed: () => showGoalContributeDialog(
                                      context,
                                      store,
                                      goal,
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: p.primary,
                                      backgroundColor:
                                          p.primary.withValues(alpha: 0.08),
                                      side: BorderSide(
                                        color: p.primary.withValues(alpha: 0.35),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      minimumSize: const Size(0, 32),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: const Text(
                                      '+ Aporte',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: goal.progress,
                                  minHeight: 4.5,
                                  backgroundColor: p.borderSubtle,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    goal.isCompleted ? p.income : goal.color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (index != goals.length - 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Divider(
                          height: 1,
                          thickness: 0.7,
                          color: p.borderSubtle,
                        ),
                      ),
                  ],
                );
              }),
            ),
          ),
      ],
    );
  }
}

class _SectionPill extends StatelessWidget {
  const _SectionPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? p.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? Colors.white : p.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
