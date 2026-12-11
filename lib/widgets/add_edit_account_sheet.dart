import 'package:material_ui/material_ui.dart';

import '../models/lotus_account.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

class AddEditAccountSheet extends StatefulWidget {
  const AddEditAccountSheet({
    super.key,
    required this.store,
    this.existing,
  });

  final LotusStore store;
  final LotusAccount? existing;

  static Future<void> show(
    BuildContext context,
    LotusStore store, {
    LotusAccount? existing,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEditAccountSheet(store: store, existing: existing),
    );
  }

  @override
  State<AddEditAccountSheet> createState() => _AddEditAccountSheetState();
}

class _AddEditAccountSheetState extends State<AddEditAccountSheet> {
  static const List<({String name, String icon, Color color})> _presets = [
    (name: 'Nubank', icon: '🟣', color: Color(0xFF820AD1)),
    (name: 'Inter', icon: '🏦', color: Color(0xFFFF7A00)),
    (name: 'Itaú', icon: '🧡', color: Color(0xFFEC7000)),
    (name: 'Bradesco', icon: '🏛️', color: Color(0xFFCC092F)),
    (name: 'Mercado Pago', icon: '💙', color: Color(0xFF009EE3)),
    (name: 'Banco do Brasil', icon: '💛', color: Color(0xFFEAB308)),
    (name: 'Santander', icon: '🔴', color: Color(0xFFEC0000)),
    (name: 'C6 Bank', icon: '⚫', color: Color(0xFF334155)),
    (name: 'BTG Pactual', icon: '🔷', color: Color(0xFF1D4ED8)),
    (name: 'Dinheiro', icon: '💵', color: Color(0xFF10B981)),
  ];

  static const List<({String key, String label})> _types = [
    (key: 'checking', label: 'Conta corrente'),
    (key: 'savings', label: 'Poupança'),
    (key: 'investment', label: 'Investimentos'),
    (key: 'wallet', label: 'Carteira'),
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _balanceController;
  late String _icon;
  late Color _color;
  late String _accountType;
  late bool _includeInTotal;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _balanceController = TextEditingController(
      text: e != null
          ? e.initialBalance.toStringAsFixed(2).replaceAll('.', ',')
          : '0,00',
    );
    _icon = e?.icon ?? '🏦';
    _color = e?.color ?? const Color(0xFF10B981);
    _accountType = e?.accountType ?? 'checking';
    _includeInTotal = e?.includeInTotal ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final initialBal = LotusFormatters.parseAmount(_balanceController.text);
    final existing = widget.existing;
    final account = (existing ??
            LotusAccount(
              id: 'acc_${DateTime.now().microsecondsSinceEpoch}',
              name: name,
              icon: _icon,
              color: _color,
            ))
        .copyWith(
      name: name,
      icon: _icon,
      color: _color,
      initialBalance: initialBal,
      accountType: _accountType,
      institution: name,
      includeInTotal: _includeInTotal,
    );

    await widget.store.saveAccount(account);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final ok = await widget.store.deleteAccount(existing.id);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Você precisa manter pelo menos uma conta ativa.'),
        ),
      );
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;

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
                      _isEditing ? 'Editar conta' : 'Nova conta bancária',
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
                        tooltip: 'Excluir conta',
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Bancos rápidos',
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
                    itemCount: _presets.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final preset = _presets[idx];
                      final selected = _nameController.text == preset.name;
                      return ActionChip(
                        avatar: Text(preset.icon,
                            style: const TextStyle(fontSize: 14)),
                        label: Text(
                          preset.name,
                          style: TextStyle(
                            color: selected ? Colors.white : p.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor:
                            selected ? preset.color : p.surfaceElevated,
                        side: BorderSide(
                          color: selected ? preset.color : p.border,
                        ),
                        onPressed: () {
                          setState(() {
                            _nameController.text = preset.name;
                            _icon = preset.icon;
                            _color = preset.color;
                            if (preset.name == 'Dinheiro') {
                              _accountType = 'wallet';
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: p.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Nome da conta / banco',
                    hintText: 'Ex.: Nubank, Inter, Itaú...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _balanceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontFeatures: LotusColors.tabularFigures,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Saldo inicial (R\$)',
                    prefixText: 'R\$ ',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Tipo de conta',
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
                  children: _types.map((t) {
                    final selected = _accountType == t.key;
                    return ChoiceChip(
                      label: Text(t.label),
                      selected: selected,
                      selectedColor: p.primary.withValues(alpha: 0.2),
                      backgroundColor: p.surfaceElevated,
                      labelStyle: TextStyle(
                        color: selected ? p.primary : p.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide(
                        color: selected ? p.primary : p.border,
                      ),
                      onSelected: (_) => setState(() => _accountType = t.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  value: _includeInTotal,
                  onChanged: (v) => setState(() => _includeInTotal = v),
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: p.primary,
                  title: Text(
                    'Somar no saldo total',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Incluir esta conta no patrimônio principal do Início',
                    style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                  ),
                ),
                const SizedBox(height: 14),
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
                      _isEditing ? 'Salvar alterações' : 'Criar conta',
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
