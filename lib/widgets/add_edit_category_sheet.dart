import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/lotus_category.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

class AddEditCategoryBottomSheet extends StatefulWidget {
  const AddEditCategoryBottomSheet({
    super.key,
    required this.store,
    this.existing,
  });

  final LotusStore store;
  final LotusCategory? existing;

  static Future<void> show(
    BuildContext context,
    LotusStore store, {
    LotusCategory? existing,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEditCategoryBottomSheet(
        store: store,
        existing: existing,
      ),
    );
  }

  @override
  State<AddEditCategoryBottomSheet> createState() =>
      _AddEditCategoryBottomSheetState();
}

class _AddEditCategoryBottomSheetState
    extends State<AddEditCategoryBottomSheet> {
  static const List<String> _emojiOptions = <String>[
    '🍔',
    '🏠',
    '🚗',
    '🎮',
    '💊',
    '📱',
    '🛒',
    '🎓',
    '✈️',
    '🐶',
    '💰',
    '💻',
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _limitController;
  late String _selectedType;
  late String _selectedIcon;
  late Color _selectedColor;

  @override
  void initState() {
    super.initState();
    final cat = widget.existing;
    _nameController = TextEditingController(text: cat?.name ?? '');
    _limitController = TextEditingController(
      text: cat != null && cat.monthlyLimit > 0
          ? cat.monthlyLimit.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _selectedType = cat?.type ?? 'despesa';
    _selectedIcon = cat?.icon ?? '🛒';
    _selectedColor = cat?.color ?? LotusColors.primary;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final limit = _selectedType == 'despesa'
        ? LotusFormatters.parseAmount(_limitController.text)
        : 0.0;

    final category = LotusCategory(
      id: widget.existing?.id ??
          'cat_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      icon: _selectedIcon,
      color: _selectedColor,
      monthlyLimit: limit,
      type: _selectedType,
    );

    await widget.store.saveCategory(category);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    if (widget.existing == null) return;
    await widget.store.deleteCategory(widget.existing!.id);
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
                      isEditing ? 'Editar categoria' : 'Nova categoria',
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
                        tooltip: 'Excluir categoria',
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameController,
                  style: const TextStyle(color: LotusColors.primaryText),
                  decoration: const InputDecoration(
                    labelText: 'Nome da categoria',
                    hintText: 'Ex: Educação, Mercado...',
                  ),
                ),
                const SizedBox(height: 12),
                if (_selectedType == 'despesa') ...<Widget>[
                  TextField(
                    controller: _limitController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    style: const TextStyle(color: LotusColors.primaryText),
                    decoration: const InputDecoration(
                      labelText: 'Limite mensal (R\$)',
                      hintText: 'Ex: 800,00 (vazio = sem limite)',
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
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
                  children: _emojiOptions.map((emoji) {
                    final selected = _selectedIcon == emoji;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedIcon = emoji),
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: LotusColors.primaryBackground,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? _selectedColor
                                : LotusColors.border,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Text(emoji, style: const TextStyle(fontSize: 20)),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Cor',
                  style: TextStyle(
                    color: LotusColors.secondaryText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: LotusColors.categoryPalette.map((color) {
                    final selected = _selectedColor.toARGB32() == color.toARGB32();
                    return GestureDetector(
                      onTap: () => setState(() => _selectedColor = color),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? LotusColors.primaryText
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 50,
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: LotusColors.primary,
                      foregroundColor: LotusColors.primaryText,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Salvar categoria',
                      style: TextStyle(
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
