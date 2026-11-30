import 'package:material_ui/material_ui.dart';

import '../models/lotus_transaction.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.hideBalance,
    this.onTap,
    this.onDelete,
  });

  final LotusTransaction transaction;
  final bool hideBalance;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final amountColor =
        transaction.isIncome ? LotusColors.secondary : LotusColors.primaryText;
    final formattedValue = hideBalance
        ? 'R\$ ••••'
        : '${transaction.isIncome ? '+ ' : '- '}${LotusFormatters.formatCurrency(transaction.amount)}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: LotusColors.secondaryBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LotusColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: transaction.categoryColor.withValues(alpha: 0.14),
                    border: Border.all(
                      color: transaction.categoryColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    transaction.categoryIcon,
                    style: const TextStyle(fontSize: 19),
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
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    LotusColors.primary.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: LotusColors.primary
                                      .withValues(alpha: 0.4),
                                ),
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
                              size: 13,
                              color: LotusColors.secondaryText,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${transaction.categoryName} • ${transaction.paymentMethod}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: LotusColors.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      formattedValue,
                      style: TextStyle(
                        color: amountColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      LotusFormatters.formatShortDate(transaction.date),
                      style: const TextStyle(
                        color: LotusColors.secondaryText,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                if (onDelete != null) ...<Widget>[
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    color: LotusColors.secondaryText,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    tooltip: 'Excluir',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
