import 'package:material_ui/material_ui.dart';

import '../services/lotus_biometric_service.dart';
import '../services/lotus_update_service.dart';
import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../widgets/import_statement_sheet.dart';
import '../widgets/recurring_bills_sheet.dart';
import '../widgets/update_dialog.dart';

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({
    super.key,
    required this.store,
    this.userEmail,
    this.onSignOut,
    this.onOpenLogin,
  });

  final LotusStore store;
  final String? userEmail;
  final VoidCallback? onSignOut;
  final VoidCallback? onOpenLogin;

  static Future<void> show(
    BuildContext context,
    LotusStore store, {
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
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, 20),
          content: Text('Bloqueio por biometria disponível no app Android.'),
          duration: Duration(seconds: 2),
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
      Navigator.of(context).pop();
      await showLotusUpdateDialog(context, info);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        content: Text(
          info == null
              ? 'Versão atual: v$_appVersion (nenhuma release publicada ainda no GitHub).'
              : 'Você já está na versão mais recente (v$_appVersion).',
        ),
        duration: const Duration(seconds: 3),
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
    final store = widget.store;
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
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
                  'Ajustes e Privacidade',
                  style: TextStyle(
                    color: LotusColors.primaryText,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _nameController,
                        style: const TextStyle(color: LotusColors.primaryText),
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
                        Navigator.of(context).pop();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: LotusColors.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Salvar'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Storage / Account Status
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: LotusColors.primaryBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: LotusColors.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        store.isCloudSynced
                            ? Icons.cloud_done_rounded
                            : Icons.lock_outline_rounded,
                        color: store.isCloudSynced
                            ? LotusColors.secondary
                            : LotusColors.primary,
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
                              style: const TextStyle(
                                color: LotusColors.primaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              store.isCloudSynced && widget.userEmail != null
                                  ? 'Conta: ${widget.userEmail}'
                                  : 'Sem Open Finance, sem leitura de SMS. Rode "flutterfire configure" para sincronizar na nuvem.',
                              style: const TextStyle(
                                color: LotusColors.secondaryText,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Biometric Lock Switch (Android fingerprint / face)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: LotusColors.primaryBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: LotusColors.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.fingerprint_rounded,
                        color: LotusColors.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'Bloqueio por biometria',
                              style: TextStyle(
                                color: LotusColors.primaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _biometricSupported
                                  ? 'Pedir digital ou rosto ao abrir o app'
                                  : 'Disponível no app Android instalado',
                              style: const TextStyle(
                                color: LotusColors.secondaryText,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _biometricEnabled,
                        activeTrackColor: LotusColors.primary,
                        activeThumbColor: LotusColors.primaryText,
                        inactiveTrackColor: LotusColors.secondaryBackground,
                        onChanged: _toggleBiometric,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Account action (Sign out or Open Login screen)
                if (store.isCloudSynced && widget.onSignOut != null) ...<Widget>[
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onSignOut!();
                    },
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('Sair da conta'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: LotusColors.primary,
                      side: BorderSide(
                        color: LotusColors.primary.withValues(alpha: 0.5),
                      ),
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
                      Navigator.of(context).pop();
                      widget.onOpenLogin!();
                    },
                    icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                    label: const Text('Entrar / Sincronizar na nuvem'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: LotusColors.secondary,
                      side: BorderSide(
                        color: LotusColors.secondary.withValues(alpha: 0.45),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // Import bank statement (.PDF / .OFX / .CSV)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    ImportStatementSheet.show(context, store);
                  },
                  icon: const Icon(Icons.upload_file_rounded, size: 17),
                  label: const Text('Importar extrato (PDF / OFX / CSV)'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: LotusColors.primaryText,
                    side: const BorderSide(color: LotusColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Recurring bills manager shortcut
                OutlinedButton.icon(
                  onPressed: () {
                    final now = DateTime.now();
                    Navigator.of(context).pop();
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
                    foregroundColor: LotusColors.primaryText,
                    side: const BorderSide(color: LotusColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Check for App Updates (GitHub Releases)
                OutlinedButton.icon(
                  onPressed: _checkingUpdate ? null : _checkUpdates,
                  icon: _checkingUpdate
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: LotusColors.primary,
                          ),
                        )
                      : const Icon(Icons.system_update_rounded, size: 17),
                  label: Text(
                    _checkingUpdate
                        ? 'Verificando atualizações...'
                        : 'Verificar atualizações (v$_appVersion)',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: LotusColors.secondaryText,
                    side: const BorderSide(color: LotusColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Quick Actions
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await store.seedSampleTransactions();
                          if (!context.mounted) return;
                          Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                        label: const Text('Carregar exemplos'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: LotusColors.primaryText,
                          side: const BorderSide(color: LotusColors.border),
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
                          Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                        label: const Text('Zerar extrato'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: LotusColors.primary,
                          side: BorderSide(
                            color: LotusColors.primary.withValues(alpha: 0.5),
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
          ),
        ),
      ),
    );
  }
}
