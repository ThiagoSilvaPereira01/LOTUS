import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/lotus_logo.dart';
import '../widgets/minimal_analytics_panel.dart';
import '../widgets/month_selector.dart';
import '../widgets/recurring_bills_sheet.dart';
import '../widgets/split_currency_text.dart';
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
    final savingsRate = store.savingsRateForMonth(_selectedMonth);
    final upcomingBills = store.upcomingCreditBills(_selectedMonth);
    final monthLabel = LotusFormatters.formatMonthYear(_selectedMonth);
    final savingsPct = (savingsRate * 100).round();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 760;

        // Zone 1: Editorial Hero directly on #0A0A0A canvas (Apple / Revolut clean)
        final heroSection = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Top bar row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      if (!isWide) ...<Widget>[
                        const LotusLogo(size: 22),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          isWide ? 'Olá, ${store.userName}' : 'LOTUS',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isWide
                                ? LotusColors.secondaryText
                                : LotusColors.primaryText,
                            fontSize: isWide ? 14 : 15,
                            fontWeight:
                                isWide ? FontWeight.w500 : FontWeight.w700,
                            letterSpacing: isWide ? 0 : 1.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                MonthSelector(
                  selectedMonth: _selectedMonth,
                  onChanged: (month) => setState(() => _selectedMonth = month),
                ),
              ],
            ),
            SizedBox(height: isWide ? 32 : 26),

            // Quiet balance label + eye button
            Row(
              children: <Widget>[
                const Text(
                  'Saldo atual',
                  style: TextStyle(
                    color: LotusColors.secondaryText,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: store.toggleHideBalance,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      hideBalance
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                      color: LotusColors.mutedText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Giant editorial balance with muted decimals
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: balance),
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutCubic,
              builder: (_, animatedBalance, _) {
                return SplitCurrencyText(
                  value: animatedBalance,
                  fontSize: isWide ? 48 : 40,
                  fontWeight: FontWeight.w600,
                  color: animatedBalance < 0
                      ? LotusColors.primary
                      : LotusColors.primaryText,
                  decimalColor: LotusColors.mutedText,
                  hide: hideBalance,
                );
              },
            ),
            const SizedBox(height: 14),

            // Single clean inline cashflow strip (no heavy boxes!)
            Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                _InlineMetric(
                  prefix: '↑',
                  color: LotusColors.secondary,
                  text: hideBalance
                      ? 'R\$ ••••'
                      : LotusFormatters.formatCurrency(income),
                ),
                const Text(
                  '·',
                  style: TextStyle(color: LotusColors.mutedText),
                ),
                _InlineMetric(
                  prefix: '↓',
                  color: LotusColors.secondaryText,
                  text: hideBalance
                      ? 'R\$ ••••'
                      : LotusFormatters.formatCurrency(expense),
                ),
                if (income > 0) ...<Widget>[
                  const Text(
                    '·',
                    style: TextStyle(color: LotusColors.mutedText),
                  ),
                  Text(
                    hideBalance ? '••% poupado' : '$savingsPct% poupado',
                    style: const TextStyle(
                      color: LotusColors.mutedText,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      fontFeatures: LotusColors.tabularFigures,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 22),

            // Minimal action pills
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                SizedBox(
                  height: 38,
                  child: FilledButton.icon(
                    onPressed: () => AddTransactionBottomSheet.show(
                      context,
                      store,
                      initialType: 'despesa',
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text(
                      'Despesa',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: LotusColors.primary,
                      foregroundColor: LotusColors.primaryText,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 38,
                  child: OutlinedButton.icon(
                    onPressed: () => AddTransactionBottomSheet.show(
                      context,
                      store,
                      initialType: 'receita',
                    ),
                    icon: const Icon(
                      Icons.north_east_rounded,
                      size: 15,
                      color: LotusColors.secondary,
                    ),
                    label: const Text(
                      'Receita',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: LotusColors.primaryText,
                      backgroundColor: LotusColors.secondaryBackground,
                      side: const BorderSide(color: LotusColors.border),
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 38,
                  child: OutlinedButton(
                    onPressed: () => RecurringBillsSheet.show(
                      context,
                      store,
                      _selectedMonth,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: LotusColors.secondaryText,
                      backgroundColor: LotusColors.secondaryBackground,
                      side: const BorderSide(color: LotusColors.border),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.repeat_rounded, size: 15),
                        const SizedBox(width: 6),
                        const Text(
                          'Fixas',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (pendingRecurring.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: LotusColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // Minimal inline recurring banner only when pending exist
            if (pendingRecurring.isNotEmpty) ...<Widget>[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: LotusColors.secondaryBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: LotusColors.border),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: LotusColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${pendingRecurring.length} conta(s) fixa(s) pendente(s) em $monthLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: LotusColors.secondaryText,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final count = await store
                            .applyPendingRecurringForMonth(_selectedMonth);
                        if (!context.mounted || count == 0) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                            content: Text(
                              '$count conta(s) fixa(s) aplicada(s)!',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: LotusColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 30),
                      ),
                      child: const Text(
                        'Aplicar',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );

        // Zone 2: Single Unified Analytics Panel
        final analyticsPanel = MinimalAnalyticsPanel(
          slices: slices,
          totalExpense: expense,
          accountSummaries: store.accountSummaries,
          cashflowPoints: cashflowPoints,
          upcomingBills: upcomingBills,
          savingsRate: savingsRate,
          monthLabel: monthLabel,
          hideBalance: hideBalance,
        );

        // Zone 3: Single Clean Grouped Activity Card (top-aligned with Analytics)
        final activitySection = Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: LotusColors.secondaryBackground,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: LotusColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        'Atividade recente',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: LotusColors.primaryText,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onViewAllTransactions,
                      style: TextButton.styleFrom(
                        foregroundColor: LotusColors.secondaryText,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text(
                        'Ver extrato →',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(
                height: 1,
                thickness: 0.6,
                color: LotusColors.border,
              ),
              if (latest.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    'Nenhum lançamento neste mês.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: LotusColors.mutedText,
                      fontSize: 13,
                    ),
                  ),
                )
              else
                ...List<Widget>.generate(latest.length, (i) {
                  final tx = latest[i];
                  return TransactionTile(
                    transaction: tx,
                    hideBalance: hideBalance,
                    accountName: store.accountById(tx.accountId).name,
                    grouped: true,
                    showBottomDivider: i != latest.length - 1,
                    onTap: () => AddTransactionBottomSheet.show(
                      context,
                      store,
                      existing: tx,
                    ),
                  );
                }),
            ],
          ),
        );

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isWide ? 24 : 20,
            isWide ? 32 : 16,
            isWide ? 24 : 20,
            36,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              heroSection,
              SizedBox(height: isWide ? 34 : 28),
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(flex: 6, child: analyticsPanel),
                    const SizedBox(width: 24),
                    Expanded(flex: 5, child: activitySection),
                  ],
                )
              else ...<Widget>[
                analyticsPanel,
                const SizedBox(height: 28),
                activitySection,
              ],
            ],
          ),
        );
      },
    );
  }
}

class _InlineMetric extends StatelessWidget {
  const _InlineMetric({
    required this.prefix,
    required this.color,
    required this.text,
  });

  final String prefix;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          prefix,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            fontFeatures: LotusColors.tabularFigures,
          ),
        ),
      ],
    );
  }
}
