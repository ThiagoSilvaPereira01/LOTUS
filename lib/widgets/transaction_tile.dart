import 'package:material_ui/material_ui.dart';

import '../models/lotus_transaction.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import 'split_currency_text.dart';

/// Refined fintech transaction row supporting Light/Dark modes,
/// credit cards, transfers, bill payments, and Open Finance sync tags.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.hideBalance,
    this.accountName,
    this.creditCardName,
    this.onTap,
    this.onDelete,
    this.grouped = true,
    this.showBottomDivider = false,
  });

  final LotusTransaction transaction;
  final bool hideBalance;
  final String? accountName;
  final String? creditCardName;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final bool grouped;
  final bool showBottomDivider;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final Color amountColor;
    if (transaction.isIncome || transaction.isCreditRefund) {
      amountColor = p.income;
    } else if (transaction.isTransfer || transaction.isBillPayment) {
      amountColor = p.accent;
    } else {
      amountColor = p.textPrimary;
    }

    final sourceLabel = creditCardName != null && creditCardName!.isNotEmpty
        ? '💳 $creditCardName'
        : (accountName != null && accountName!.isNotEmpty
            ? accountName!
            : transaction.paymentMethod);

    final subtitleParts = <String>[
      transaction.categoryName,
      sourceLabel,
      if (!transaction.hasCreditCard && !transaction.isTransfer)
        transaction.paymentMethod,
      LotusFormatters.formatShortDate(transaction.date),
    ];

    final row = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: grouped ? BorderRadius.zero : BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: transaction.categoryColor.withValues(
                    alpha: p.isDark ? 0.16 : 0.12,
                  ),
                  border: Border.all(
                    color: transaction.categoryColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  transaction.categoryIcon,
                  style: const TextStyle(fontSize: 17),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            transaction.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (transaction.isInstallment &&
                            transaction.installmentLabel != null) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              transaction.installmentLabel!,
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ] else if (transaction.isRecurring) ...<Widget>[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.repeat_rounded,
                            size: 13,
                            color: p.textMuted,
                          ),
                        ],
                        if (transaction.isOpenFinanceSynced) ...<Widget>[
                          const SizedBox(width: 5),
                          Icon(
                            Icons.sync_rounded,
                            size: 12,
                            color: p.primary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitleParts.join(' · '),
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
              const SizedBox(width: 10),
              SplitCurrencyText(
                value: transaction.isIncome ||
                        transaction.isTransfer ||
                        transaction.isCreditRefund
                    ? transaction.amount
                    : -transaction.amount,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: amountColor,
                decimalColor: amountColor.withValues(alpha: 0.55),
                showPlus: transaction.isIncome || transaction.isCreditRefund,
                hide: hideBalance,
              ),
              if (onDelete != null) ...<Widget>[
                const SizedBox(width: 4),
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  color: p.textMuted,
                  constraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  tooltip: 'Excluir',
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (!grouped) {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.border),
        ),
        child: row,
      );
    }

    return Column(
      children: <Widget>[
        row,
        if (showBottomDivider)
          Padding(
            padding: const EdgeInsets.only(left: 68, right: 16),
            child: Divider(
              height: 1,
              thickness: 0.7,
              color: p.borderSubtle,
            ),
          ),
      ],
    );
  }
}
