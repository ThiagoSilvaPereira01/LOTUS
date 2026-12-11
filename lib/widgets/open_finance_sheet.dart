import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/pluggy_connect_page.dart';
import '../services/pluggy_open_finance_service.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

/// Lotus 2.2 Multi-Bank Open Finance Hub:
/// - Manage all connected banks individually (status, reconnect, disconnect).
/// - 1-Tap "+ Conectar novo banco" always available for true multi-bank setup.
/// - Guided MeuPluggy free-tier multi-bank flow + instant resync.
/// - Expandable copyable Diagnostics panel for cent-by-cent verification.
/// - Collapsible local Pluggy credentials fallback.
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
  List<PluggyItemInfo> _connectedItems = <PluggyItemInfo>[];
  Map<String, dynamic> _diagnostics = <String, dynamic>{};
  List<String> _lastWarnings = <String>[];
  DateTime? _lastSyncedAt;

  bool _obscureSecret = true;
  bool _showDiagnostics = false;
  bool _showAdvanced = false;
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
    _connectedItems = _service.loadCachedItems();
    _diagnostics = _service.loadLastDiagnostics();

    // If cache is empty but store already has Open Finance accounts/cards,
    // synthesize item summaries so the user immediately sees connected banks.
    if (_connectedItems.isEmpty && widget.store.hasOpenFinanceAccounts) {
      _connectedItems = _inferItemsFromStore();
    }
  }

  List<PluggyItemInfo> _inferItemsFromStore() {
    final byItem = <String, List<String>>{};
    final accCounts = <String, int>{};
    final cardCounts = <String, int>{};

    for (final acc in widget.store.accounts) {
      final itemId = acc.externalItemId;
      if (itemId == null || itemId.isEmpty) continue;
      accCounts[itemId] = (accCounts[itemId] ?? 0) + 1;
      byItem
          .putIfAbsent(itemId, () => <String>[])
          .add(acc.institution ?? acc.name);
    }
    for (final card in widget.store.creditCards) {
      final itemId = card.externalItemId;
      if (itemId == null || itemId.isEmpty) continue;
      cardCounts[itemId] = (cardCounts[itemId] ?? 0) + 1;
      byItem.putIfAbsent(itemId, () => <String>[]).add(card.bankName);
    }

    return byItem.entries.map((e) {
      final names = e.value.toSet().join(', ');
      return PluggyItemInfo(
        id: e.key,
        institutionName: names.isNotEmpty ? names : 'Banco Open Finance',
        status: 'UPDATED',
        accountCount: accCounts[e.key] ?? 0,
        cardCount: cardCounts[e.key] ?? 0,
        lastUpdatedAt: _lastSyncedAt,
      );
    }).toList();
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

  /// Primary 1-tap flow: Connect a new bank (or reconnect an existing [itemId])
  Future<void> _connectBankOneTap({
    String? reconnectItemId,
    String? bankLabel,
  }) async {
    setState(() {
      _isBusy = true;
      _statusMessage = reconnectItemId != null
          ? 'Preparando reconexão segura de ${bankLabel ?? 'banco'}...'
          : 'Gerando Connect Token seguro...';
      _statusIsError = false;
    });

    try {
      final connectToken = await _service.createConnectTokenViaBackend(
        itemId: reconnectItemId,
        oauthRedirectUri: 'lotus://open-finance-callback',
      );
      if (!mounted) return;
      setState(() => _isBusy = false);

      final resultToken = await PluggyConnectPage.open(
        context,
        connectToken: connectToken,
        title: reconnectItemId != null
            ? 'Reconectar ${bankLabel ?? 'banco'}'
            : 'Conectar novo banco',
      );
      if (!mounted) return;

      if (resultToken == null || resultToken.isEmpty) {
        setState(() {
          _statusMessage = 'Conexão cancelada.';
          _statusIsError = false;
        });
        return;
      }

      final newItemId = resultToken == PluggyConnectPage.syncFallbackSentinel
          ? reconnectItemId
          : resultToken;

      setState(() {
        _isBusy = true;
        _statusMessage =
            'Banco autorizado! Sincronizando contas, faturas oficiais e saldos...';
        _statusIsError = false;
      });

      final result = await widget.store.syncWithPluggyBackend(
        _service,
        newItemId: newItemId,
      );
      final updated = _service.loadConfig();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _lastSyncedAt = updated.lastSyncedAt;
        _connectedItems = result.items.isNotEmpty
            ? result.items
            : _service.loadCachedItems();
        _diagnostics = result.diagnostics;
        _lastWarnings = result.warnings;
        _statusMessage =
            'Conectado! ${result.accountsSynced} conta(s), ${result.cardsSynced} cartão(ões) e ${result.transactionsImported} lançamento(s) sincronizado(s).';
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

  Future<void> _syncFromBackend() async {
    setState(() {
      _isBusy = true;
      _statusMessage =
          'Sincronizando todos os bancos, faturas oficiais e saldos...';
      _statusIsError = false;
    });

    try {
      final result = await widget.store.syncWithPluggyBackend(_service);
      final updated = _service.loadConfig();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _lastSyncedAt = updated.lastSyncedAt;
        _connectedItems = result.items;
        _diagnostics = result.diagnostics;
        _lastWarnings = result.warnings;
        _statusMessage = result.accountsSynced == 0 && result.cardsSynced == 0
            ? 'Nenhum banco conectado ainda. Toque em "+ Conectar novo banco" acima.'
            : 'Sincronizado! ${result.accountsSynced} conta(s), ${result.cardsSynced} cartão(ões) e ${result.transactionsImported} novo(s) lançamento(s).';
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

  Future<void> _disconnectItem(PluggyItemInfo item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Desconectar ${item.institutionName}?'),
        content: const Text(
          'A conexão Open Finance e os lançamentos sincronizados deste banco serão removidos. Seus lançamentos manuais serão preservados.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: ctx.lotus.expense,
              foregroundColor: Colors.white,
            ),
            child: const Text('Desconectar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isBusy = true;
      _statusMessage = 'Desconectando ${item.institutionName}...';
      _statusIsError = false;
    });
    try {
      await widget.store.disconnectOpenFinanceItem(_service, item.id);
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _connectedItems = _service.loadCachedItems();
        _statusMessage = '${item.institutionName} desconectado com sucesso.';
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

  Future<void> _cleanAndResyncFromBackend() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Limpar e resincronizar do zero?'),
        content: const Text(
          'Isso limpa os lançamentos atuais e baixa novamente todas as contas, faturas oficiais e transações reais dos bancos conectados (últimos 180 dias).',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Limpar e resincronizar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isBusy = true;
      _statusMessage = 'Limpando lançamentos antigos e resincronizando...';
      _statusIsError = false;
    });
    try {
      await widget.store.clearAllTransactions();
      final result = await widget.store.syncWithPluggyBackend(_service);
      final updated = _service.loadConfig();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _lastSyncedAt = updated.lastSyncedAt;
        _connectedItems = result.items;
        _diagnostics = result.diagnostics;
        _lastWarnings = result.warnings;
        _statusMessage =
            'Extrato limpo e sincronizado! ${result.accountsSynced} conta(s), ${result.cardsSynced} cartão(ões) e ${result.transactionsImported} lançamento(s) reais.';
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

  Future<void> _copyDiagnostics() async {
    final report = <String, dynamic>{
      'syncedAt': _lastSyncedAt?.toIso8601String(),
      'connectedItems': _connectedItems.map((i) => i.toMap()).toList(),
      'accounts': widget.store.accounts
          .where((a) => a.isOpenFinanceLinked)
          .map(
            (a) => <String, dynamic>{
              'name': a.name,
              'institution': a.institution,
              'type': a.accountType,
              'externalBalance': a.externalBalance,
              'linkedInvestmentBalance': a.linkedInvestmentBalance,
            },
          )
          .toList(),
      'creditCards': widget.store.creditCards
          .where((c) => c.isOpenFinanceLinked)
          .map(
            (c) => <String, dynamic>{
              'name': c.name,
              'bankName': c.bankName,
              'creditLimit': c.creditLimit,
              'usedLimit': widget.store.usedLimitForCard(c.id),
              'closingDay': c.closingDay,
              'dueDay': c.dueDay,
              'officialBillsCount': c.officialBills.length,
              'officialBills': c.officialBills.map(
                (k, b) => MapEntry<String, dynamic>(k, <String, dynamic>{
                  'totalAmount': b.totalAmount,
                  'dueDate': b.dueDate.toIso8601String(),
                  'isPaid': b.isPaid,
                }),
              ),
            },
          )
          .toList(),
      'backendDiagnostics': _diagnostics,
      'warnings': _lastWarnings,
    };
    await Clipboard.setData(
      ClipboardData(text: const JsonEncoder.withIndent('  ').convert(report)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Diagnóstico Open Finance copiado!')),
    );
  }

  // --- Advanced Local Keys Fallback ---

  Future<void> _saveLocalConfig() async {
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

  Future<void> _syncLocalDirect() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      await _saveLocalConfig();
      final result = await widget.store.syncWithPluggy(_service);
      final updated = _service.loadConfig();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _lastSyncedAt = updated.lastSyncedAt;
        _connectedItems = result.items;
        _lastWarnings = result.warnings;
        _statusMessage =
            'Sincronizado! ${result.accountsSynced} conta(s), ${result.cardsSynced} cartão(ões) e ${result.transactionsImported} novo(s) lançamento(s).';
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

  (String, Color) _statusBadge(PluggyItemInfo item, LotusPalette p) {
    if (item.isUpdating) return ('Atualizando', p.accent);
    if (item.needsAttention) return ('Reconectar', p.warning);
    return ('Conectado', p.income);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final hasAnyConnected =
        _connectedItems.isNotEmpty || widget.store.hasOpenFinanceAccounts;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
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
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: p.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.account_balance_rounded,
                          color: p.primary, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Open Finance Multibanco',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Conecte e gerencie Bradesco, Nubank, Inter, Itaú, Mercado Pago e mais',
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
                const SizedBox(height: 16),

                // Primary Multi-Bank Action Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _isBusy ? null : () => _connectBankOneTap(),
                          icon: _isBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.add_circle_outline_rounded,
                                  size: 20),
                          label: Text(
                            _isBusy
                                ? 'Processando...'
                                : hasAnyConnected
                                    ? 'Conectar novo banco'
                                    : 'Conectar primeiro banco',
                            style: const TextStyle(
                              fontSize: 14.5,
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
                      if (hasAnyConnected) ...<Widget>[
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: _isBusy ? null : _syncFromBackend,
                            icon: Icon(Icons.sync_rounded,
                                size: 18, color: p.primary),
                            label: Text(
                              'Sincronizar todos os bancos',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: p.primary),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      // Guided MeuPluggy Free-Tier Multi-Bank Box
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(Icons.hub_outlined,
                                    size: 16, color: p.accent),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Usando plano grátis (Meu Pluggy)?',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '1. Adicione seus outros bancos (Nubank, Inter, Mercado Pago, Itaú...) em meu.pluggy.ai.\n2. Volte aqui e toque em "Sincronizar todos os bancos".',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: <Widget>[
                                OutlinedButton.icon(
                                  onPressed: _isBusy
                                      ? null
                                      : () => _openUrl('https://meu.pluggy.ai'),
                                  icon: Icon(Icons.open_in_new_rounded,
                                      size: 14, color: p.primary),
                                  label: const Text(
                                    'Abrir meu.pluggy.ai',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    minimumSize: const Size(0, 32),
                                  ),
                                ),
                                if (hasAnyConnected)
                                  TextButton.icon(
                                    onPressed: _isBusy
                                        ? null
                                        : _cleanAndResyncFromBackend,
                                    icon: Icon(
                                      Icons.cleaning_services_outlined,
                                      size: 14,
                                      color: p.textSecondary,
                                    ),
                                    label: Text(
                                      'Limpar e resincronizar',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 6),
                                      minimumSize: const Size(0, 32),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Connected Banks List (Per-Bank Management)
                if (_connectedItems.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 16),
                  Text(
                    'Bancos conectados (${_connectedItems.length})',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._connectedItems.map((item) {
                    final (badgeLabel, badgeColor) = _statusBadge(item, p);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: badgeColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Flexible(
                                      child: Text(
                                        item.institutionName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        badgeLabel,
                                        style: TextStyle(
                                          color: badgeColor,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${item.accountCount} conta(s) · ${item.cardCount} cartão(ões)${item.connectorName != null && item.connectorName != item.institutionName ? ' · via ${item.connectorName}' : ''}',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Reconectar este banco',
                            onPressed: _isBusy
                                ? null
                                : () => _connectBankOneTap(
                                      reconnectItemId: item.id,
                                      bankLabel: item.institutionName,
                                    ),
                            icon: Icon(Icons.refresh_rounded,
                                size: 19, color: p.primary),
                            constraints: const BoxConstraints(
                                minWidth: 34, minHeight: 34),
                            padding: EdgeInsets.zero,
                          ),
                          IconButton(
                            tooltip: 'Desconectar este banco',
                            onPressed:
                                _isBusy ? null : () => _disconnectItem(item),
                            icon: Icon(Icons.delete_outline_rounded,
                                size: 19, color: p.textMuted),
                            constraints: const BoxConstraints(
                                minWidth: 34, minHeight: 34),
                            padding: EdgeInsets.zero,
                          ),
                        ],
                      ),
                    );
                  }),
                ],

                if (_lastSyncedAt != null) ...<Widget>[
                  const SizedBox(height: 6),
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

                const SizedBox(height: 10),

                // Collapsible Diagnostics Panel
                InkWell(
                  onTap: () =>
                      setState(() => _showDiagnostics = !_showDiagnostics),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(Icons.analytics_outlined,
                                size: 16, color: p.textSecondary),
                            const SizedBox(width: 6),
                            Text(
                              'Diagnóstico da sincronização',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        Icon(
                          _showDiagnostics
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          color: p.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),

                if (_showDiagnostics) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _diagnostics.isEmpty
                              ? 'Toque em "Sincronizar todos os bancos" para gerar o diagnóstico detalhado.'
                              : 'Itens: ${_diagnostics['itemsCount'] ?? _connectedItems.length} · Contas: ${_diagnostics['accountsCount'] ?? '-'} · Faturas oficiais: ${_diagnostics['billsCount'] ?? '-'}\n'
                                'Lançamentos: ${_diagnostics['txCount'] ?? '-'} · Limpos no servidor: ${_diagnostics['prunedFirestoreTx'] ?? 0}\n'
                                'Janela: ${_diagnostics['daysBack'] ?? 180} dias · Investimentos: ${_diagnostics['investmentsCount'] ?? 0}',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 11.5,
                            height: 1.45,
                          ),
                        ),
                        if (_lastWarnings.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 6),
                          Text(
                            'Avisos: ${_lastWarnings.join(' | ')}',
                            style: TextStyle(color: p.warning, fontSize: 11),
                          ),
                        ],
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _copyDiagnostics,
                          icon: const Icon(Icons.copy_rounded, size: 14),
                          label: const Text('Copiar diagnóstico completo',
                              style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            minimumSize: const Size(0, 32),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Collapsible Advanced / Manual Meu Pluggy Keys
                InkWell(
                  onTap: () => setState(() => _showAdvanced = !_showAdvanced),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          'Modo avançado (chaves locais Meu Pluggy)',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Icon(
                          _showAdvanced
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          color: p.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),

                if (_showAdvanced) ...<Widget>[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => _openUrl('https://meu.pluggy.ai'),
                        icon: const Icon(Icons.open_in_new_rounded, size: 14),
                        label: const Text('Meu Pluggy'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _openUrl('https://dashboard.pluggy.ai'),
                        icon: const Icon(Icons.key_rounded, size: 14),
                        label: const Text('Dashboard Pluggy'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _clientIdCtrl,
                    style: TextStyle(color: p.textPrimary, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Pluggy Client ID',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _clientSecretCtrl,
                    obscureText: _obscureSecret,
                    style: TextStyle(color: p.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Pluggy Client Secret',
                      isDense: true,
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _obscureSecret = !_obscureSecret),
                        icon: Icon(
                          _obscureSecret
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                          color: p.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _newItemCtrl,
                          style: TextStyle(color: p.textPrimary, fontSize: 13),
                          decoration: const InputDecoration(
                            hintText: 'Item ID do banco',
                            isDense: true,
                          ),
                          onSubmitted: (_) => _addItemId(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _addItemId,
                        style: FilledButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: Colors.white,
                        ),
                        child: const Icon(Icons.add_rounded, size: 18),
                      ),
                    ],
                  ),
                  if (_itemIds.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _itemIds.map((id) {
                        final shortId = id.length > 14
                            ? '${id.substring(0, 8)}…${id.substring(id.length - 4)}'
                            : id;
                        return InputChip(
                          label: Text(shortId,
                              style: const TextStyle(fontSize: 11.5)),
                          onDeleted: () => setState(() => _itemIds.remove(id)),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      onPressed: _isBusy ? null : _syncLocalDirect,
                      child: const Text('Sincronizar direto com chaves locais'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
