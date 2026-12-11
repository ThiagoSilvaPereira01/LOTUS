import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/lotus_logo.dart';
import '../widgets/minimal_analytics_panel.dart';
import '../widgets/month_selector.dart';
import '../widgets/open_finance_sheet.dart';
import '../widgets/recurring_bills_sheet.dart';
import '../widgets/split_currency_text.dart';
import '../widgets/transaction_tile.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    required this.onViewAllTransactions,
    this.onOpenWallet,
    this.onToggleTheme,
    this.onOpenProfile,
  });

  final LotusStore store;
  final VoidCallback onViewAllTransactions;
  final ValueChanged<int>? onOpenWallet;
  final VoidCallback? onToggleTheme;
  final VoidCallback? onOpenProfile;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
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

        // Zone 1: Top Header + Fintech Hero Card
        final heroSection = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Top bar row
            Row(
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      if (!isWide) ...<Widget>[
                        const LotusLogo(size: 24),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              isWide ? 'Olá, ${store.userName}' : 'Lotus',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: isWide ? 16 : 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            if (!isWide)
                              Text(
                                'Olá, ${store.userName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isWide && widget.onToggleTheme != null)
                  IconButton(
                    onPressed: widget.onToggleTheme,
                    icon: Icon(
                      p.isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: 20,
                      color: p.textSecondary,
                    ),
                    tooltip: p.isDark ? 'Modo claro' : 'Modo escuro',
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: EdgeInsets.zero,
                  ),
                if (!isWide && widget.onOpenProfile != null)
                  IconButton(
                    onPressed: widget.onOpenProfile,
                    icon: Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: p.textSecondary,
                    ),
                    tooltip: 'Ajustes',
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: EdgeInsets.zero,
                  ),
                const SizedBox(width: 4),
                MonthSelector(
                  selectedMonth: _selectedMonth,
                  onChanged: (month) => setState(() => _selectedMonth = month),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Fintech Hero Balance Card
            Container(
              padding: EdgeInsets.all(isWide ? 26 : 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[p.heroStart, p.heroEnd],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: p.isDark
                      ? p.border
                      : Colors.white.withValues(alpha: 0.12),
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: p.shadowColor,
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Text(
                            'Saldo atual',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.72),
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
                                size: 17,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                        ],
                      ),
                      InkWell(
                        onTap: () => OpenFinanceSheet.show(context, store),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: p.primary.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: p.primary.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(Icons.sync_rounded,
                                  size: 13, color: p.primaryBright),
                              const SizedBox(width: 5),
                              Text(
                                store.hasOpenFinanceAccounts
                                    ? 'Open Finance ativo'
                                    : 'Conectar banco',
                                style: TextStyle(
                                  color: p.primaryBright,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: balance),
                    duration: const Duration(milliseconds: 360),
                    curve: Curves.easeOutCubic,
                    builder: (_, animatedBalance, _) {
                      return SplitCurrencyText(
                        value: animatedBalance,
                        fontSize: isWide ? 44 : 36,
                        fontWeight: FontWeight.w700,
                        color: animatedBalance < 0
                            ? const Color(0xFFF87171)
                            : Colors.white,
                        decimalColor: Colors.white.withValues(alpha: 0.55),
                        hide: hideBalance,
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // Income / Expense / Savings mini tiles
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _HeroStatBox(
                          label: 'Receitas',
                          icon: Icons.south_west_rounded,
                          color: const Color(0xFF34D399),
                          value: hideBalance
                              ? 'R\$ ••••'
                              : LotusFormatters.formatCurrency(income),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _HeroStatBox(
                          label: 'Despesas',
                          icon: Icons.north_east_rounded,
                          color: const Color(0xFFF87171),
                          value: hideBalance
                              ? 'R\$ ••••'
                              : LotusFormatters.formatCurrency(expense),
                        ),
                      ),
                      if (income > 0) ...<Widget>[
                        const SizedBox(width: 10),
                        Expanded(
                          child: _HeroStatBox(
                            label: 'Poupado',
                            icon: Icons.savings_outlined,
                            color: const Color(0xFF818CF8),
                            value: hideBalance ? '••%' : '$savingsPct%',
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Quick action buttons
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      _HeroActionPill(
                        label: 'Despesa',
                        icon: Icons.remove_rounded,
                        bgColor: p.expense,
                        fgColor: Colors.white,
                        onTap: () => AddTransactionBottomSheet.show(
                          context,
                          store,
                          initialType: 'despesa',
                        ),
                      ),
                      _HeroActionPill(
                        label: 'Receita',
                        icon: Icons.add_rounded,
                        bgColor: p.primary,
                        fgColor: Colors.white,
                        onTap: () => AddTransactionBottomSheet.show(
                          context,
                          store,
                          initialType: 'receita',
                        ),
                      ),
                      _HeroActionPill(
                        label: 'Transferir',
                        icon: Icons.swap_horiz_rounded,
                        bgColor: Colors.white.withValues(alpha: 0.12),
                        fgColor: Colors.white,
                        onTap: () => AddTransactionBottomSheet.show(
                          context,
                          store,
                          initialType: 'transferencia',
                        ),
                      ),
                      _HeroActionPill(
                        label: 'Fixas',
                        icon: Icons.repeat_rounded,
                        bgColor: Colors.white.withValues(alpha: 0.12),
                        fgColor: Colors.white,
                        showDot: pendingRecurring.isNotEmpty,
                        onTap: () => RecurringBillsSheet.show(
                          context,
                          store,
                          _selectedMonth,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Pending recurring banner
            if (pendingRecurring.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: p.warning,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${pendingRecurring.length} conta(s) fixa(s) pendente(s) em $monthLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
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
                            content: Text(
                              '$count conta(s) fixa(s) aplicada(s)!',
                            ),
                          ),
                        );
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: p.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 30),
                      ),
                      child: const Text(
                        'Aplicar',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Horizontal Quick Strip: Accounts & Credit Cards
            if (store.creditCards.isNotEmpty ||
                store.accounts.isNotEmpty) ...<Widget>[
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Cartões & Contas',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.onOpenWallet != null)
                    TextButton(
                      onPressed: () => widget.onOpenWallet!(0),
                      style: TextButton.styleFrom(
                        foregroundColor: p.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                      ),
                      child: const Text(
                        'Gerenciar →',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 122,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: <Widget>[
                    ...store.creditCards.map((card) {
                      final bill =
                          store.cardBillSummary(card, _selectedMonth);
                      return Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: InkWell(
                          onTap: () => widget.onOpenWallet?.call(1),
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            width: 176,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: <Color>[
                                  card.color,
                                  Color.lerp(card.color, Colors.black, 0.35)!,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        card.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const Icon(Icons.credit_card_rounded,
                                        size: 14, color: Colors.white70),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      'Fatura ${LotusFormatters.formatShortMonth(_selectedMonth)}',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                    Text(
                                      hideBalance
                                          ? 'R\$ ••••'
                                          : LotusFormatters.formatCurrency(
                                              bill.totalAmount),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures:
                                            LotusColors.tabularFigures,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    ...store.accountSummaries.take(4).map((accSummary) {
                      final acc = accSummary.account;
                      return Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: InkWell(
                          onTap: () => widget.onOpenWallet?.call(0),
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            width: 162,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: p.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Text(acc.icon,
                                        style: const TextStyle(fontSize: 14)),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        acc.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      acc.accountTypeLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textMuted,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                    Text(
                                      hideBalance
                                          ? 'R\$ ••••'
                                          : LotusFormatters.formatCurrency(
                                              accSummary.balance),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: accSummary.balance < 0
                                            ? p.expense
                                            : p.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures:
                                            LotusColors.tabularFigures,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
          ],
        );

        // Zone 2: Unified Analytics Panel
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

        // Zone 3: Recent Activity Card
        final activitySection = Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Atividade recente',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onViewAllTransactions,
                      style: TextButton.styleFrom(
                        foregroundColor: p.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text(
                        'Ver extrato →',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 0.7, color: p.border),
              if (latest.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(
                    'Nenhum lançamento neste mês.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textMuted, fontSize: 13),
                  ),
                )
              else
                ...List<Widget>.generate(latest.length, (i) {
                  final tx = latest[i];
                  return TransactionTile(
                    transaction: tx,
                    hideBalance: hideBalance,
                    accountName: store.accountById(tx.accountId).name,
                    creditCardName: store.creditCardById(tx.creditCardId)?.name,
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
            isWide ? 24 : 18,
            isWide ? 24 : 14,
            isWide ? 24 : 18,
            36,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              heroSection,
              SizedBox(height: isWide ? 26 : 20),
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(flex: 6, child: analyticsPanel),
                    const SizedBox(width: 22),
                    Expanded(flex: 5, child: activitySection),
                  ],
                )
              else ...<Widget>[
                analyticsPanel,
                const SizedBox(height: 20),
                activitySection,
              ],
            ],
          ),
        );
      },
    );
  }
}

class _HeroStatBox extends StatelessWidget {
  const _HeroStatBox({
    required this.label,
    required this.icon,
    required this.color,
    required this.value,
  });

  final String label;
  final IconData icon;
  final Color color;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: LotusColors.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroActionPill extends StatelessWidget {
  const _HeroActionPill({
    required this.label,
    required this.icon,
    required this.bgColor,
    required this.fgColor,
    required this.onTap,
    this.showDot = false,
  });

  final String label;
  final IconData icon;
  final Color bgColor;
  final Color fgColor;
  final VoidCallback onTap;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 15, color: fgColor),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: fgColor,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (showDot) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFFF59E0B),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
