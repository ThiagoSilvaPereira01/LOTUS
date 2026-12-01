import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/lotus_category.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/bank_statement_parser.dart';
import '../utils/lotus_formatters.dart';

/// Minimalist Bottom Sheet to import .OFX / .CSV statements from
/// Banco Inter, Bradesco, Mercado Pago, or any standard Brazilian bank.
class ImportStatementSheet extends StatefulWidget {
  const ImportStatementSheet({
    super.key,
    required this.store,
  });

  final LotusStore store;

  static Future<void> show(BuildContext context, LotusStore store) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ImportStatementSheet(store: store),
    );
  }

  @override
  State<ImportStatementSheet> createState() => _ImportStatementSheetState();
}

class _ImportStatementSheetState extends State<ImportStatementSheet> {
  BankParseResult? _result;
  String? _fileName;
  String _selectedAccountId = 'acc_inter';
  String? _errorMessage;
  bool _isLoading = false;
  bool _isImporting = false;

  Future<void> _pickStatement() async {
    setState(() {
      _errorMessage = null;
      _isLoading = true;
    });

    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Selecionar extrato (.OFX ou .CSV)',
        type: FileType.custom,
        allowedExtensions: <String>['ofx', 'csv'],
      );
      if (picked == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final bytes = await picked.readAsBytes();
      final text = BankStatementParser.decodeBytes(bytes);
      final parsed = BankStatementParser.parse(
        filename: picked.name,
        content: text,
        categories: widget.store.categories,
        existingTransactions: widget.store.transactions,
      );

      if (!mounted) return;
      if (parsed.items.isEmpty) {
        setState(() {
          _isLoading = false;
          _result = null;
          _errorMessage =
              'Não encontramos lançamentos válidos em "${picked.name}". Verifique se é um extrato .OFX ou .CSV do banco.';
        });
        return;
      }

      setState(() {
        _fileName = picked.name;
        _result = parsed;
        _selectedAccountId = parsed.detectedAccountId;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Erro ao ler arquivo: $e';
      });
    }
  }

  Future<void> _pickCategoryForItem(ParsedBankTransaction item) async {
    final options = widget.store.categoriesByType(item.type);
    if (options.isEmpty) return;

    final chosen = await showModalBottomSheet<LotusCategory>(
      context: context,
      backgroundColor: LotusColors.secondaryBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Categoria para "${item.description}"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: LotusColors.primaryText,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: options.map((cat) {
                  final active = cat.id == item.suggestedCategory.id;
                  return ChoiceChip(
                    label: Text('${cat.icon} ${cat.name}'),
                    selected: active,
                    showCheckmark: false,
                    selectedColor: LotusColors.primary,
                    backgroundColor: LotusColors.primaryBackground,
                    side: BorderSide(
                      color: active ? LotusColors.primary : LotusColors.border,
                    ),
                    labelStyle: TextStyle(
                      color: active
                          ? LotusColors.primaryText
                          : LotusColors.secondaryText,
                      fontSize: 12.5,
                    ),
                    onSelected: (_) => Navigator.of(sheetCtx).pop(cat),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );

    if (chosen != null && mounted) {
      setState(() => item.suggestedCategory = chosen);
    }
  }

  Future<void> _confirmImport() async {
    final result = _result;
    if (result == null) return;

    setState(() => _isImporting = true);
    final imported = await widget.store.importParsedTransactions(
      result.items,
      accountId: _selectedAccountId,
    );
    if (!mounted) return;

    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        backgroundColor: LotusColors.secondary,
        content: Text(
          '$imported lançamento(s) importado(s) para o Lotus!',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final selectedCount =
        result?.items.where((i) => i.selected).length ?? 0;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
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
        child: Padding(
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
              const Text(
                'Importar extrato bancário',
                style: TextStyle(
                  color: LotusColors.primaryText,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Compatível com Inter (.OFX / .CSV), Bradesco (.OFX / .CSV) e Mercado Pago (.CSV).',
                style: TextStyle(
                  color: LotusColors.secondaryText,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 16),

              if (result == null) ...<Widget>[
                // File picker drop area
                InkWell(
                  onTap: _isLoading ? null : _pickStatement,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 28,
                    ),
                    decoration: BoxDecoration(
                      color: LotusColors.primaryBackground,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: LotusColors.border),
                    ),
                    child: Column(
                      children: <Widget>[
                        if (_isLoading)
                          const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: LotusColors.primary,
                            ),
                          )
                        else
                          const Icon(
                            Icons.upload_file_rounded,
                            size: 32,
                            color: LotusColors.primary,
                          ),
                        const SizedBox(height: 12),
                        Text(
                          _isLoading
                              ? 'Lendo extrato...'
                              : 'Escolher arquivo .OFX ou .CSV',
                          style: const TextStyle(
                            color: LotusColors.primaryText,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Processado 100% no seu dispositivo • Sem senha bancária',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: LotusColors.mutedText,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_errorMessage != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: LotusColors.primary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                const _BankTipCard(),
              ] else ...<Widget>[
                // Parsed summary bar
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: LotusColors.primaryBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: LotusColors.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              result.sourceLabel,
                              style: const TextStyle(
                                color: LotusColors.primaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${_fileName ?? ''} · ${result.newCount} novo(s)'
                              '${result.duplicateCount > 0 ? ' · ${result.duplicateCount} duplicado(s)' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: LotusColors.mutedText,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _pickStatement,
                        style: TextButton.styleFrom(
                          foregroundColor: LotusColors.secondaryText,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 30),
                        ),
                        child: const Text(
                          'Trocar',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Destination Bank / Account selector
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      const Text(
                        'Conta: ',
                        style: TextStyle(
                          color: LotusColors.mutedText,
                          fontSize: 12,
                        ),
                      ),
                      ...widget.store.accounts.map((acc) {
                        final active = _selectedAccountId == acc.id;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text(acc.name),
                            selected: active,
                            showCheckmark: false,
                            selectedColor: LotusColors.elevatedBackground,
                            backgroundColor: LotusColors.primaryBackground,
                            side: BorderSide(
                              color: active ? acc.color : LotusColors.border,
                            ),
                            labelStyle: TextStyle(
                              color: active
                                  ? LotusColors.primaryText
                                  : LotusColors.secondaryText,
                              fontSize: 11.5,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400,
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedAccountId = acc.id),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Preview items list
                Flexible(
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: LotusColors.primaryBackground,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: LotusColors.border),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: result.items.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        thickness: 0.6,
                        color: LotusColors.border,
                      ),
                      itemBuilder: (_, index) {
                        final item = result.items[index];
                        final amountColor = item.type == 'receita'
                            ? LotusColors.secondary
                            : LotusColors.primaryText;

                        return InkWell(
                          onTap: () =>
                              setState(() => item.selected = !item.selected),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            child: Row(
                              children: <Widget>[
                                Checkbox(
                                  value: item.selected,
                                  activeColor: LotusColors.primary,
                                  side: const BorderSide(
                                    color: LotusColors.mutedText,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (v) => setState(
                                    () => item.selected = v ?? false,
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Flexible(
                                            child: Text(
                                              item.description,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: item.selected
                                                    ? LotusColors.primaryText
                                                    : LotusColors.mutedText,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                          if (item.isDuplicate) ...<Widget>[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 5,
                                                vertical: 1,
                                              ),
                                              decoration: BoxDecoration(
                                                color: LotusColors.warning
                                                    .withValues(alpha: 0.16),
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                              child: const Text(
                                                'Já importado',
                                                style: TextStyle(
                                                  color: LotusColors.warning,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: <Widget>[
                                          GestureDetector(
                                            onTap: () =>
                                                _pickCategoryForItem(item),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: LotusColors
                                                    .secondaryBackground,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: LotusColors.border,
                                                ),
                                              ),
                                              child: Text(
                                                '${item.suggestedCategory.icon} ${item.suggestedCategory.name}',
                                                style: const TextStyle(
                                                  color:
                                                      LotusColors.secondaryText,
                                                  fontSize: 10.5,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${LotusFormatters.formatShortDate(item.date)} · ${item.paymentMethod}',
                                            style: const TextStyle(
                                              color: LotusColors.mutedText,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  LotusFormatters.formatCurrency(
                                    item.type == 'receita'
                                        ? item.amount
                                        : -item.amount,
                                    showPlus: item.type == 'receita',
                                  ),
                                  style: TextStyle(
                                    color: item.selected
                                        ? amountColor
                                        : LotusColors.mutedText,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: LotusColors.tabularFigures,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: selectedCount == 0 || _isImporting
                        ? null
                        : _confirmImport,
                    style: FilledButton.styleFrom(
                      backgroundColor: LotusColors.primary,
                      foregroundColor: LotusColors.primaryText,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      selectedCount == 0
                          ? 'Selecione ao menos 1 lançamento'
                          : 'Importar $selectedCount lançamento(s)',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BankTipCard extends StatelessWidget {
  const _BankTipCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: LotusColors.primaryBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LotusColors.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Onde baixar o extrato nos seus bancos:',
            style: TextStyle(
              color: LotusColors.secondaryText,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 6),
          Text(
            '• Inter: Extrato → Exportar → OFX ou CSV\n'
            '• Bradesco: Internet Banking → Saldos e Extratos → Salvar OFX/CSV\n'
            '• Mercado Pago: Atividade → Relatórios → Exportar CSV',
            style: TextStyle(
              color: LotusColors.mutedText,
              fontSize: 11.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
