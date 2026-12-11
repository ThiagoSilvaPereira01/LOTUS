import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import 'split_currency_text.dart';

/// Unified fintech analytics panel supporting Light & Dark themes:
/// Tab 0: Categorias | Tab 1: Contas | Tab 2: Evolução | Tab 3: Faturas
class MinimalAnalyticsPanel extends StatefulWidget {
  const MinimalAnalyticsPanel({
    super.key,
    required this.slices,
    required this.totalExpense,
    required this.accountSummaries,
    required this.cashflowPoints,
    required this.upcomingBills,
    required this.savingsRate,
    required this.monthLabel,
    required this.hideBalance,
  });

  final List<CategoryChartSlice> slices;
  final double totalExpense;
  final List<AccountBalanceSummary> accountSummaries;
  final List<MonthlyCashflowPoint> cashflowPoints;
  final List<UpcomingCreditBill> upcomingBills;
  final double savingsRate;
  final String monthLabel;
  final bool hideBalance;

  @override
  State<MinimalAnalyticsPanel> createState() => _MinimalAnalyticsPanelState();
}

class _MinimalAnalyticsPanelState extends State<MinimalAnalyticsPanel> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return Container(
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
            children: <Widget>[
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      _SegmentPill(
                        label: 'Categorias',
                        selected: _selectedTab == 0,
                        onTap: () => setState(() => _selectedTab = 0),
                      ),
                      _SegmentPill(
                        label: 'Contas',
                        selected: _selectedTab == 1,
                        onTap: () => setState(() => _selectedTab = 1),
                      ),
                      _SegmentPill(
                        label: 'Evolução',
                        selected: _selectedTab == 2,
                        onTap: () => setState(() => _selectedTab = 2),
                      ),
                      _SegmentPill(
                        label: 'Faturas',
                        selected: _selectedTab == 3,
                        onTap: () => setState(() => _selectedTab = 3),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _selectedTab == 0
                ? _CategoriesView(
                    key: const ValueKey<int>(0),
                    slices: widget.slices,
                    totalExpense: widget.totalExpense,
                    monthLabel: widget.monthLabel,
                    hideBalance: widget.hideBalance,
                  )
                : _selectedTab == 1
                    ? _AccountsView(
                        key: const ValueKey<int>(1),
                        summaries: widget.accountSummaries,
                        hideBalance: widget.hideBalance,
                      )
                    : _selectedTab == 2
                        ? _EvolutionLineView(
                            key: const ValueKey<int>(2),
                            points: widget.cashflowPoints,
                            hideBalance: widget.hideBalance,
                          )
                        : _CreditAndSavingsView(
                            key: const ValueKey<int>(3),
                            bills: widget.upcomingBills,
                            savingsRate: widget.savingsRate,
                            hideBalance: widget.hideBalance,
                          ),
          ),
        ],
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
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
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: selected ? p.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: p.shadowColor,
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? p.textPrimary : p.textMuted,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoriesView extends StatelessWidget {
  const _CategoriesView({
    super.key,
    required this.slices,
    required this.totalExpense,
    required this.monthLabel,
    required this.hideBalance,
  });

  final List<CategoryChartSlice> slices;
  final double totalExpense;
  final String monthLabel;
  final bool hideBalance;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    if (slices.isEmpty || totalExpense <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'Nenhuma despesa registrada em $monthLabel.',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.textMuted, fontSize: 13),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Expanded(
              child: Text(
                'Gastos em $monthLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SplitCurrencyText(
              value: totalExpense,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              hide: hideBalance,
            ),
          ],
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 9,
            child: Row(
              children: List<Widget>.generate(slices.length, (index) {
                final slice = slices[index];
                final weight = math.max(1, (slice.amount * 100).round());
                return Expanded(
                  flex: weight,
                  child: Container(
                    margin: EdgeInsets.only(
                      right: index == slices.length - 1 ? 0 : 2,
                    ),
                    color: slice.color,
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...List<Widget>.generate(slices.length, (index) {
          final slice = slices[index];
          final pct = (slice.amount / totalExpense * 100).round();
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: slice.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${slice.icon}  ${slice.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 38,
                      child: Text(
                        '$pct%',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          fontFeatures: LotusColors.tabularFigures,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 96,
                      child: Text(
                        hideBalance
                            ? 'R\$ ••••'
                            : LotusFormatters.formatCurrency(slice.amount),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: LotusColors.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (index != slices.length - 1)
                Divider(height: 1, thickness: 0.7, color: p.borderSubtle),
            ],
          );
        }),
      ],
    );
  }
}

class _EvolutionLineView extends StatelessWidget {
  const _EvolutionLineView({
    super.key,
    required this.points,
    required this.hideBalance,
  });

  final List<MonthlyCashflowPoint> points;
  final bool hideBalance;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final maxVal = points.fold<double>(
      0.0,
      (prev, pt) => math.max(prev, math.max(pt.income, pt.expense)),
    );

    if (maxVal <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'Sem movimentações nos últimos 6 meses.',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.textMuted, fontSize: 13),
        ),
      );
    }

    final maxY = maxVal * 1.18;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Expanded(
              child: Text(
                'Últimos 6 meses',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _SmallLegend(color: p.income, label: 'Entradas'),
                const SizedBox(width: 12),
                _SmallLegend(color: p.expense, label: 'Saídas'),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 180,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: maxY,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY / 3,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: p.borderSubtle,
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => p.surfaceElevated,
                  tooltipBorderRadius: BorderRadius.circular(10),
                  tooltipBorder: BorderSide(color: p.border),
                  getTooltipItems: (spots) {
                    return spots.map((spot) {
                      final isIncome = spot.barIndex == 0;
                      final label = isIncome ? 'Entradas' : 'Saídas';
                      final val = hideBalance
                          ? 'R\$ ••••'
                          : LotusFormatters.formatCurrency(spot.y);
                      return LineTooltipItem(
                        '$label: $val',
                        TextStyle(
                          color: isIncome ? p.income : p.expense,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    }).toList();
                  },
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final idx = value.toInt();
                      if (idx < 0 || idx >= points.length) {
                        return const SizedBox.shrink();
                      }
                      final isCurrent = idx == points.length - 1;
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          LotusFormatters.formatShortMonth(points[idx].month),
                          style: TextStyle(
                            color: isCurrent ? p.textPrimary : p.textMuted,
                            fontSize: 11,
                            fontWeight:
                                isCurrent ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineBarsData: <LineChartBarData>[
                LineChartBarData(
                  spots: List<FlSpot>.generate(
                    points.length,
                    (i) => FlSpot(i.toDouble(), points[i].income),
                  ),
                  isCurved: true,
                  curveSmoothness: 0.32,
                  color: p.income,
                  barWidth: 2.4,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        p.income.withValues(alpha: 0.16),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                LineChartBarData(
                  spots: List<FlSpot>.generate(
                    points.length,
                    (i) => FlSpot(i.toDouble(), points[i].expense),
                  ),
                  isCurved: true,
                  curveSmoothness: 0.32,
                  color: p.expense,
                  barWidth: 2.4,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        p.expense.withValues(alpha: 0.14),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CreditAndSavingsView extends StatelessWidget {
  const _CreditAndSavingsView({
    super.key,
    required this.bills,
    required this.savingsRate,
    required this.hideBalance,
  });

  final List<UpcomingCreditBill> bills;
  final double savingsRate;
  final bool hideBalance;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final pct = (savingsRate * 100).round();
    final totalCommitted =
        bills.fold<double>(0.0, (sum, b) => sum + b.amount);
    final maxBill = bills.fold<double>(0.0, (m, b) => math.max(m, b.amount));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Expanded(
              child: Text(
                'Taxa de economia do mês',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textSecondary, fontSize: 12.5),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hideBalance ? '••%' : '$pct%',
              style: TextStyle(
                color: pct >= 20
                    ? p.income
                    : (pct > 0 ? p.warning : p.expense),
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFeatures: LotusColors.tabularFigures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: savingsRate.clamp(0.0, 1.0),
            minHeight: 5,
            backgroundColor: p.border,
            valueColor: AlwaysStoppedAnimation<Color>(
              pct >= 20 ? p.income : (pct > 0 ? p.warning : p.expense),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Divider(height: 1, thickness: 0.7, color: p.border),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Expanded(
              child: Text(
                'Próximas faturas no crédito',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textSecondary, fontSize: 12.5),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hideBalance
                  ? 'R\$ ••••'
                  : LotusFormatters.formatCurrency(totalCommitted),
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                fontFeatures: LotusColors.tabularFigures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (totalCommitted <= 0)
          Text(
            'Nenhuma parcela futura comprometida nos próximos 3 meses.',
            style: TextStyle(color: p.textMuted, fontSize: 12.5),
          )
        else
          ...bills.map((bill) {
            final ratio = maxBill > 0 ? bill.amount / maxBill : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 46,
                    child: Text(
                      LotusFormatters.formatShortMonth(bill.month),
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                        backgroundColor: p.borderSubtle,
                        valueColor: AlwaysStoppedAnimation<Color>(p.accent),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 96,
                    child: Text(
                      hideBalance
                          ? 'R\$ ••••'
                          : LotusFormatters.formatCurrency(bill.amount),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFeatures: LotusColors.tabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

class _AccountsView extends StatelessWidget {
  const _AccountsView({
    super.key,
    required this.summaries,
    required this.hideBalance,
  });

  final List<AccountBalanceSummary> summaries;
  final bool hideBalance;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final total = summaries.fold<double>(0.0, (s, item) => s + item.balance);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Expanded(
              child: Text(
                'Saldo por banco / conta',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SplitCurrencyText(
              value: total,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              hide: hideBalance,
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...List<Widget>.generate(summaries.length, (index) {
          final item = summaries[index];
          final acc = item.account;
          final balColor = item.balance < 0
              ? p.expense
              : (item.balance > 0 ? p.textPrimary : p.textMuted);

          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: acc.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${acc.icon}  ${acc.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${item.transactionCount} lançamento(s)',
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      hideBalance
                          ? 'R\$ ••••'
                          : LotusFormatters.formatCurrency(item.balance),
                      style: TextStyle(
                        color: balColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: LotusColors.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              if (index != summaries.length - 1)
                Divider(height: 1, thickness: 0.7, color: p.borderSubtle),
            ],
          );
        }),
      ],
    );
  }
}

class _SmallLegend extends StatelessWidget {
  const _SmallLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(color: p.textMuted, fontSize: 11.5),
        ),
      ],
    );
  }
}
