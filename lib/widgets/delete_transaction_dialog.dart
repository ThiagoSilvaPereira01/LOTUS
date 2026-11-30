import 'package:material_ui/material_ui.dart';

import '../models/lotus_transaction.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';

enum DeleteTransactionScope {
  cancel,
  single,
  allInstallments,
}

/// Shows a confirmation dialog tailored for regular vs installment transactions.
Future<DeleteTransactionScope> showDeleteTransactionDialog(
  BuildContext context,
  LotusTransaction tx,
) async {
  if (!tx.isInstallment || tx.installmentGroupId == null) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir lançamento?'),
        content: Text(
          'Deseja remover "${tx.description}"? Esta ação não pode ser desfeita.',
          style: const TextStyle(color: LotusColors.secondaryText),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: LotusColors.secondaryText),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: LotusColors.primary,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    return (confirmed ?? false)
        ? DeleteTransactionScope.single
        : DeleteTransactionScope.cancel;
  }

  final scope = await showDialog<DeleteTransactionScope>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Excluir parcela ${tx.installmentLabel}?'),
      content: Text(
        '"${tx.description}" faz parte de uma compra em ${tx.installmentTotal}x. '
        'Você quer excluir só esta parcela ou toda a série?',
        style: const TextStyle(color: LotusColors.secondaryText),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(DeleteTransactionScope.cancel),
          child: const Text(
            'Cancelar',
            style: TextStyle(color: LotusColors.secondaryText),
          ),
        ),
        OutlinedButton(
          onPressed: () =>
              Navigator.of(context).pop(DeleteTransactionScope.single),
          style: OutlinedButton.styleFrom(
            foregroundColor: LotusColors.primaryText,
            side: const BorderSide(color: LotusColors.border),
          ),
          child: Text('Só ${tx.installmentLabel}'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop(DeleteTransactionScope.allInstallments),
          style: FilledButton.styleFrom(
            backgroundColor: LotusColors.primary,
          ),
          child: Text('Todas (${tx.installmentTotal}x)'),
        ),
      ],
    ),
  );

  return scope ?? DeleteTransactionScope.cancel;
}

/// Executes the chosen deletion scope and shows feedback above the nav bar.
Future<bool> performTransactionDeletion(
  BuildContext context,
  LotusStore store,
  LotusTransaction tx,
  DeleteTransactionScope scope,
) async {
  if (scope == DeleteTransactionScope.cancel) return false;

  if (scope == DeleteTransactionScope.allInstallments &&
      tx.installmentGroupId != null) {
    await store.deleteInstallmentGroup(tx.installmentGroupId!);
  } else {
    await store.deleteTransaction(tx.id);
  }

  if (!context.mounted) return true;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 94),
      content: Text(
        scope == DeleteTransactionScope.allInstallments
            ? 'Todas as ${tx.installmentTotal} parcelas foram excluídas.'
            : 'Lançamento excluído.',
      ),
      duration: const Duration(seconds: 2),
    ),
  );
  return true;
}
