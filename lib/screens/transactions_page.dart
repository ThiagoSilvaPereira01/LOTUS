import 'package:material_ui/material_ui.dart';

import '../models/lotus_transaction.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/csv_exporter.dart';
import '../utils/lotus_csv.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/delete_transaction_dialog.dart';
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
          margin: EdgeInsets.fromLTRB(16, 0, 16, 94),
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
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 94),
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
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Top Filters Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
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
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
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
                          size: 20,
                        ),
                        constraints:
                            const BoxConstraints(minWidth: 34, minHeight: 34),
                        padding: EdgeInsets.zero,
                        tooltip: 'Contas fixas',
                      ),
                      IconButton(
                        onPressed: () => _exportCsv(filtered),
                        icon: const Icon(
                          Icons.download_rounded,
                          color: LotusColors.primary,
                          size: 21,
                        ),
                        constraints:
                            const BoxConstraints(minWidth: 34, minHeight: 34),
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
              const SizedBox(height: 12),

              // Search bar
              TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                style: const TextStyle(
                  color: LotusColors.primaryText,
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: 'Buscar por descrição, categoria ou Pix...',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: LotusColors.secondaryText,
                    size: 20,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            color: LotusColors.secondaryText,
                            size: 18,
                          ),
                        )
                      : null,
                  fillColor: LotusColors.secondaryBackground,
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),

              // Type chips + Category dropdown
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
                            onTap: () => setState(() => _filterType = 'todos'),
                          ),
                          const SizedBox(width: 6),
                          _FilterChip(
                            label: 'Despesa',
                            selected: _filterType == 'despesa',
                            activeColor: LotusColors.primary,
                            onTap: () =>
                                setState(() => _filterType = 'despesa'),
                          ),
                          const SizedBox(width: 6),
                          _FilterChip(
                            label: 'Receita',
                            selected: _filterType == 'receita',
                            activeColor: LotusColors.secondary,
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
                      height: 36,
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
                          iconEnabledColor: LotusColors.secondaryText,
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
            ],
          ),
        ),

        // Filtered Transactions List
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Nenhuma transação encontrada para os filtros selecionados.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: LotusColors.secondaryText,
                        fontSize: 14,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                  itemCount: filtered.length,
                  itemBuilder: (_, index) {
                    final tx = filtered[index];
                    return Dismissible(
                      key: ValueKey<String>(tx.id),
                      direction: DismissDirection.endToStart,
                      confirmDismiss: (_) async {
                        final scope =
                            await showDeleteTransactionDialog(context, tx);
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
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.only(right: 20),
                        alignment: Alignment.centerRight,
                        decoration: BoxDecoration(
                          color: LotusColors.primary,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.delete_rounded,
                          color: LotusColors.primaryText,
                        ),
                      ),
                      child: TransactionTile(
                        transaction: tx,
                        hideBalance: store.hideBalance,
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
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.activeColor = LotusColors.primary,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? activeColor : LotusColors.secondaryBackground,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? activeColor : LotusColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color:
                selected ? LotusColors.primaryText : LotusColors.secondaryText,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}
