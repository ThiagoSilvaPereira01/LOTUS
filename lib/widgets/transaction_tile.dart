import 'package:material_ui/material_ui.dart';

import '../models/lotus_transaction.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import 'split_currency_text.dart';

/// Ultra-clean Apple/Revolut transaction row.
/// Renders cleanly either inside a grouped hairline list (`grouped: true`)
/// or standalone (`grouped: false`).
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.hideBalance,
    this.accountName,
    this.onTap,
    this.onDelete,
    this.grouped = true,
    this.showBottomDivider = false,
  });

  final LotusTransaction transaction;
  final bool hideBalance;
  final String? accountName;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final bool grouped;
  final bool showBottomDivider;

  @override
  Widget build(BuildContext context) {
    final amountColor =
        transaction.isIncome ? LotusColors.secondary : LotusColors.primaryText;

    final row = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: grouped ? BorderRadius.zero : BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: LotusColors.elevatedBackground,
                  border: Border.all(color: LotusColors.border),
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
                            style: const TextStyle(
                              color: LotusColors.primaryText,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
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
                              color:
                                  LotusColors.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              transaction.installmentLabel!,
                              style: const TextStyle(
                                color: LotusColors.primary,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ] else if (transaction.isRecurring) ...<Widget>[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.repeat_rounded,
                            size: 12,
                            color: LotusColors.mutedText,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      accountName != null && accountName!.isNotEmpty
                          ? '${transaction.categoryName} · $accountName · ${transaction.paymentMethod} · ${LotusFormatters.formatShortDate(transaction.date)}'
                          : '${transaction.categoryName} · ${transaction.paymentMethod} · ${LotusFormatters.formatShortDate(transaction.date)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: LotusColors.mutedText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SplitCurrencyText(
                value: transaction.isIncome
                    ? transaction.amount
                    : -transaction.amount,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: amountColor,
                decimalColor: amountColor.withValues(alpha: 0.55),
                showPlus: transaction.isIncome,
                hide: hideBalance,
              ),
              if (onDelete != null) ...<Widget>[
                const SizedBox(width: 6),
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  color: LotusColors.mutedText,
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
          color: LotusColors.secondaryBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: LotusColors.border),
        ),
        child: row,
      );
    }

    return Column(
      children: <Widget>[
        row,
        if (showBottomDivider)
          const Padding(
            padding: EdgeInsets.only(left: 66, right: 16),
            child: Divider(
              height: 1,
              thickness: 0.6,
              color: LotusColors.border,
            ),
          ),
      ],
    );
  }
}
