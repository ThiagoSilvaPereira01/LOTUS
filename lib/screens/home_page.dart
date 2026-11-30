import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/cashflow_bar_chart.dart';
import '../widgets/month_selector.dart';
import '../widgets/recurring_bills_sheet.dart';
import '../widgets/transaction_tile.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    required this.onViewAllTransactions,
  });

  final LotusStore store;
  final VoidCallback onViewAllTransactions;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  int _touchedSliceIndex = -1;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final hideBalance = store.hideBalance;
    final balance = store.totalBalance;
    final income = store.monthlyTotal(_selectedMonth, 'receita');
    final expense = store.monthlyTotal(_selectedMonth, 'despesa');
    final slices = store.expenseSlicesForMonth(_selectedMonth);
    final latest = store.latestTransactions(5, _selectedMonth);
    final cashflowPoints = store.sixMonthCashflow(_selectedMonth);
    final pendingRecurring = store.pendingRecurringForMonth(_selectedMonth);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: LotusColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'LOTUS',
                          style: TextStyle(
                            color: LotusColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.0,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Olá, ${store.userName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: LotusColors.primaryText,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              MonthSelector(
                selectedMonth: _selectedMonth,
                onChanged: (month) {
                  setState(() {
                    _selectedMonth = month;
                    _touchedSliceIndex = -1;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Balance Card with Eye Toggle
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: LotusColors.secondaryBackground,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: LotusColors.border),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  LotusColors.secondaryBackground,
                  LotusColors.primary.withValues(alpha: 0.08),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text(
                      'Saldo atual',
                      style: TextStyle(
                        color: LotusColors.secondaryText,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    IconButton(
                      onPressed: store.toggleHideBalance,
                      icon: Icon(
                        hideBalance
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 20,
                        color: LotusColors.secondaryText,
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      tooltip:
                          hideBalance ? 'Mostrar valores' : 'Ocultar valores',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  hideBalance
                      ? 'R\$ ••••••'
                      : LotusFormatters.formatCurrency(balance),
                  style: TextStyle(
                    color: balance < 0
                        ? LotusColors.primary
                        : LotusColors.primaryText,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '100% manual • Sem conexão bancária',
                  style: TextStyle(
                    color: LotusColors.secondaryText.withValues(alpha: 0.75),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Monthly Summary: Entradas vs Saídas
          Row(
            children: <Widget>[
              Expanded(
                child: _SummaryCard(
                  label: 'Entradas',
                  value: hideBalance
                      ? 'R\$ ••••'
                      : LotusFormatters.formatCurrency(income),
                  icon: Icons.arrow_upward_rounded,
                  iconColor: LotusColors.secondary,
                  valueColor: LotusColors.secondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryCard(
                  label: 'Saídas',
                  value: hideBalance
                      ? 'R\$ ••••'
                      : LotusFormatters.formatCurrency(expense),
                  icon: Icons.arrow_downward_rounded,
                  iconColor: LotusColors.primary,
                  valueColor: LotusColors.primaryText,
                ),
              ),
            ],
          ),

          // Smart 1-Tap Pending Recurring Banner
          if (pendingRecurring.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: LotusColors.secondaryBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: LotusColors.primary.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: LotusColors.primary.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.repeat_rounded,
                      color: LotusColors.primary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${pendingRecurring.length} conta(s) fixa(s) pendente(s)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: LotusColors.primaryText,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          LotusFormatters.formatMonthYear(_selectedMonth),
                          style: const TextStyle(
                            color: LotusColors.secondaryText,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => RecurringBillsSheet.show(
                      context,
                      store,
                      _selectedMonth,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: LotusColors.secondaryText,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                    ),
                    child: const Text('Ver', style: TextStyle(fontSize: 12)),
                  ),
                  FilledButton(
                    onPressed: () async {
                      final count = await store
                          .applyPendingRecurringForMonth(_selectedMonth);
                      if (!context.mounted || count == 0) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          margin: const EdgeInsets.fromLTRB(16, 0, 16, 94),
                          backgroundColor: LotusColors.secondary,
                          content: Text(
                            '$count conta(s) fixa(s) aplicada(s)!',
                          ),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: LotusColors.primary,
                      foregroundColor: LotusColors.primaryText,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Aplicar',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),

          // Donut Chart: Gastos por categoria
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: LotusColors.secondaryBackground,
              borderRadius: BorderRadius.circular(18),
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
                        'Gastos por categoria',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: LotusColors.primaryText,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      LotusFormatters.formatMonthYear(_selectedMonth),
                      style: const TextStyle(
                        color: LotusColors.secondaryText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (slices.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Text(
                      'Nenhuma despesa registrada neste mês.\nToque no botão + abaixo para lançar.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: LotusColors.secondaryText,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  )
                else ...<Widget>[
                  SizedBox(
                    height: 190,
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        PieChart(
                          PieChartData(
                            centerSpaceRadius: 56,
                            sectionsSpace: 3,
                            pieTouchData: PieTouchData(
                              touchCallback: (event, response) {
                                if (!event.isInterestedForInteractions ||
                                    response == null ||
                                    response.touchedSection == null) {
                                  if (_touchedSliceIndex != -1) {
                                    setState(() => _touchedSliceIndex = -1);
                                  }
                                  return;
                                }
                                final idx = response
                                    .touchedSection!.touchedSectionIndex;
                                if (_touchedSliceIndex != idx) {
                                  setState(() => _touchedSliceIndex = idx);
                                }
                              },
                            ),
                            sections: List<PieChartSectionData>.generate(
                              slices.length,
                              (index) {
                                final slice = slices[index];
                                final isTouched = index == _touchedSliceIndex;
                                return PieChartSectionData(
                                  value: slice.amount,
                                  color: slice.color,
                                  radius: isTouched ? 34 : 26,
                                  showTitle: false,
                                );
                              },
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              _touchedSliceIndex >= 0 &&
                                      _touchedSliceIndex < slices.length
                                  ? slices[_touchedSliceIndex].name
                                  : 'Total',
                              style: const TextStyle(
                                color: LotusColors.secondaryText,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hideBalance
                                  ? '••••'
                                  : LotusFormatters.formatCurrency(
                                      _touchedSliceIndex >= 0 &&
                                              _touchedSliceIndex < slices.length
                                          ? slices[_touchedSliceIndex].amount
                                          : expense,
                                    ),
                              style: const TextStyle(
                                color: LotusColors.primaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: slices.map((slice) {
                      final pct = expense > 0
                          ? (slice.amount / expense * 100).round()
                          : 0;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: LotusColors.primaryBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: LotusColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: slice.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${slice.icon} ${slice.name}',
                              style: const TextStyle(
                                color: LotusColors.primaryText,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$pct%',
                              style: const TextStyle(
                                color: LotusColors.secondaryText,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 6-Month Cashflow Evolution Chart
          CashflowBarChartCard(
            points: cashflowPoints,
            hideBalance: hideBalance,
          ),
          const SizedBox(height: 20),

          // Latest 5 transactions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Últimas transações',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: LotusColors.primaryText,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: widget.onViewAllTransactions,
                style: TextButton.styleFrom(
                  foregroundColor: LotusColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text(
                  'Ver extrato',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (latest.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: LotusColors.secondaryBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: LotusColors.border),
              ),
              child: const Text(
                'Nenhum lançamento ainda.',
                textAlign: TextAlign.center,
                style: TextStyle(color: LotusColors.secondaryText),
              ),
            )
          else
            ...latest.map(
              (tx) => TransactionTile(
                transaction: tx,
                hideBalance: hideBalance,
                onTap: () => AddTransactionBottomSheet.show(
                  context,
                  store,
                  existing: tx,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.valueColor,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: LotusColors.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LotusColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 14, color: iconColor),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
