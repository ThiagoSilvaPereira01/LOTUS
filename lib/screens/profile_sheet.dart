import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../widgets/recurring_bills_sheet.dart';

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({
    super.key,
    required this.store,
  });

  final LotusStore store;

  static Future<void> show(BuildContext context, LotusStore store) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProfileSheet(store: store),
    );
  }

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.store.userName);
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

                // Storage status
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
                            const Text(
                              'Sem Open Finance, sem leitura de SMS. Para ativar nuvem, rode `flutterfire configure`.',
                              style: TextStyle(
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
