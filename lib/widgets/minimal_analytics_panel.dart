import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import 'split_currency_text.dart';

/// Unified minimalist Stripe/Apple analytics panel replacing cluttered cards:
/// Tab 0: Categorias (Apple-style horizontal segmented bar + clean breakdown)
/// Tab 1: Evolução (Apple Stocks / Stripe smooth LineChart across 6 months)
/// Tab 2: Faturas (Upcoming 3-month credit forecast + monthly savings rate)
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
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LotusColors.secondaryBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: LotusColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Minimalist segmented control header
          Row(
            children: <Widget>[
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: LotusColors.primaryBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LotusColors.border),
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
          const SizedBox(height: 20),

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
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? LotusColors.elevatedBackground
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected
                  ? LotusColors.primaryText
                  : LotusColors.mutedText,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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
    if (slices.isEmpty || totalExpense <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'Nenhuma despesa registrada em $monthLabel.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: LotusColors.mutedText,
            fontSize: 13,
          ),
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
                style: const TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SplitCurrencyText(
              value: totalExpense,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              hide: hideBalance,
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Apple Storage / Stripe segmented allocation bar
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 8,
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
        const SizedBox(height: 18),

        // Clean hairline-separated category rows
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
                        style: const TextStyle(
                          color: LotusColors.primaryText,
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
                        style: const TextStyle(
                          color: LotusColors.mutedText,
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
                        style: const TextStyle(
                          color: LotusColors.primaryText,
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
                const Divider(
                  height: 1,
                  thickness: 0.6,
                  color: LotusColors.borderSubtle,
                ),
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
    final maxVal = points.fold<double>(
      0.0,
      (prev, p) => math.max(prev, math.max(p.income, p.expense)),
    );

    if (maxVal <= 0) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'Sem movimentações nos últimos 6 meses.',
          textAlign: TextAlign.center,
          style: TextStyle(color: LotusColors.mutedText, fontSize: 13),
        ),
      );
    }

    final maxY = maxVal * 1.18;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Expanded(
              child: Text(
                'Últimos 6 meses',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _SmallLegend(color: LotusColors.secondary, label: 'Entradas'),
                SizedBox(width: 12),
                _SmallLegend(color: LotusColors.primary, label: 'Saídas'),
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
                getDrawingHorizontalLine: (_) => const FlLine(
                  color: LotusColors.borderSubtle,
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => LotusColors.elevatedBackground,
                  tooltipBorderRadius: BorderRadius.circular(10),
                  tooltipBorder: const BorderSide(color: LotusColors.border),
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
                          color: isIncome
                              ? LotusColors.secondary
                              : LotusColors.primaryText,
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
                            color: isCurrent
                                ? LotusColors.primaryText
                                : LotusColors.mutedText,
                            fontSize: 11,
                            fontWeight: isCurrent
                                ? FontWeight.w600
                                : FontWeight.w400,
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
                  color: LotusColors.secondary,
                  barWidth: 2.2,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        LotusColors.secondary.withValues(alpha: 0.14),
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
                  color: LotusColors.primary,
                  barWidth: 2.2,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        LotusColors.primary.withValues(alpha: 0.16),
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
    final pct = (savingsRate * 100).round();
    final totalCommitted =
        bills.fold<double>(0.0, (sum, b) => sum + b.amount);
    final maxBill = bills.fold<double>(0.0, (p, b) => math.max(p, b.amount));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Clean Savings Rate Row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            const Expanded(
              child: Text(
                'Taxa de economia do mês',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hideBalance ? '••%' : '$pct%',
              style: TextStyle(
                color: pct >= 20
                    ? LotusColors.secondary
                    : (pct > 0 ? LotusColors.warning : LotusColors.primary),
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
            backgroundColor: LotusColors.border,
            valueColor: AlwaysStoppedAnimation<Color>(
              pct >= 20
                  ? LotusColors.secondary
                  : (pct > 0 ? LotusColors.warning : LotusColors.primary),
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Divider(height: 1, thickness: 0.6, color: LotusColors.border),
        const SizedBox(height: 16),

        // Upcoming Credit Card Bills
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            const Expanded(
              child: Text(
                'Próximas faturas no crédito',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hideBalance
                  ? 'R\$ ••••'
                  : LotusFormatters.formatCurrency(totalCommitted),
              style: const TextStyle(
                color: LotusColors.primaryText,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                fontFeatures: LotusColors.tabularFigures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (totalCommitted <= 0)
          const Text(
            'Nenhuma parcela futura comprometida nos próximos 3 meses.',
            style: TextStyle(color: LotusColors.mutedText, fontSize: 12.5),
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
                      style: const TextStyle(
                        color: LotusColors.secondaryText,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                        backgroundColor: LotusColors.borderSubtle,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          LotusColors.primary,
                        ),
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
                      style: const TextStyle(
                        color: LotusColors.primaryText,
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
    final total = summaries.fold<double>(0.0, (s, item) => s + item.balance);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            const Expanded(
              child: Text(
                'Saldo por banco / conta',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SplitCurrencyText(
              value: total,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              hide: hideBalance,
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...List<Widget>.generate(summaries.length, (index) {
          final item = summaries[index];
          final acc = item.account;
          final balColor = item.balance < 0
              ? LotusColors.primary
              : (item.balance > 0
                  ? LotusColors.primaryText
                  : LotusColors.mutedText);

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
                            style: const TextStyle(
                              color: LotusColors.primaryText,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            '${item.transactionCount} lançamento(s)',
                            style: const TextStyle(
                              color: LotusColors.mutedText,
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
                        fontWeight: FontWeight.w600,
                        fontFeatures: LotusColors.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              if (index != summaries.length - 1)
                const Divider(
                  height: 1,
                  thickness: 0.6,
                  color: LotusColors.borderSubtle,
                ),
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
          style: const TextStyle(
            color: LotusColors.mutedText,
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}
