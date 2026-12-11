import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/pluggy_open_finance_service.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

/// Guided Open Finance Brasil setup & sync sheet using Meu Pluggy (free for personal use).
class OpenFinanceSheet extends StatefulWidget {
  const OpenFinanceSheet({
    super.key,
    required this.store,
  });

  final LotusStore store;

  static Future<void> show(BuildContext context, LotusStore store) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OpenFinanceSheet(store: store),
    );
  }

  @override
  State<OpenFinanceSheet> createState() => _OpenFinanceSheetState();
}

class _OpenFinanceSheetState extends State<OpenFinanceSheet> {
  late final PluggyOpenFinanceService _service;
  late final TextEditingController _clientIdCtrl;
  late final TextEditingController _clientSecretCtrl;
  final TextEditingController _newItemCtrl = TextEditingController();

  List<String> _itemIds = <String>[];
  DateTime? _lastSyncedAt;
  bool _obscureSecret = true;
  bool _isBusy = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _service = PluggyOpenFinanceService(prefs: widget.store.prefs);
    final cfg = _service.loadConfig();
    _clientIdCtrl = TextEditingController(text: cfg.clientId);
    _clientSecretCtrl = TextEditingController(text: cfg.clientSecret);
    _itemIds = List<String>.from(cfg.itemIds);
    _lastSyncedAt = cfg.lastSyncedAt;
  }

  @override
  void dispose() {
    _clientIdCtrl.dispose();
    _clientSecretCtrl.dispose();
    _newItemCtrl.dispose();
    super.dispose();
  }

  Future<void> _openUrl(String raw) async {
    final uri = Uri.parse(raw);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _saveCurrentConfig() async {
    final pendingItem = _newItemCtrl.text.trim();
    if (pendingItem.isNotEmpty && !_itemIds.contains(pendingItem)) {
      _itemIds.add(pendingItem);
      _newItemCtrl.clear();
    }
    await _service.saveConfig(
      OpenFinanceConfig(
        clientId: _clientIdCtrl.text.trim(),
        clientSecret: _clientSecretCtrl.text.trim(),
        itemIds: _itemIds,
        lastSyncedAt: _lastSyncedAt,
      ),
    );
  }

  void _addItemId() {
    final id = _newItemCtrl.text.trim();
    if (id.isEmpty) return;
    if (!_itemIds.contains(id)) {
      setState(() => _itemIds.add(id));
    }
    _newItemCtrl.clear();
  }

  Future<void> _testConnection() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      await _saveCurrentConfig();
      final apiKey = await _service.authenticate(
        clientId: _clientIdCtrl.text.trim(),
        clientSecret: _clientSecretCtrl.text.trim(),
      );
      final discovered = await _service.fetchItems(apiKey);
      if (discovered.isNotEmpty) {
        for (final item in discovered) {
          if (!_itemIds.contains(item.id)) {
            _itemIds.add(item.id);
          }
        }
        await _saveCurrentConfig();
      }
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _statusMessage = discovered.isNotEmpty
            ? 'Credenciais válidas! ${discovered.length} banco(s) encontrado(s) automaticamente: ${discovered.map((i) => i.institutionName).join(', ')}.'
            : 'Credenciais válidas! Agora conecte seu banco em meu.pluggy.ai ou cole o Item ID abaixo.';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _statusMessage = e.toString().replaceFirst('Exception: ', '');
        _statusIsError = true;
      });
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      await _saveCurrentConfig();
      final result = await widget.store.syncWithPluggy(_service);
      final updated = _service.loadConfig();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _lastSyncedAt = updated.lastSyncedAt;
        _statusMessage =
            'Sincronizado! ${result.accountsSynced} conta(s), ${result.cardsSynced} cartão(ões) e ${result.transactionsImported} novo(s) lançamento(s) (${result.skippedDuplicates} duplicado(s) ignorado(s)).';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _statusMessage = e.toString().replaceFirst('Exception: ', '');
        _statusIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
        ),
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
                  children: <Widget>[
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: p.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.account_balance_rounded,
                          color: p.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Open Finance Brasil',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Gratuito para uso pessoal via Meu Pluggy',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Guided 3-step banner
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Como conectar de graça (3 passos):',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '1. Crie sua conta gratuita em meu.pluggy.ai e autorize seus bancos pelo Open Finance.\n'
                        '2. Cole seu Client ID e Client Secret abaixo e toque em "Testar chaves" ou "Sincronizar agora" (buscamos seus bancos automaticamente).\n'
                        '3. Opcionalmente, adicione Item IDs manualmente. Suas chaves ficam salvas apenas neste aparelho.',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openUrl('https://meu.pluggy.ai'),
                            icon: const Icon(Icons.open_in_new_rounded,
                                size: 15),
                            label: const Text('Abrir Meu Pluggy'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: p.primary,
                              side: BorderSide(color: p.primary),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openUrl('https://dashboard.pluggy.ai'),
                            icon: const Icon(Icons.key_rounded, size: 15),
                            label: const Text('Dashboard Pluggy'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: p.textPrimary,
                              side: BorderSide(color: p.border),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                TextField(
                  controller: _clientIdCtrl,
                  style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                  decoration: const InputDecoration(
                    labelText: 'Pluggy Client ID',
                    hintText: 'xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _clientSecretCtrl,
                  obscureText: _obscureSecret,
                  style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                  decoration: InputDecoration(
                    labelText: 'Pluggy Client Secret',
                    hintText: 'Cole seu Client Secret',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureSecret = !_obscureSecret),
                      icon: Icon(
                        _obscureSecret
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 19,
                        color: p.textMuted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                Text(
                  'Bancos conectados — Item IDs (opcional, detectado automaticamente)',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _newItemCtrl,
                        style:
                            TextStyle(color: p.textPrimary, fontSize: 13.5),
                        decoration: const InputDecoration(
                          hintText: 'Cole o Item ID do banco',
                          isDense: true,
                        ),
                        onSubmitted: (_) => _addItemId(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 46,
                      child: FilledButton(
                        onPressed: _addItemId,
                        style: FilledButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Icon(Icons.add_rounded, size: 20),
                      ),
                    ),
                  ],
                ),
                if (_itemIds.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _itemIds.map((id) {
                      final shortId = id.length > 14
                          ? '${id.substring(0, 8)}…${id.substring(id.length - 4)}'
                          : id;
                      return InputChip(
                        label: Text(
                          shortId,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor: p.surfaceElevated,
                        side: BorderSide(color: p.border),
                        deleteIconColor: p.textMuted,
                        onDeleted: () {
                          setState(() => _itemIds.remove(id));
                        },
                      );
                    }).toList(),
                  ),
                ],

                if (_lastSyncedAt != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    'Última sincronização: ${LotusFormatters.formatShortDate(_lastSyncedAt!)} às ${_lastSyncedAt!.hour.toString().padLeft(2, '0')}:${_lastSyncedAt!.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(color: p.textMuted, fontSize: 11.5),
                  ),
                ],

                if (_statusMessage != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (_statusIsError ? p.expense : p.income)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (_statusIsError ? p.expense : p.income)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(
                        color: _statusIsError ? p.expense : p.income,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed: _isBusy ? null : _testConnection,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.textPrimary,
                            side: BorderSide(color: p.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Testar chaves',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 46,
                        child: FilledButton.icon(
                          onPressed: _isBusy ? null : _syncNow,
                          icon: _isBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.sync_rounded, size: 18),
                          label: Text(
                            _isBusy
                                ? 'Sincronizando...'
                                : 'Sincronizar agora',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: p.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
