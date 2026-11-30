import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

class CashflowBarChartCard extends StatelessWidget {
  const CashflowBarChartCard({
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
    final hasAnyData = maxVal > 0;
    final chartMaxY = hasAnyData ? maxVal * 1.2 : 100.0;

    return Container(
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
                  'Evolução (6 meses)',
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: const <Widget>[
                  _LegendDot(color: LotusColors.secondary, label: 'Entradas'),
                  SizedBox(width: 10),
                  _LegendDot(color: LotusColors.primary, label: 'Saídas'),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!hasAnyData)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Sem movimentações nos últimos 6 meses.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 13,
                ),
              ),
            )
          else
            SizedBox(
              height: 185,
              child: BarChart(
                BarChartData(
                  maxY: chartMaxY,
                  minY: 0,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: chartMaxY / 4,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: LotusColors.border,
                      strokeWidth: 1,
                      dashArray: <int>[4, 4],
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => LotusColors.elevatedBackground,
                      tooltipBorderRadius: BorderRadius.circular(10),
                      tooltipBorder: const BorderSide(
                        color: LotusColors.border,
                      ),
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final pt = points[group.x];
                        final label = rodIndex == 0 ? 'Entradas' : 'Saídas';
                        final value = hideBalance
                            ? 'R\$ ••••'
                            : LotusFormatters.formatCurrency(rod.toY);
                        return BarTooltipItem(
                          '${LotusFormatters.formatMonthYear(pt.month)}\n$label: $value',
                          TextStyle(
                            color: rodIndex == 0
                                ? LotusColors.secondary
                                : LotusColors.primaryText,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        );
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
                        reservedSize: 24,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= points.length) {
                            return const SizedBox.shrink();
                          }
                          final isLast = idx == points.length - 1;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              LotusFormatters.formatShortMonth(
                                points[idx].month,
                              ),
                              style: TextStyle(
                                color: isLast
                                    ? LotusColors.primaryText
                                    : LotusColors.secondaryText,
                                fontSize: 11,
                                fontWeight: isLast
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: List<BarChartGroupData>.generate(
                    points.length,
                    (index) {
                      final pt = points[index];
                      return BarChartGroupData(
                        x: index,
                        barsSpace: 4,
                        barRods: <BarChartRodData>[
                          BarChartRodData(
                            toY: pt.income,
                            width: 10,
                            color: LotusColors.secondary,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                          BarChartRodData(
                            toY: pt.expense,
                            width: 10,
                            color: LotusColors.primary,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
  });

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
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: LotusColors.secondaryText,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}
