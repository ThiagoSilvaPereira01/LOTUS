import 'package:material_ui/material_ui.dart';

import '../models/lotus_credit_card.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

class AddEditCreditCardSheet extends StatefulWidget {
  const AddEditCreditCardSheet({
    super.key,
    required this.store,
    this.existing,
  });

  final LotusStore store;
  final LotusCreditCard? existing;

  static Future<void> show(
    BuildContext context,
    LotusStore store, {
    LotusCreditCard? existing,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEditCreditCardSheet(store: store, existing: existing),
    );
  }

  @override
  State<AddEditCreditCardSheet> createState() => _AddEditCreditCardSheetState();
}

class _AddEditCreditCardSheetState extends State<AddEditCreditCardSheet> {
  static const List<String> _brands = <String>[
    'Mastercard',
    'Visa',
    'Elo',
    'Amex',
  ];

  static const List<Color> _cardColors = <Color>[
    Color(0xFF820AD1), // Nubank
    Color(0xFFFF7A00), // Inter
    Color(0xFFCC092F), // Bradesco
    Color(0xFF009EE3), // Mercado Pago
    Color(0xFF1E293B), // Black / Carbon
    Color(0xFF059669), // Emerald
    Color(0xFF4F46E5), // Indigo
    Color(0xFFD97706), // Gold
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _bankController;
  late final TextEditingController _limitController;
  late final TextEditingController _digitsController;
  late final TextEditingController _closingController;
  late final TextEditingController _dueController;
  late String _brand;
  late Color _color;
  late String _linkedAccountId;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _bankController = TextEditingController(text: e?.bankName ?? '');
    _limitController = TextEditingController(
      text: e != null
          ? e.creditLimit.toStringAsFixed(2).replaceAll('.', ',')
          : '5000,00',
    );
    _digitsController = TextEditingController(text: e?.lastFourDigits ?? '');
    _closingController =
        TextEditingController(text: '${e?.closingDay ?? 25}');
    _dueController = TextEditingController(text: '${e?.dueDay ?? 5}');
    _brand = e?.brand ?? 'Mastercard';
    _color = e?.color ?? _cardColors.first;
    _linkedAccountId = e?.linkedAccountId ??
        (widget.store.accounts.isNotEmpty
            ? widget.store.accounts.first.id
            : 'acc_inter');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bankController.dispose();
    _limitController.dispose();
    _digitsController.dispose();
    _closingController.dispose();
    _dueController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final limit = LotusFormatters.parseAmount(_limitController.text);
    final closing =
        (int.tryParse(_closingController.text.trim()) ?? 25).clamp(1, 28);
    final due = (int.tryParse(_dueController.text.trim()) ?? 5).clamp(1, 28);
    final digits = _digitsController.text.replaceAll(RegExp(r'\D'), '');
    final last4 =
        digits.length > 4 ? digits.substring(digits.length - 4) : digits;

    final existing = widget.existing;
    final card = (existing ??
            LotusCreditCard(
              id: 'card_${DateTime.now().microsecondsSinceEpoch}',
              name: name,
              bankName: _bankController.text.trim().isEmpty
                  ? name
                  : _bankController.text.trim(),
              color: _color,
              creditLimit: limit > 0 ? limit : 3000,
              closingDay: closing,
              dueDay: due,
            ))
        .copyWith(
      name: name,
      bankName: _bankController.text.trim().isEmpty
          ? name
          : _bankController.text.trim(),
      color: _color,
      creditLimit: limit > 0 ? limit : 3000,
      closingDay: closing,
      dueDay: due,
      lastFourDigits: last4,
      brand: _brand,
      linkedAccountId: _linkedAccountId,
    );

    await widget.store.saveCreditCard(card);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    await widget.store.deleteCreditCard(existing.id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final accounts = widget.store.accounts;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(
            top: BorderSide(color: p.border),
            left: BorderSide(color: p.border),
            right: BorderSide(color: p.border),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      _isEditing ? 'Editar cartão' : 'Novo cartão de crédito',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_isEditing)
                      IconButton(
                        onPressed: _delete,
                        icon: Icon(Icons.delete_outline_rounded,
                            color: p.expense),
                        tooltip: 'Excluir cartão',
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: p.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Nome do cartão',
                    hintText: 'Ex.: Nubank Ultravioleta, Inter Black...',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _bankController,
                        textCapitalization: TextCapitalization.words,
                        style: TextStyle(color: p.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Banco',
                          hintText: 'Ex.: Nubank',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _digitsController,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        style: TextStyle(color: p.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Final',
                          hintText: '4821',
                          counterText: '',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _limitController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontFeatures: LotusColors.tabularFigures,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Limite total (R\$)',
                    prefixText: 'R\$ ',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _closingController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: p.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Dia fechamento',
                          hintText: '25',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _dueController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: p.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Dia vencimento',
                          hintText: '5',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Bandeira',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _brands.map((b) {
                    final selected = _brand == b;
                    return ChoiceChip(
                      label: Text(b),
                      selected: selected,
                      selectedColor: p.accent.withValues(alpha: 0.2),
                      backgroundColor: p.surfaceElevated,
                      labelStyle: TextStyle(
                        color: selected ? p.accent : p.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide(color: selected ? p.accent : p.border),
                      onSelected: (_) => setState(() => _brand = b),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text(
                  'Cor do cartão',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _cardColors.map((c) {
                    final selected = _color.toARGB32() == c.toARGB32();
                    return GestureDetector(
                      onTap: () => setState(() => _color = c),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? Colors.white : Colors.transparent,
                            width: 2.5,
                          ),
                          boxShadow: selected
                              ? <BoxShadow>[
                                  BoxShadow(
                                    color: c.withValues(alpha: 0.5),
                                    blurRadius: 8,
                                  ),
                                ]
                              : null,
                        ),
                        child: selected
                            ? const Icon(Icons.check_rounded,
                                size: 16, color: Colors.white)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                if (accounts.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 14),
                  Text(
                    'Conta padrão para pagar a fatura',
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
                      final selected = _linkedAccountId == acc.id;
                      return ChoiceChip(
                        avatar: Text(acc.icon,
                            style: const TextStyle(fontSize: 13)),
                        label: Text(acc.name),
                        selected: selected,
                        selectedColor: p.primary.withValues(alpha: 0.2),
                        backgroundColor: p.surfaceElevated,
                        labelStyle: TextStyle(
                          color: selected ? p.primary : p.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        side: BorderSide(
                          color: selected ? p.primary : p.border,
                        ),
                        onSelected: (_) =>
                            setState(() => _linkedAccountId = acc.id),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: p.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      _isEditing ? 'Salvar cartão' : 'Adicionar cartão',
                      style: const TextStyle(
                        fontSize: 14.5,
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
