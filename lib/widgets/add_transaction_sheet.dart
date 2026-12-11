import 'package:material_ui/material_ui.dart';

import '../models/lotus_category.dart';
import '../models/lotus_transaction.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import 'delete_transaction_dialog.dart';

/// Ultra-fast Lotus 2.0 Quick-Entry & Edit Sheet:
/// - Supports Despesa, Receita, and Transferência entre contas.
/// - Giant hero amount input with 1-tap quick-increment chips (+10, +25, +50, +100).
/// - 1-tap Category chips + direct Bank Account or Credit Card selection.
/// - Smart Credit Card installment splitting + invoice month preview.
class AddTransactionBottomSheet extends StatefulWidget {
  const AddTransactionBottomSheet({
    super.key,
    required this.store,
    this.existing,
    this.initialType = 'despesa',
    this.initialCreditCardId,
  });

  final LotusStore store;
  final LotusTransaction? existing;
  final String initialType;
  final String? initialCreditCardId;

  static Future<void> show(
    BuildContext context,
    LotusStore store, {
    LotusTransaction? existing,
    String initialType = 'despesa',
    String? initialCreditCardId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddTransactionBottomSheet(
        store: store,
        existing: existing,
        initialType: initialType,
        initialCreditCardId: initialCreditCardId,
      ),
    );
  }

  @override
  State<AddTransactionBottomSheet> createState() =>
      _AddTransactionBottomSheetState();
}

class _AddTransactionBottomSheetState extends State<AddTransactionBottomSheet> {
  static const List<String> _paymentMethods = <String>[
    'Pix',
    'Crédito',
    'Débito',
    'Dinheiro',
  ];

  static const List<int> _installmentPresets = <int>[1, 2, 3, 6, 10, 12];
  static const List<double> _quickAmounts = <double>[10, 25, 50, 100];

  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;

  late String _selectedType; // 'despesa', 'receita', 'transferencia'
  LotusCategory? _selectedCategory;
  late String _selectedAccountId;
  late String _transferToAccountId;
  String? _selectedCreditCardId;
  late String _selectedPaymentMethod;
  late DateTime _selectedDate;
  late bool _isRecurring;
  int _installments = 1;
  String? _errorMessage;

  bool get _isEditing => widget.existing != null;
  bool get _isTransfer => _selectedType == 'transferencia';

  bool get _showInstallmentSection =>
      !_isEditing &&
      _selectedType == 'despesa' &&
      (_selectedPaymentMethod == 'Crédito' || _selectedCreditCardId != null);

  @override
  void initState() {
    super.initState();
    final accounts = widget.store.accounts;
    final defaultAcc = accounts.isNotEmpty ? accounts.first.id : 'acc_inter';
    final secondAcc = accounts.length > 1 ? accounts[1].id : defaultAcc;

    final existing = widget.existing;
    if (existing != null) {
      _amountController = TextEditingController(
        text: existing.amount.toStringAsFixed(2).replaceAll('.', ','),
      );
      _descriptionController =
          TextEditingController(text: existing.description);
      _selectedType = existing.type == 'transferencia'
          ? 'transferencia'
          : (existing.type == 'receita' ? 'receita' : 'despesa');
      _selectedAccountId = existing.accountId;
      _transferToAccountId = existing.transferToAccountId ?? secondAcc;
      _selectedCreditCardId = existing.creditCardId;
      _selectedPaymentMethod = _paymentMethods.contains(existing.paymentMethod)
          ? existing.paymentMethod
          : 'Pix';
      _selectedDate = existing.date;
      _isRecurring = existing.isRecurring;

      if (!_isTransfer) {
        final cats = widget.store.categoriesByType(_selectedType);
        _selectedCategory = cats.cast<LotusCategory?>().firstWhere(
              (c) =>
                  c != null &&
                  (c.id == existing.categoryId ||
                      c.name == existing.categoryName),
              orElse: () => cats.isNotEmpty ? cats.first : null,
            );
      }
    } else {
      _amountController = TextEditingController();
      _descriptionController = TextEditingController();
      _selectedType = widget.initialType == 'receita'
          ? 'receita'
          : (widget.initialType == 'transferencia'
              ? 'transferencia'
              : 'despesa');
      _selectedAccountId = defaultAcc;
      _transferToAccountId = secondAcc;
      _selectedCreditCardId =
          _selectedType == 'despesa' ? widget.initialCreditCardId : null;
      _selectedPaymentMethod =
          _selectedCreditCardId != null ? 'Crédito' : 'Pix';
      _selectedDate = DateTime.now();
      _isRecurring = false;
      if (!_isTransfer) {
        final defaults = widget.store.categoriesByType(_selectedType);
        if (defaults.isNotEmpty) {
          _selectedCategory = defaults.first;
        }
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _changeType(String newType) {
    if (_selectedType == newType) return;
    setState(() {
      _selectedType = newType;
      _errorMessage = null;
      if (newType == 'transferencia') {
        _selectedCreditCardId = null;
        _installments = 1;
      } else {
        final cats = widget.store.categoriesByType(newType);
        _selectedCategory = cats.isNotEmpty ? cats.first : null;
        if (newType != 'despesa') {
          _selectedCreditCardId = null;
          _installments = 1;
        }
      }
    });
  }

  void _addQuickAmount(double delta) {
    final current = LotusFormatters.parseAmount(_amountController.text);
    final next = current + delta;
    _amountController.text = next.toStringAsFixed(2).replaceAll('.', ',');
    setState(() => _errorMessage = null);
  }

  void _changePaymentMethod(String method) {
    setState(() {
      _selectedPaymentMethod = method;
      if (method != 'Crédito') {
        _selectedCreditCardId = null;
        _installments = 1;
      }
    });
  }

  Future<void> _pickDate() async {
    final p = context.lotus;
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: (p.isDark ? LotusTheme.darkTheme : LotusTheme.lightTheme),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedDate.hour,
          _selectedDate.minute,
        );
      });
    }
  }

  Future<void> _deleteExisting() async {
    final existing = widget.existing;
    if (existing == null) return;
    final scope = await showDeleteTransactionDialog(context, existing);
    if (!mounted || scope == DeleteTransactionScope.cancel) return;
    Navigator.of(context).pop();
    await performTransactionDeletion(context, widget.store, existing, scope);
  }

  Future<void> _save() async {
    final amount = LotusFormatters.parseAmount(_amountController.text);
    if (amount <= 0) {
      setState(() => _errorMessage = 'Informe um valor maior que zero.');
      return;
    }

    if (_isTransfer) {
      if (_selectedAccountId == _transferToAccountId) {
        setState(
          () => _errorMessage = 'Escolha contas de origem e destino diferentes.',
        );
        return;
      }
      await widget.store.addTransfer(
        fromAccountId: _selectedAccountId,
        toAccountId: _transferToAccountId,
        amount: amount,
        date: _selectedDate,
        description: _descriptionController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transferência registrada!')),
      );
      return;
    }

    if (_selectedCategory == null) {
      setState(() => _errorMessage = 'Selecione uma categoria.');
      return;
    }

    final existing = widget.existing;
    if (existing != null) {
      await widget.store.updateTransaction(
        existing: existing,
        type: _selectedType,
        amount: amount,
        category: _selectedCategory!,
        description: _descriptionController.text,
        date: _selectedDate,
        paymentMethod: _selectedPaymentMethod,
        isRecurring: _isRecurring,
        accountId: _selectedAccountId,
        creditCardId: _selectedCreditCardId,
        clearCreditCard: _selectedCreditCardId == null,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lançamento atualizado!')),
      );
      return;
    }

    final count = _showInstallmentSection ? _installments : 1;
    await widget.store.addTransaction(
      type: _selectedType,
      amount: amount,
      category: _selectedCategory!,
      description: _descriptionController.text,
      date: _selectedDate,
      paymentMethod: _selectedPaymentMethod,
      isRecurring: count > 1 ? false : _isRecurring,
      accountId: _selectedAccountId,
      creditCardId: _selectedCreditCardId,
      installments: count,
    );

    if (!mounted) return;
    Navigator.of(context).pop();
    final message = count > 1
        ? 'Compra parcelada em ${count}x lançada!'
        : (_selectedType == 'receita'
            ? 'Receita lançada no Lotus!'
            : 'Despesa lançada no Lotus!');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final categories =
        _isTransfer ? <LotusCategory>[] : widget.store.categoriesByType(_selectedType);
    final accounts = widget.store.accounts;
    final cards = widget.store.creditCards;

    final accentColor = _selectedType == 'receita'
        ? p.income
        : (_isTransfer ? p.accent : p.expense);

    final selectedCard = widget.store.creditCardById(_selectedCreditCardId);
    final previewBillMonth = selectedCard != null
        ? LotusFormatters.formatMonthYear(
            selectedCard.invoiceMonthForPurchase(_selectedDate),
          )
        : null;

    final now = DateTime.now();
    final isToday = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday = _selectedDate.year == yesterday.year &&
        _selectedDate.month == yesterday.month &&
        _selectedDate.day == yesterday.day;

    final saveLabel = _isEditing
        ? 'Atualizar lançamento'
        : (_isTransfer
            ? 'Confirmar transferência'
            : (_showInstallmentSection && _installments > 1
                ? 'Salvar em ${_installments}x'
                : (_selectedType == 'receita'
                    ? 'Salvar receita'
                    : 'Salvar despesa')));

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(color: p.border),
            left: BorderSide(color: p.border),
            right: BorderSide(color: p.border),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      _isEditing ? 'Editar lançamento' : 'Novo lançamento',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_isEditing)
                      IconButton(
                        onPressed: _deleteExisting,
                        icon: Icon(Icons.delete_outline_rounded,
                            color: p.expense),
                        tooltip: 'Excluir lançamento',
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Type segmented pills: Despesa | Receita | Transferência
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      _TypePill(
                        label: 'Despesa',
                        selected: _selectedType == 'despesa',
                        activeColor: p.expense,
                        onTap: () => _changeType('despesa'),
                      ),
                      _TypePill(
                        label: 'Receita',
                        selected: _selectedType == 'receita',
                        activeColor: p.income,
                        onTap: () => _changeType('receita'),
                      ),
                      if (!_isEditing)
                        _TypePill(
                          label: 'Transferir',
                          selected: _selectedType == 'transferencia',
                          activeColor: p.accent,
                          onTap: () => _changeType('transferencia'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Giant Fast Amount Input + 1-tap quick chips
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.45),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            'R\$',
                            style: TextStyle(
                              color: accentColor,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _amountController,
                              autofocus: !_isEditing,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 32,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -1,
                                fontFeatures: LotusColors.tabularFigures,
                              ),
                              decoration: InputDecoration(
                                hintText: '0,00',
                                hintStyle: TextStyle(
                                  color: p.textMuted.withValues(alpha: 0.5),
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: _quickAmounts.map((val) {
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: InkWell(
                                onTap: () => _addQuickAmount(val),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 6),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: p.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Text(
                                    '+R\$ ${val.toInt()}',
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: LotusColors.tabularFigures,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),

                if (_errorMessage != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _errorMessage!,
                    style: TextStyle(
                      color: p.expense,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // Transfer Mode: From Account -> To Account
                if (_isTransfer) ...<Widget>[
                  Text(
                    'Conta de origem',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: accounts.map((acc) {
                      final selected = _selectedAccountId == acc.id;
                      return ChoiceChip(
                        avatar: Text(acc.icon),
                        label: Text(acc.name),
                        selected: selected,
                        selectedColor: p.accent.withValues(alpha: 0.2),
                        backgroundColor: p.surfaceElevated,
                        labelStyle: TextStyle(
                          color: selected ? p.accent : p.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        side: BorderSide(
                          color: selected ? p.accent : p.border,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedAccountId = acc.id),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Conta de destino',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: accounts.map((acc) {
                      final selected = _transferToAccountId == acc.id;
                      return ChoiceChip(
                        avatar: Text(acc.icon),
                        label: Text(acc.name),
                        selected: selected,
                        selectedColor: p.primary.withValues(alpha: 0.2),
                        backgroundColor: p.surfaceElevated,
                        labelStyle: TextStyle(
                          color: selected ? p.primary : p.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        side: BorderSide(
                          color: selected ? p.primary : p.border,
                        ),
                        onSelected: (_) =>
                            setState(() => _transferToAccountId = acc.id),
                      );
                    }).toList(),
                  ),
                ] else ...<Widget>[
                  // Categories 1-tap horizontal strip
                  Text(
                    'Categoria',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final cat = categories[idx];
                        final selected = _selectedCategory?.id == cat.id;
                        return ChoiceChip(
                          avatar: Text(cat.icon,
                              style: const TextStyle(fontSize: 14)),
                          label: Text(cat.name),
                          selected: selected,
                          selectedColor: cat.color.withValues(alpha: 0.22),
                          backgroundColor: p.surfaceElevated,
                          labelStyle: TextStyle(
                            color: selected ? cat.color : p.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                          side: BorderSide(
                            color: selected ? cat.color : p.border,
                          ),
                          onSelected: (_) =>
                              setState(() => _selectedCategory = cat),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Payment Method pills
                  Text(
                    'Forma de pagamento',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: _paymentMethods.map((method) {
                      final selected = _selectedPaymentMethod == method;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: InkWell(
                            onTap: () => _changePaymentMethod(method),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selected
                                    ? p.primary.withValues(alpha: 0.16)
                                    : p.surfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selected ? p.primary : p.border,
                                ),
                              ),
                              child: Text(
                                method,
                                style: TextStyle(
                                  color:
                                      selected ? p.primary : p.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  // Credit Cards selector when paying with Crédito on Despesa
                  if (_selectedType == 'despesa' &&
                      _selectedPaymentMethod == 'Crédito' &&
                      cards.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          'Cartão de crédito',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (previewBillMonth != null)
                          Text(
                            'Fatura: $previewBillMonth',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 38,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: cards.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          if (idx == 0) {
                            final selected = _selectedCreditCardId == null;
                            return ChoiceChip(
                              label: const Text('Sem cartão específico'),
                              selected: selected,
                              selectedColor: p.surfaceElevated,
                              backgroundColor: p.surfaceElevated,
                              labelStyle: TextStyle(
                                color:
                                    selected ? p.textPrimary : p.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              side: BorderSide(
                                color: selected ? p.primary : p.border,
                              ),
                              onSelected: (_) => setState(
                                () => _selectedCreditCardId = null,
                              ),
                            );
                          }
                          final card = cards[idx - 1];
                          final selected = _selectedCreditCardId == card.id;
                          return ChoiceChip(
                            avatar: Icon(
                              Icons.credit_card_rounded,
                              size: 15,
                              color: selected ? Colors.white : card.color,
                            ),
                            label: Text(card.name),
                            selected: selected,
                            selectedColor: card.color,
                            backgroundColor: p.surfaceElevated,
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : p.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                            side: BorderSide(
                              color: selected ? card.color : p.border,
                            ),
                            onSelected: (_) => setState(() {
                              _selectedCreditCardId = card.id;
                              _selectedAccountId = card.linkedAccountId;
                            }),
                          );
                        },
                      ),
                    ),
                  ],

                  // Installments presets (1x..12x)
                  if (_showInstallmentSection) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      'Parcelamento',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: _installmentPresets.map((qty) {
                        final selected = _installments == qty;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2.5),
                            child: InkWell(
                              onTap: () =>
                                  setState(() => _installments = qty),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? p.accent
                                      : p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected ? p.accent : p.border,
                                  ),
                                ),
                                child: Text(
                                  '${qty}x',
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : p.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],

                  // Account selector (when not using a dedicated credit card)
                  if (_selectedCreditCardId == null &&
                      accounts.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 14),
                    Text(
                      'Conta bancária',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 38,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: accounts.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final acc = accounts[idx];
                          final selected = _selectedAccountId == acc.id;
                          return ChoiceChip(
                            avatar: Text(acc.icon,
                                style: const TextStyle(fontSize: 13)),
                            label: Text(acc.name),
                            selected: selected,
                            selectedColor: acc.color.withValues(alpha: 0.2),
                            backgroundColor: p.surfaceElevated,
                            labelStyle: TextStyle(
                              color: selected ? acc.color : p.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                            side: BorderSide(
                              color: selected ? acc.color : p.border,
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedAccountId = acc.id),
                          );
                        },
                      ),
                    ),
                  ],
                ],

                const SizedBox(height: 14),

                // Fast Date pills + Description
                Row(
                  children: <Widget>[
                    _DateChip(
                      label: 'Hoje',
                      selected: isToday,
                      onTap: () =>
                          setState(() => _selectedDate = DateTime.now()),
                    ),
                    const SizedBox(width: 6),
                    _DateChip(
                      label: 'Ontem',
                      selected: isYesterday,
                      onTap: () => setState(() => _selectedDate = yesterday),
                    ),
                    const SizedBox(width: 6),
                    _DateChip(
                      label: (!isToday && !isYesterday)
                          ? LotusFormatters.formatShortDate(_selectedDate)
                          : 'Data',
                      selected: !isToday && !isYesterday,
                      icon: Icons.calendar_today_rounded,
                      onTap: _pickDate,
                    ),
                    const Spacer(),
                    if (!_isTransfer && _installments <= 1)
                      InkWell(
                        onTap: () =>
                            setState(() => _isRecurring = !_isRecurring),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: _isRecurring
                                ? p.primary.withValues(alpha: 0.16)
                                : p.surfaceElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _isRecurring ? p.primary : p.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.repeat_rounded,
                                size: 14,
                                color:
                                    _isRecurring ? p.primary : p.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Fixa',
                                style: TextStyle(
                                  color: _isRecurring
                                      ? p.primary
                                      : p.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: _descriptionController,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(color: p.textPrimary, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: _isTransfer
                        ? 'Descrição opcional (ex.: Reserva)'
                        : 'Descrição (ex.: Mercado, Uber, Almoço...)',
                    prefixIcon: Icon(Icons.edit_note_rounded,
                        color: p.textMuted, size: 20),
                  ),
                ),
                const SizedBox(height: 16),

                SizedBox(
                  height: 50,
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      saveLabel,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  const _TypePill({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : p.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? p.primary.withValues(alpha: 0.16) : p.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? p.primary : p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon,
                  size: 13, color: selected ? p.primary : p.textSecondary),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? p.primary : p.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
