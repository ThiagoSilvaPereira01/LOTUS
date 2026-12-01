import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/lotus_goal.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

/// Bottom sheet to create or edit a financial Goal (Caixinha).
class AddEditGoalSheet extends StatefulWidget {
  const AddEditGoalSheet({
    super.key,
    required this.store,
    this.existing,
  });

  final LotusStore store;
  final LotusGoal? existing;

  static Future<void> show(
    BuildContext context,
    LotusStore store, {
    LotusGoal? existing,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEditGoalSheet(
        store: store,
        existing: existing,
      ),
    );
  }

  @override
  State<AddEditGoalSheet> createState() => _AddEditGoalSheetState();
}

class _AddEditGoalSheetState extends State<AddEditGoalSheet> {
  static const List<String> _emojis = <String>[
    '🛡️',
    '✈️',
    '💻',
    '🏠',
    '🚗',
    '🎓',
    '💍',
    '📈',
    '🎯',
    '🏖️',
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _targetController;
  late final TextEditingController _currentController;
  late String _icon;
  late Color _color;

  @override
  void initState() {
    super.initState();
    final g = widget.existing;
    _nameController = TextEditingController(text: g?.name ?? '');
    _targetController = TextEditingController(
      text: g != null && g.targetAmount > 0
          ? g.targetAmount.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _currentController = TextEditingController(
      text: g != null && g.currentAmount > 0
          ? g.currentAmount.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _icon = g?.icon ?? '🎯';
    _color = g?.color ?? LotusColors.secondary;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _currentController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final target = LotusFormatters.parseAmount(_targetController.text);
    final current = LotusFormatters.parseAmount(_currentController.text);
    if (name.isEmpty || target <= 0) return;

    final goal = LotusGoal(
      id: widget.existing?.id ??
          'goal_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      icon: _icon,
      color: _color,
      targetAmount: target,
      currentAmount: current,
    );

    await widget.store.saveGoal(goal);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    if (widget.existing == null) return;
    await widget.store.deleteGoal(widget.existing!.id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;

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
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      isEditing ? 'Editar meta' : 'Nova meta (Caixinha)',
                      style: const TextStyle(
                        color: LotusColors.primaryText,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (isEditing)
                      IconButton(
                        onPressed: _delete,
                        icon: const Icon(Icons.delete_outline_rounded),
                        color: LotusColors.primary,
                        tooltip: 'Excluir meta',
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameController,
                  style: const TextStyle(color: LotusColors.primaryText),
                  decoration: const InputDecoration(
                    labelText: 'Nome da meta',
                    hintText: 'Ex: Reserva de Emergência, Viagem...',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _targetController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        style: const TextStyle(color: LotusColors.primaryText),
                        decoration: const InputDecoration(
                          labelText: 'Meta (R\$)',
                          hintText: '10.000,00',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _currentController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        style: const TextStyle(color: LotusColors.primaryText),
                        decoration: const InputDecoration(
                          labelText: 'Já guardado (R\$)',
                          hintText: '0,00',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Ícone',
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
                  children: _emojis.map((emoji) {
                    final selected = _icon == emoji;
                    return GestureDetector(
                      onTap: () => setState(() => _icon = emoji),
                      child: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: LotusColors.primaryBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected ? _color : LotusColors.border,
                            width: selected ? 1.8 : 1,
                          ),
                        ),
                        child: Text(emoji, style: const TextStyle(fontSize: 19)),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  children: LotusColors.categoryPalette.map((c) {
                    final selected = _color.toARGB32() == c.toARGB32();
                    return GestureDetector(
                      onTap: () => setState(() => _color = c),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? LotusColors.primaryText
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: LotusColors.primary,
                      foregroundColor: LotusColors.primaryText,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Salvar meta',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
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

/// Quick 1-tap deposit or withdraw modal for a Goal (Caixinha).
Future<void> showGoalContributeDialog(
  BuildContext context,
  LotusStore store,
  LotusGoal goal,
) async {
  final controller = TextEditingController();
  var isWithdraw = false;

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (ctx, setState) {
        Future<void> apply(double amount) async {
          if (amount <= 0) return;
          final delta = isWithdraw ? -amount : amount;
          await store.contributeToGoal(goal.id, delta);
          if (!ctx.mounted) return;
          Navigator.of(ctx).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              backgroundColor: isWithdraw
                  ? LotusColors.elevatedBackground
                  : LotusColors.secondary,
              content: Text(
                isWithdraw
                    ? 'Resgate de ${LotusFormatters.formatCurrency(amount)} em ${goal.name}.'
                    : 'Aporte de ${LotusFormatters.formatCurrency(amount)} em ${goal.name}!',
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }

        return AlertDialog(
          title: Text(
            '${goal.icon}  ${goal.name}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Aportar / Resgatar switch
              Row(
                children: <Widget>[
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Aportar')),
                      selected: !isWithdraw,
                      showCheckmark: false,
                      selectedColor: LotusColors.secondary,
                      backgroundColor: LotusColors.primaryBackground,
                      side: BorderSide(
                        color: !isWithdraw
                            ? LotusColors.secondary
                            : LotusColors.border,
                      ),
                      labelStyle: TextStyle(
                        color: !isWithdraw
                            ? LotusColors.primaryText
                            : LotusColors.secondaryText,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => setState(() => isWithdraw = false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Resgatar')),
                      selected: isWithdraw,
                      showCheckmark: false,
                      selectedColor: LotusColors.primary,
                      backgroundColor: LotusColors.primaryBackground,
                      side: BorderSide(
                        color: isWithdraw
                            ? LotusColors.primary
                            : LotusColors.border,
                      ),
                      labelStyle: TextStyle(
                        color: isWithdraw
                            ? LotusColors.primaryText
                            : LotusColors.secondaryText,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => setState(() => isWithdraw = true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 1-Tap Preset Amounts
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: const <double>[50, 100, 250, 500].map((val) {
                  return ActionChip(
                    label: Text(
                      '${isWithdraw ? '-' : '+'}R\$ ${val.toInt()}',
                      style: const TextStyle(
                        color: LotusColors.primaryText,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: LotusColors.primaryBackground,
                    side: const BorderSide(color: LotusColors.border),
                    onPressed: () => apply(val),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                style: const TextStyle(color: LotusColors.primaryText),
                decoration: const InputDecoration(
                  labelText: 'Outro valor (R\$)',
                  hintText: 'Ex: 150,00',
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(
                'Cancelar',
                style: TextStyle(color: LotusColors.secondaryText),
              ),
            ),
            FilledButton(
              onPressed: () =>
                  apply(LotusFormatters.parseAmount(controller.text)),
              style: FilledButton.styleFrom(
                backgroundColor:
                    isWithdraw ? LotusColors.primary : LotusColors.secondary,
              ),
              child: Text(isWithdraw ? 'Resgatar' : 'Aportar'),
            ),
          ],
        );
      },
    ),
  );

  controller.dispose();
}
