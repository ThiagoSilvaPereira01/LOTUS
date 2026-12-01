import 'package:material_ui/material_ui.dart';

import '../models/lotus_transaction.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/csv_exporter.dart';
import '../utils/lotus_csv.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/delete_transaction_dialog.dart';
import '../widgets/import_statement_sheet.dart';
import '../widgets/month_selector.dart';
import '../widgets/recurring_bills_sheet.dart';
import '../widgets/transaction_tile.dart';

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({
    super.key,
    required this.store,
  });

  final LotusStore store;

  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  final TextEditingController _searchController = TextEditingController();

  DateTime _filterMonth = DateTime(DateTime.now().year, DateTime.now().month);
  String _filterType = 'todos';
  String _filterCategory = 'Todas';
  String _filterAccountId = 'todas';
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _deleteTransaction(LotusTransaction tx) async {
    final scope = await showDeleteTransactionDialog(context, tx);
    if (!mounted) return;
    await performTransactionDeletion(context, widget.store, tx, scope);
  }

  Future<void> _exportCsv(List<LotusTransaction> items) async {
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, 20),
          content: Text('Não há lançamentos para exportar neste filtro.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final csv = LotusCsvBuilder.buildTransactionsCsv(items);
    final monthStr = _filterMonth.month.toString().padLeft(2, '0');
    final filename = 'lotus_extrato_${_filterMonth.year}_$monthStr.csv';
    final downloaded = await exportCsvFile(
      filename: filename,
      csvContent: csv,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        backgroundColor: LotusColors.secondary,
        content: Text(
          downloaded
              ? 'CSV exportado: $filename'
              : 'CSV copiado para a área de transferência!',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final categoryOptions = store.filterCategoryOptions;
    final safeCategory =
        categoryOptions.contains(_filterCategory) ? _filterCategory : 'Todas';

    final filtered = store.filterTransactions(
      month: _filterMonth,
      type: _filterType,
      categoryName: safeCategory,
      searchQuery: _searchQuery,
      accountId: _filterAccountId,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = constraints.maxWidth >= 760 ? 24.0 : 20.0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Minimalist header + filters
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'Extrato',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: LotusColors.primaryText,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            onPressed: () => RecurringBillsSheet.show(
                              context,
                              store,
                              _filterMonth,
                            ),
                            icon: const Icon(
                              Icons.repeat_rounded,
                              color: LotusColors.secondaryText,
                              size: 19,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            padding: EdgeInsets.zero,
                            tooltip: 'Contas fixas',
                          ),
                          IconButton(
                            onPressed: () =>
                                ImportStatementSheet.show(context, store),
                            icon: const Icon(
                              Icons.upload_file_rounded,
                              color: LotusColors.primary,
                              size: 20,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            padding: EdgeInsets.zero,
                            tooltip: 'Importar extrato (.PDF / .OFX / .CSV)',
                          ),
                          IconButton(
                            onPressed: () => _exportCsv(filtered),
                            icon: const Icon(
                              Icons.download_rounded,
                              color: LotusColors.secondaryText,
                              size: 20,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            padding: EdgeInsets.zero,
                            tooltip: 'Exportar CSV',
                          ),
                          const SizedBox(width: 4),
                          MonthSelector(
                            selectedMonth: _filterMonth,
                            onChanged: (month) =>
                                setState(() => _filterMonth = month),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Search bar
                  TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    style: const TextStyle(
                      color: LotusColors.primaryText,
                      fontSize: 13.5,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Buscar por descrição, categoria ou pagamento',
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: LotusColors.mutedText,
                        size: 19,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                color: LotusColors.mutedText,
                                size: 17,
                              ),
                            )
                          : null,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Type segmented pills + category dropdown
                  Row(
                    children: <Widget>[
                      Expanded(
                        flex: 6,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: <Widget>[
                              _FilterChip(
                                label: 'Todos',
                                selected: _filterType == 'todos',
                                onTap: () =>
                                    setState(() => _filterType = 'todos'),
                              ),
                              const SizedBox(width: 6),
                              _FilterChip(
                                label: 'Despesas',
                                selected: _filterType == 'despesa',
                                onTap: () =>
                                    setState(() => _filterType = 'despesa'),
                              ),
                              const SizedBox(width: 6),
                              _FilterChip(
                                label: 'Receitas',
                                selected: _filterType == 'receita',
                                onTap: () =>
                                    setState(() => _filterType = 'receita'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 4,
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: LotusColors.secondaryBackground,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: LotusColors.border),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: safeCategory,
                              isExpanded: true,
                              dropdownColor: LotusColors.secondaryBackground,
                              iconEnabledColor: LotusColors.mutedText,
                              style: const TextStyle(
                                color: LotusColors.primaryText,
                                fontSize: 12,
                              ),
                              items: categoryOptions
                                  .map(
                                    (cat) => DropdownMenuItem<String>(
                                      value: cat,
                                      child: Text(
                                        cat,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _filterCategory = val);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Bank / Account filter pills
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        _FilterChip(
                          label: 'Todas contas',
                          selected: _filterAccountId == 'todas',
                          onTap: () =>
                              setState(() => _filterAccountId = 'todas'),
                        ),
                        ...store.accounts.map(
                          (acc) => Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: _FilterChip(
                              label: acc.name,
                              dotColor: acc.color,
                              selected: _filterAccountId == acc.id,
                              onTap: () =>
                                  setState(() => _filterAccountId = acc.id),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Single clean grouped list with hairlines
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Nenhuma transação encontrada para este filtro.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: LotusColors.mutedText,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 32),
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: LotusColors.secondaryBackground,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: LotusColors.border),
                        ),
                        child: Column(
                          children: List<Widget>.generate(
                            filtered.length,
                            (index) {
                              final tx = filtered[index];
                              return Dismissible(
                                key: ValueKey<String>(tx.id),
                                direction: DismissDirection.endToStart,
                                confirmDismiss: (_) async {
                                  final scope =
                                      await showDeleteTransactionDialog(
                                    context,
                                    tx,
                                  );
                                  if (!context.mounted ||
                                      scope == DeleteTransactionScope.cancel) {
                                    return false;
                                  }
                                  await performTransactionDeletion(
                                    context,
                                    widget.store,
                                    tx,
                                    scope,
                                  );
                                  return false;
                                },
                                background: Container(
                                  padding: const EdgeInsets.only(right: 20),
                                  alignment: Alignment.centerRight,
                                  color: LotusColors.primary,
                                  child: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: LotusColors.primaryText,
                                  ),
                                ),
                                child: TransactionTile(
                                  transaction: tx,
                                  hideBalance: store.hideBalance,
                                  accountName:
                                      store.accountById(tx.accountId).name,
                                  grouped: true,
                                  showBottomDivider:
                                      index != filtered.length - 1,
                                  onTap: () => AddTransactionBottomSheet.show(
                                    context,
                                    store,
                                    existing: tx,
                                  ),
                                  onDelete: () => _deleteTransaction(tx),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? LotusColors.elevatedBackground
              : LotusColors.secondaryBackground,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? (dotColor ?? LotusColors.primary)
                : LotusColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (dotColor != null) ...<Widget>[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? LotusColors.primaryText
                    : LotusColors.secondaryText,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
