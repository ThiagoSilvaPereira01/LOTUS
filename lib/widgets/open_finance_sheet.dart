import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/pluggy_connect_page.dart';
import '../services/pluggy_open_finance_service.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

/// Lotus 2.0 Open Finance Hub:
/// - Primary 1-Tap Flow: Backend generates a temporary Connect Token -> opens
///   official Pluggy Connect Widget in-app -> user picks bank & authorizes ->
///   syncs accounts, cards, and transactions automatically (zero secret keys on device!).
/// - Advanced Fallback: Local Meu Pluggy credentials if Cloud Functions are not deployed yet.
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

  /// Primary 1-tap flow: Connect Token from Firebase Cloud Functions + Pluggy Connect Widget
  Future<void> _connectBankOneTap() async {
    setState(() {
      _isBusy = true;
      _statusMessage = 'Gerando Connect Token seguro...';
      _statusIsError = false;
    });

    try {
      final connectToken = await _service.createConnectTokenViaBackend();
      if (!mounted) return;
      setState(() => _isBusy = false);

      final itemId = await PluggyConnectPage.open(
        context,
        connectToken: connectToken,
      );
      if (!mounted) return;

      if (itemId == null || itemId.isEmpty) {
        setState(() {
          _statusMessage = 'Conexão cancelada.';
          _statusIsError = false;
        });
        return;
      }

      setState(() {
        _isBusy = true;
        _statusMessage = 'Banco autorizado! Sincronizando contas e faturas...';
        _statusIsError = false;
      });

      final result = await widget.store.syncWithPluggyBackend(
        _service,
        newItemId: itemId,
      );
      final updated = _service.loadConfig();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _lastSyncedAt = updated.lastSyncedAt;
        _statusMessage =
            'Conectado! ${result.accountsSynced} conta(s), ${result.cardsSynced} cartão(ões) e ${result.transactionsImported} lançamento(s) importado(s).';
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
      _statusMessage = 'Sincronizando contas conectadas...';
      _statusIsError = false;
    });

    try {
      final result = await widget.store.syncWithPluggyBackend(_service);
      final updated = _service.loadConfig();
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _lastSyncedAt = updated.lastSyncedAt;
        _statusMessage = result.accountsSynced == 0 && result.cardsSynced == 0
            ? 'Nenhum banco conectado ainda. Toque em "Conectar banco agora" acima.'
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

  Future<void> _cleanAndResyncFromBackend() async {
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
                            'Open Finance Brasil',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Conecte Nubank, Inter, Itaú, Bradesco e outros com 1 toque',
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

                // Primary 1-Tap Connect Token Card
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
                      Text(
                        widget.store.hasOpenFinanceAccounts
                            ? 'Open Finance conectado'
                            : 'Conectar seus bancos (grátis)',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        widget.store.hasOpenFinanceAccounts
                            ? 'Toque em Sincronizar para atualizar saldos e faturas. Para incluir Mercado Pago, Nubank, Inter ou outros bancos no plano grátis, adicione-os no Meu Pluggy e depois sincronize aqui.'
                            : 'No plano gratuito, conecte sua conta Meu Pluggy uma única vez. Todos os bancos autorizados em meu.pluggy.ai (Bradesco, Mercado Pago, Nubank, Inter...) entram automaticamente.',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (widget.store.hasOpenFinanceAccounts) ...<Widget>[
                        SizedBox(
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: _isBusy ? null : _syncFromBackend,
                            icon: _isBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.sync_rounded, size: 20),
                            label: Text(
                              _isBusy ? 'Sincronizando...' : 'Sincronizar agora',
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
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: _isBusy
                                ? null
                                : () => _openUrl('https://meu.pluggy.ai'),
                            icon: Icon(Icons.account_balance_rounded,
                                size: 18, color: p.primary),
                            label: Text(
                              'Adicionar outro banco (Meu Pluggy)',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: p.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          children: <Widget>[
                            TextButton.icon(
                              onPressed: _isBusy ? null : _connectBankOneTap,
                              icon: Icon(Icons.link_rounded,
                                  size: 15, color: p.textSecondary),
                              label: Text(
                                'Reconectar Meu Pluggy',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed:
                                  _isBusy ? null : _cleanAndResyncFromBackend,
                              icon: Icon(Icons.cleaning_services_outlined,
                                  size: 15, color: p.textSecondary),
                              label: Text(
                                'Limpar e resincronizar',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else ...<Widget>[
                        SizedBox(
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: _isBusy ? null : _connectBankOneTap,
                            icon: _isBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.add_link_rounded, size: 20),
                            label: Text(
                              _isBusy
                                  ? 'Conectando...'
                                  : 'Conectar conta Meu Pluggy',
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
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: _isBusy
                                ? null
                                : () => _openUrl('https://meu.pluggy.ai'),
                            icon: Icon(Icons.open_in_new_rounded,
                                size: 17, color: p.primary),
                            label: Text(
                              'Adicionar bancos em meu.pluggy.ai',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: p.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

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

                const SizedBox(height: 14),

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
