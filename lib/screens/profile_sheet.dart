import 'package:material_ui/material_ui.dart';

import '../services/lotus_biometric_service.dart';
import '../services/lotus_update_service.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../widgets/import_statement_sheet.dart';
import '../widgets/open_finance_sheet.dart';
import '../widgets/recurring_bills_sheet.dart';
import '../widgets/update_dialog.dart';

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({
    super.key,
    required this.store,
    this.themeController,
    this.userEmail,
    this.onSignOut,
    this.onOpenLogin,
    this.embedded = false,
  });

  final LotusStore store;
  final LotusThemeController? themeController;
  final String? userEmail;
  final VoidCallback? onSignOut;
  final VoidCallback? onOpenLogin;
  final bool embedded;

  static Future<void> show(
    BuildContext context,
    LotusStore store, {
    LotusThemeController? themeController,
    String? userEmail,
    VoidCallback? onSignOut,
    VoidCallback? onOpenLogin,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProfileSheet(
        store: store,
        themeController: themeController,
        userEmail: userEmail,
        onSignOut: onSignOut,
        onOpenLogin: onOpenLogin,
      ),
    );
  }

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  late final TextEditingController _nameController;
  late final LotusBiometricService _biometricService;
  String _appVersion = LotusUpdateService.fallbackVersion;
  bool _checkingUpdate = false;
  bool _biometricSupported = false;
  bool _biometricEnabled = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.store.userName);
    _biometricService = LotusBiometricService(prefs: widget.store.prefs);
    _biometricEnabled = _biometricService.isEnabled;
    LotusUpdateService.getCurrentVersion().then((ver) {
      if (mounted) setState(() => _appVersion = ver);
    });
    _biometricService.isSupported().then((supported) {
      if (mounted) setState(() => _biometricSupported = supported);
    });
  }

  Future<void> _toggleBiometric(bool value) async {
    if (!_biometricSupported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bloqueio por biometria disponível no app Android.'),
        ),
      );
      return;
    }

    if (value) {
      final ok = await _biometricService.authenticate(
        reason: 'Confirme sua digital ou rosto para ativar o bloqueio do Lotus',
      );
      if (!ok || !mounted) return;
    }

    await _biometricService.setEnabled(value);
    if (!mounted) return;
    setState(() => _biometricEnabled = value);
  }

  Future<void> _checkUpdates() async {
    setState(() => _checkingUpdate = true);
    final info = await LotusUpdateService.checkForUpdates();
    if (!mounted) return;
    setState(() => _checkingUpdate = false);

    if (info != null && info.hasUpdate) {
      if (!widget.embedded) Navigator.of(context).pop();
      await showLotusUpdateDialog(context, info);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          info == null
              ? 'Versão atual: v$_appVersion (nenhuma release publicada ainda no GitHub).'
              : 'Você já está na versão mais recente (v$_appVersion).',
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final store = widget.store;
    final themeCtrl = widget.themeController;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;

    final content = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.embedded ? 18 : 12,
        20,
        widget.embedded ? 36 : 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (!widget.embedded) ...<Widget>[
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
          ],
          Text(
            widget.embedded ? 'Conta & Ajustes' : 'Ajustes e Preferências',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: widget.embedded ? 24 : 18,
              fontWeight: FontWeight.w800,
              letterSpacing: widget.embedded ? -0.6 : 0,
            ),
          ),
          const SizedBox(height: 14),

                // Theme Switcher (Sistema | Claro | Escuro)
                if (themeCtrl != null) ...<Widget>[
                  Text(
                    'Aparência do app',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  AnimatedBuilder(
                    animation: themeCtrl,
                    builder: (_, _) {
                      return Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          children: <Widget>[
                            _ThemeModeOption(
                              icon: Icons.brightness_auto_rounded,
                              label: 'Sistema',
                              selected: themeCtrl.themeMode == ThemeMode.system,
                              onTap: () =>
                                  themeCtrl.setThemeMode(ThemeMode.system),
                            ),
                            _ThemeModeOption(
                              icon: Icons.light_mode_rounded,
                              label: 'Claro',
                              selected: themeCtrl.themeMode == ThemeMode.light,
                              onTap: () =>
                                  themeCtrl.setThemeMode(ThemeMode.light),
                            ),
                            _ThemeModeOption(
                              icon: Icons.dark_mode_rounded,
                              label: 'Escuro',
                              selected: themeCtrl.themeMode == ThemeMode.dark,
                              onTap: () =>
                                  themeCtrl.setThemeMode(ThemeMode.dark),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                ],

                // Name input
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _nameController,
                        style: TextStyle(color: p.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Seu nome',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () async {
                        await store.setUserName(_nameController.text);
                        if (!context.mounted) return;
                        if (widget.embedded) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Nome atualizado!')),
                          );
                        } else {
                          Navigator.of(context).pop();
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: p.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Salvar'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Open Finance Card
                InkWell(
                  onTap: () {
                    if (!widget.embedded) Navigator.of(context).pop();
                    OpenFinanceSheet.show(context, store);
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: p.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.account_balance_rounded,
                            color: p.primary, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Open Finance Brasil (Meu Pluggy)',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                store.hasOpenFinanceAccounts
                                    ? 'Bancos conectados · Toque para sincronizar agora'
                                    : 'Vincule suas contas e cartões grátis para uso pessoal',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: p.primary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Storage / Account Status
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        store.isCloudSynced
                            ? Icons.cloud_done_rounded
                            : Icons.lock_outline_rounded,
                        color: store.isCloudSynced ? p.income : p.accent,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              store.isCloudSynced
                                  ? 'Firebase Firestore conectado'
                                  : 'Modo Local Privado (ativo)',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              store.isCloudSynced && widget.userEmail != null
                                  ? 'Conta: ${widget.userEmail}'
                                  : 'Dados salvos localmente com total privacidade no aparelho.',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Biometric Lock Switch
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.fingerprint_rounded,
                        color: p.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Bloqueio por biometria',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _biometricSupported
                                  ? 'Pedir digital ou rosto ao abrir o app'
                                  : 'Disponível no app Android instalado',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _biometricEnabled,
                        activeThumbColor: p.primary,
                        onChanged: _toggleBiometric,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Account action
                if (store.isCloudSynced && widget.onSignOut != null) ...<Widget>[
                  OutlinedButton.icon(
                    onPressed: () {
                      if (!widget.embedded) Navigator.of(context).pop();
                      widget.onSignOut!();
                    },
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('Sair da conta'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.expense,
                      side: BorderSide(color: p.expense.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ] else if (!store.isCloudSynced &&
                    widget.onOpenLogin != null) ...<Widget>[
                  OutlinedButton.icon(
                    onPressed: () {
                      if (!widget.embedded) Navigator.of(context).pop();
                      widget.onOpenLogin!();
                    },
                    icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                    label: const Text('Entrar / Sincronizar na nuvem'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.primary,
                      side: BorderSide(color: p.primary.withValues(alpha: 0.45)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // Import bank statement (.OFX / .CSV)
                OutlinedButton.icon(
                  onPressed: () {
                    if (!widget.embedded) Navigator.of(context).pop();
                    ImportStatementSheet.show(context, store);
                  },
                  icon: const Icon(Icons.upload_file_rounded, size: 17),
                  label: const Text('Importar extrato (.OFX / .CSV)'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.textPrimary,
                    side: BorderSide(color: p.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Recurring bills
                OutlinedButton.icon(
                  onPressed: () {
                    final now = DateTime.now();
                    if (!widget.embedded) Navigator.of(context).pop();
                    RecurringBillsSheet.show(
                      context,
                      store,
                      DateTime(now.year, now.month),
                    );
                  },
                  icon: const Icon(Icons.repeat_rounded, size: 17),
                  label: Text(
                    'Gerenciar Contas Fixas (${store.recurringTemplates.length})',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.textPrimary,
                    side: BorderSide(color: p.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Check for updates
                OutlinedButton.icon(
                  onPressed: _checkingUpdate ? null : _checkUpdates,
                  icon: _checkingUpdate
                      ? SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: p.primary,
                          ),
                        )
                      : const Icon(Icons.system_update_rounded, size: 17),
                  label: Text(
                    _checkingUpdate
                        ? 'Verificando atualizações...'
                        : 'Verificar atualizações (v$_appVersion)',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.textSecondary,
                    side: BorderSide(color: p.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Sample / Clear actions
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await store.seedSampleTransactions();
                          if (!context.mounted) return;
                          if (widget.embedded) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Exemplos carregados!'),
                              ),
                            );
                          } else {
                            Navigator.of(context).pop();
                          }
                        },
                        icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                        label: const Text('Exemplos'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.textPrimary,
                          side: BorderSide(color: p.border),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await store.clearAllTransactions();
                          if (!context.mounted) return;
                          if (widget.embedded) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Extrato zerado!'),
                              ),
                            );
                          } else {
                            Navigator.of(context).pop();
                          }
                        },
                        icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                        label: const Text('Zerar extrato'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.expense,
                          side: BorderSide(
                            color: p.expense.withValues(alpha: 0.45),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );

    if (widget.embedded) {
      return content;
    }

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
          child: content,
        ),
      ),
    );
  }
}

class _ThemeModeOption extends StatelessWidget {
  const _ThemeModeOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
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
          decoration: BoxDecoration(
            color: selected ? p.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.white : p.textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : p.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
