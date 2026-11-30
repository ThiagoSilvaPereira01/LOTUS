import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

class RecurringBillsSheet extends StatelessWidget {
  const RecurringBillsSheet({
    super.key,
    required this.store,
    required this.targetMonth,
  });

  final LotusStore store;
  final DateTime targetMonth;

  static Future<void> show(
    BuildContext context,
    LotusStore store,
    DateTime targetMonth,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RecurringBillsSheet(
        store: store,
        targetMonth: targetMonth,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final templates = store.recurringTemplates;
        final pending = store.pendingRecurringForMonth(targetMonth);
        final hideBalance = store.hideBalance;
        final monthLabel = LotusFormatters.formatMonthYear(targetMonth);

        var fixedIncome = 0.0;
        var fixedExpense = 0.0;
        for (final tpl in templates) {
          if (tpl.isIncome) {
            fixedIncome += tpl.amount;
          } else {
            fixedExpense += tpl.amount;
          }
        }

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          decoration: const BoxDecoration(
            color: LotusColors.secondaryBackground,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(color: LotusColors.border),
              left: BorderSide(color: LotusColors.border),
              right: BorderSide(color: LotusColors.border),
            ),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFF333333),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'Contas Fixas',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: LotusColors.primaryText,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: LotusColors.primaryBackground,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: LotusColors.border),
                        ),
                        child: Text(
                          monthLabel,
                          style: const TextStyle(
                            color: LotusColors.secondaryText,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  if (templates.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: LotusColors.primaryBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: LotusColors.border),
                      ),
                      child: const Text(
                        'Nenhum lançamento recorrente encontrado ainda.\nAtive "Lançamento recorrente" ao criar uma receita ou despesa fixa.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: LotusColors.secondaryText,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    )
                  else ...<Widget>[
                    // Fixed Income vs Fixed Expenses Summary
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _FixedMetricCard(
                            label: 'Fixos (Entradas)',
                            value: hideBalance
                                ? 'R\$ ••••'
                                : LotusFormatters.formatCurrency(fixedIncome),
                            color: LotusColors.secondary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _FixedMetricCard(
                            label: 'Fixos (Saídas)',
                            value: hideBalance
                                ? 'R\$ ••••'
                                : LotusFormatters.formatCurrency(fixedExpense),
                            color: LotusColors.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // 1-Tap Apply All Pending
                    if (pending.isNotEmpty) ...<Widget>[
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: () async {
                            final count = await store
                                .applyPendingRecurringForMonth(targetMonth);
                            if (!context.mounted) return;
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                margin:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 94),
                                backgroundColor: LotusColors.secondary,
                                content: Text(
                                  '$count conta(s) fixa(s) aplicada(s) em $monthLabel!',
                                ),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: Text(
                            'Aplicar ${pending.length} pendente(s) em $monthLabel',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: LotusColors.primary,
                            foregroundColor: LotusColors.primaryText,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Individual Recurring Items
                    ...templates.map((tpl) {
                      final applied =
                          store.isRecurringAppliedInMonth(tpl, targetMonth);
                      final amountColor = tpl.isIncome
                          ? LotusColors.secondary
                          : LotusColors.primaryText;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: LotusColors.primaryBackground,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: LotusColors.border),
                        ),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: tpl.categoryColor.withValues(alpha: 0.14),
                                border: Border.all(
                                  color:
                                      tpl.categoryColor.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                tpl.categoryIcon,
                                style: const TextStyle(fontSize: 18),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    tpl.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: LotusColors.primaryText,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Dia ${tpl.date.day.toString().padLeft(2, '0')} • ${tpl.paymentMethod} • ${hideBalance ? 'R\$ ••••' : LotusFormatters.formatCurrency(tpl.amount)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: amountColor.withValues(alpha: 0.8),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (applied)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: LotusColors.secondary
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'Aplicada',
                                  style: TextStyle(
                                    color: LotusColors.secondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            else
                              FilledButton(
                                onPressed: () =>
                                    store.applyRecurringTemplateToMonth(
                                  tpl,
                                  targetMonth,
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: LotusColors.primary,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: const Size(0, 30),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: const Text(
                                  'Aplicar',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FixedMetricCard extends StatelessWidget {
  const _FixedMetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: LotusColors.primaryBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LotusColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(
              color: LotusColors.secondaryText,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
