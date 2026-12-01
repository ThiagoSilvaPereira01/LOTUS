import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/lotus_category.dart';
import '../models/lotus_transaction.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import 'delete_transaction_dialog.dart';

/// Quick-entry & Edit Bottom Sheet:
/// - New transaction: 3-tap flow + automatic Crédito installment splitting (2x..24x).
/// - Existing transaction: pre-filled edit mode + quick delete option.
class AddTransactionBottomSheet extends StatefulWidget {
  const AddTransactionBottomSheet({
    super.key,
    required this.store,
    this.existing,
    this.initialType = 'despesa',
  });

  final LotusStore store;
  final LotusTransaction? existing;
  final String initialType;

  static Future<void> show(
    BuildContext context,
    LotusStore store, {
    LotusTransaction? existing,
    String initialType = 'despesa',
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddTransactionBottomSheet(
        store: store,
        existing: existing,
        initialType: initialType,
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

  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;

  late String _selectedType;
  LotusCategory? _selectedCategory;
  late String _selectedAccountId;
  late String _selectedPaymentMethod;
  late DateTime _selectedDate;
  late bool _isRecurring;
  int _installments = 1;
  String? _errorMessage;

  bool get _isEditing => widget.existing != null;

  bool get _showInstallmentSection =>
      !_isEditing &&
      _selectedType == 'despesa' &&
      _selectedPaymentMethod == 'Crédito';

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _amountController = TextEditingController(
        text: existing.amount.toStringAsFixed(2).replaceAll('.', ','),
      );
      _descriptionController =
          TextEditingController(text: existing.description);
      _selectedType = existing.type;
      _selectedAccountId = existing.accountId;
      _selectedPaymentMethod = _paymentMethods.contains(existing.paymentMethod)
          ? existing.paymentMethod
          : 'Pix';
      _selectedDate = existing.date;
      _isRecurring = existing.isRecurring;

      final cats = widget.store.categoriesByType(_selectedType);
      _selectedCategory = cats.cast<LotusCategory?>().firstWhere(
            (c) =>
                c != null &&
                (c.id == existing.categoryId ||
                    c.name == existing.categoryName),
            orElse: () => cats.isNotEmpty ? cats.first : null,
          );
    } else {
      _amountController = TextEditingController();
      _descriptionController = TextEditingController();
      _selectedType =
          widget.initialType == 'receita' ? 'receita' : 'despesa';
      _selectedAccountId = widget.store.accounts.isNotEmpty
          ? widget.store.accounts.first.id
          : 'acc_inter';
      _selectedPaymentMethod = 'Pix';
      _selectedDate = DateTime.now();
      _isRecurring = false;
      final defaults = widget.store.categoriesByType(_selectedType);
      if (defaults.isNotEmpty) {
        _selectedCategory = defaults.first;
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
    final cats = widget.store.categoriesByType(newType);
    setState(() {
      _selectedType = newType;
      _selectedCategory = cats.isNotEmpty ? cats.first : null;
      if (newType != 'despesa') _installments = 1;
      _errorMessage = null;
    });
  }

  void _changePaymentMethod(String method) {
    setState(() {
      _selectedPaymentMethod = method;
      if (method != 'Crédito') _installments = 1;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: LotusTheme.darkTheme.copyWith(
            colorScheme: const ColorScheme.dark(
              primary: LotusColors.primary,
              surface: LotusColors.secondaryBackground,
              onSurface: LotusColors.primaryText,
            ),
          ),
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
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, 94),
          backgroundColor: LotusColors.elevatedBackground,
          content: Text('Lançamento atualizado!'),
          duration: Duration(seconds: 2),
        ),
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
      installments: count,
    );

    if (!mounted) return;
    Navigator.of(context).pop();
    final message = count > 1
        ? 'Compra parcelada em ${count}x lançada!'
        : (_selectedType == 'receita'
            ? 'Receita lançada no Lotus!'
            : 'Despesa lançada no Lotus!');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 94),
        backgroundColor: _selectedType == 'receita'
            ? LotusColors.secondary
            : LotusColors.elevatedBackground,
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.store.categoriesByType(_selectedType);
    final accentColor = _selectedType == 'receita'
        ? LotusColors.secondary
        : LotusColors.primary;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final parsedAmount = LotusFormatters.parseAmount(_amountController.text);
    final existing = widget.existing;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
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
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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

                if (_isEditing) ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Text(
                            'Editar lançamento',
                            style: TextStyle(
                              color: LotusColors.primaryText,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (existing != null &&
                              existing.isInstallment) ...<Widget>[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    LotusColors.primary.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: LotusColors.primary
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                'Parcela ${existing.installmentLabel}',
                                style: const TextStyle(
                                  color: LotusColors.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      IconButton(
                        onPressed: _deleteExisting,
                        icon: const Icon(Icons.delete_outline_rounded),
                        color: LotusColors.primary,
                        tooltip: 'Excluir lançamento',
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),

                // Despesa / Receita ChoiceChips
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _TypePill(
                        label: 'Despesa',
                        icon: Icons.arrow_downward_rounded,
                        selected: _selectedType == 'despesa',
                        activeColor: LotusColors.primary,
                        onTap: () => _changeType('despesa'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _TypePill(
                        label: 'Receita',
                        icon: Icons.arrow_upward_rounded,
                        selected: _selectedType == 'receita',
                        activeColor: LotusColors.secondary,
                        onTap: () => _changeType('receita'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Focused numeric amount input
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: LotusColors.primaryBackground,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        'R\$',
                        style: TextStyle(
                          color: accentColor,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _amountController,
                          autofocus: !_isEditing,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          onChanged: (_) {
                            setState(() => _errorMessage = null);
                          },
                          style: const TextStyle(
                            color: LotusColors.primaryText,
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            hintText: '0,00',
                            helperText: _showInstallmentSection &&
                                    _installments > 1
                                ? 'Valor total da compra (dividido em ${_installments}x)'
                                : null,
                            helperStyle: const TextStyle(
                              color: LotusColors.secondaryText,
                              fontSize: 11,
                            ),
                            hintStyle: const TextStyle(
                              color: LotusColors.mutedText,
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                if (_errorMessage != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: LotusColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // Quick Category Picker
                const Text(
                  'Categoria',
                  style: TextStyle(
                    color: LotusColors.secondaryText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 78,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, index) {
                      final cat = categories[index];
                      final isSelected = _selectedCategory?.id == cat.id;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          setState(() {
                            _selectedCategory = cat;
                            _errorMessage = null;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 78,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? cat.color.withValues(alpha: 0.16)
                                : LotusColors.primaryBackground,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? cat.color
                                  : LotusColors.border,
                              width: isSelected ? 1.8 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                cat.icon,
                                style: const TextStyle(fontSize: 22),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                cat.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isSelected
                                      ? LotusColors.primaryText
                                      : LotusColors.secondaryText,
                                  fontSize: 11,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),

                // Account / Bank selector
                const Text(
                  'Conta / Banco',
                  style: TextStyle(
                    color: LotusColors.secondaryText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.store.accounts.map((acc) {
                    final selected = _selectedAccountId == acc.id;
                    return ChoiceChip(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: acc.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(acc.name),
                        ],
                      ),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: LotusColors.elevatedBackground,
                      backgroundColor: LotusColors.primaryBackground,
                      side: BorderSide(
                        color: selected ? acc.color : LotusColors.border,
                      ),
                      labelStyle: TextStyle(
                        color: selected
                            ? LotusColors.primaryText
                            : LotusColors.secondaryText,
                        fontSize: 12,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                      onSelected: (_) =>
                          setState(() => _selectedAccountId = acc.id),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Payment Method ChoiceChips
                const Text(
                  'Forma de pagamento',
                  style: TextStyle(
                    color: LotusColors.secondaryText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _paymentMethods.map((method) {
                    final selected = _selectedPaymentMethod == method;
                    return ChoiceChip(
                      label: Text(method),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: accentColor,
                      backgroundColor: LotusColors.primaryBackground,
                      side: BorderSide(
                        color: selected ? accentColor : LotusColors.border,
                      ),
                      labelStyle: TextStyle(
                        color: selected
                            ? LotusColors.primaryText
                            : LotusColors.secondaryText,
                        fontSize: 12,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                      onSelected: (_) => _changePaymentMethod(method),
                    );
                  }).toList(),
                ),

                // Credit Installments Selector (only for new Crédito expenses)
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  child: !_showInstallmentSection
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: LotusColors.primaryBackground,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: LotusColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    const Text(
                                      'Parcelamento no Crédito',
                                      style: TextStyle(
                                        color: LotusColors.secondaryText,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        _StepperButton(
                                          icon: Icons.remove_rounded,
                                          enabled: _installments > 1,
                                          onTap: () => setState(
                                            () => _installments =
                                                (_installments - 1).clamp(1, 24),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Text(
                                            '${_installments}x',
                                            style: const TextStyle(
                                              color: LotusColors.primaryText,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        _StepperButton(
                                          icon: Icons.add_rounded,
                                          enabled: _installments < 24,
                                          onTap: () => setState(
                                            () => _installments =
                                                (_installments + 1).clamp(1, 24),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: _installmentPresets.map((n) {
                                    final active = _installments == n;
                                    return GestureDetector(
                                      onTap: () =>
                                          setState(() => _installments = n),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: active
                                              ? LotusColors.primary
                                              : LotusColors.secondaryBackground,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: active
                                                ? LotusColors.primary
                                                : LotusColors.border,
                                          ),
                                        ),
                                        child: Text(
                                          n == 1 ? 'À vista' : '${n}x',
                                          style: TextStyle(
                                            color: active
                                                ? LotusColors.primaryText
                                                : LotusColors.secondaryText,
                                            fontSize: 12,
                                            fontWeight: active
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                                if (_installments > 1) ...<Widget>[
                                  const SizedBox(height: 10),
                                  _InstallmentPreview(
                                    totalAmount: parsedAmount,
                                    installments: _installments,
                                    startDate: _selectedDate,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 16),

                // Optional description + Auto-filled Date picker chip
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _descriptionController,
                        style: const TextStyle(
                          color: LotusColors.primaryText,
                          fontSize: 14,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Descrição (opcional)',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: LotusColors.primaryBackground,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: LotusColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 15,
                              color: LotusColors.secondaryText,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              LotusFormatters.formatShortDate(_selectedDate),
                              style: const TextStyle(
                                color: LotusColors.primaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                if (!(_showInstallmentSection && _installments > 1) &&
                    !(existing?.isInstallment ?? false)) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      const Text(
                        'Lançamento recorrente (mensal)',
                        style: TextStyle(
                          color: LotusColors.secondaryText,
                          fontSize: 13,
                        ),
                      ),
                      Switch(
                        value: _isRecurring,
                        activeTrackColor: accentColor,
                        activeThumbColor: LotusColors.primaryText,
                        inactiveTrackColor: LotusColors.primaryBackground,
                        onChanged: (v) => setState(() => _isRecurring = v),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),

                // Primary Save / Update Button
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: LotusColors.primaryText,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      _isEditing
                          ? 'Atualizar lançamento'
                          : (_showInstallmentSection && _installments > 1
                              ? 'Salvar em ${_installments}x'
                              : 'Salvar lançamento'),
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

class _InstallmentPreview extends StatelessWidget {
  const _InstallmentPreview({
    required this.totalAmount,
    required this.installments,
    required this.startDate,
  });

  final double totalAmount;
  final int installments;
  final DateTime startDate;

  @override
  Widget build(BuildContext context) {
    final endDate =
        LotusFormatters.addMonthsClamped(startDate, installments - 1);
    final perMonth = totalAmount > 0
        ? LotusFormatters.splitInstallmentAmounts(totalAmount, installments)
            .last
        : 0.0;
    final rangeText =
        '${LotusFormatters.formatMonthYear(startDate)} → ${LotusFormatters.formatMonthYear(endDate)}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: LotusColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: LotusColors.primary.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Expanded(
            child: Text(
              totalAmount > 0
                  ? '${installments}x de ${LotusFormatters.formatCurrency(perMonth)}'
                  : '${installments}x mensais automáticas',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: LotusColors.primaryText,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            rangeText,
            style: const TextStyle(
              color: LotusColors.secondaryText,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: LotusColors.secondaryBackground,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: LotusColors.border),
        ),
        child: Icon(
          icon,
          size: 16,
          color: enabled ? LotusColors.primaryText : LotusColors.mutedText,
        ),
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  const _TypePill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? activeColor : LotusColors.primaryBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? activeColor : LotusColors.border,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              icon,
              size: 16,
              color: selected
                  ? LotusColors.primaryText
                  : LotusColors.secondaryText,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? LotusColors.primaryText
                    : LotusColors.secondaryText,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
