import 'package:material_ui/material_ui.dart';

import '../state/lotus_store.dart';
import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';
import '../widgets/add_edit_account_sheet.dart';
import '../widgets/add_edit_credit_card_sheet.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/month_selector.dart';
import '../widgets/open_finance_sheet.dart';
import '../widgets/split_currency_text.dart';
import '../widgets/transaction_tile.dart';

/// Dedicated Wallet hub managing Bank Accounts, Transfers, Open Finance sync,
/// Credit Cards, credit limits, and monthly Invoices (Faturas).
class WalletPage extends StatefulWidget {
  const WalletPage({
    super.key,
    required this.store,
    this.initialTab = 0,
    this.onViewAccountTransactions,
  });

  final LotusStore store;
  final int initialTab; // 0 = Contas, 1 = Cartões
  final ValueChanged<String>? onViewAccountTransactions;

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  late int _section;
  DateTime _selectedBillMonth =
      DateTime(DateTime.now().year, DateTime.now().month, 1);
  String? _selectedCardId;

  @override
  void initState() {
    super.initState();
    _section = widget.initialTab;
  }

  Future<void> _showAccountActions(AccountBalanceSummary item) async {
    final acc = item.account;
    final store = widget.store;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.lotus;
        return Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: p.border),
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
                        color: p.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: <Widget>[
                      Text(acc.icon, style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              acc.name,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Saldo atual: ${LotusFormatters.formatCurrency(item.balance)}',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ListTile(
                    leading: Icon(Icons.tune_rounded, color: p.primary),
                    title: Text(
                      'Ajustar saldo real',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Alinhar com o saldo exato do seu banco hoje',
                      style: TextStyle(color: p.textSecondary, fontSize: 12),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _showAdjustBalanceDialog(item);
                    },
                  ),
                  if (widget.onViewAccountTransactions != null)
                    ListTile(
                      leading:
                          Icon(Icons.receipt_long_rounded, color: p.accent),
                      title: Text(
                        'Ver extrato desta conta',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        widget.onViewAccountTransactions!(acc.id);
                      },
                    ),
                  ListTile(
                    leading:
                        Icon(Icons.swap_horiz_rounded, color: p.textSecondary),
                    title: Text(
                      'Transferir entre contas',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      AddTransactionBottomSheet.show(
                        context,
                        store,
                        initialType: 'transferencia',
                      );
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.edit_outlined, color: p.textSecondary),
                    title: Text(
                      'Editar ou excluir conta',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      AddEditAccountSheet.show(context, store, existing: acc);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAdjustBalanceDialog(AccountBalanceSummary item) async {
    final controller = TextEditingController(
      text: item.balance.toStringAsFixed(2).replaceAll('.', ','),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = ctx.lotus;
        return AlertDialog(
          title: Text(
            'Ajustar saldo — ${item.account.name}',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Informe o saldo exato que aparece no app do banco agora:',
                style: TextStyle(color: p.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: LotusColors.tabularFigures,
                ),
                decoration: const InputDecoration(
                  prefixText: 'R\$ ',
                  labelText: 'Saldo real atual',
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: p.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Atualizar saldo'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      controller.dispose();
      return;
    }
    final nextBal = LotusFormatters.parseAmount(controller.text);
    controller.dispose();
    await widget.store.adjustAccountBalance(item.account.id, nextBal);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Saldo de ${item.account.name} atualizado para ${LotusFormatters.formatCurrency(nextBal)}!',
        ),
      ),
    );
  }

  Future<void> _payBillDialog(CreditCardBillSummary summary) async {
    final store = widget.store;
    if (summary.transactions.isEmpty ||
        summary.status == CreditBillStatus.paid) {
      return;
    }

    var chosenAccountId = summary.card.linkedAccountId;
    if (!store.accounts.any((a) => a.id == chosenAccountId) &&
        store.accounts.isNotEmpty) {
      chosenAccountId = store.accounts.first.id;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = ctx.lotus;
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(
                'Pagar fatura ${summary.card.name}',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Valor total: ${LotusFormatters.formatCurrency(summary.totalAmount)}',
                    style: TextStyle(
                      color: p.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Escolha a conta para debitar o pagamento:',
                    style: TextStyle(color: p.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: store.accounts.map((acc) {
                      final selected = chosenAccountId == acc.id;
                      return ChoiceChip(
                        avatar: Text(acc.icon),
                        label: Text(acc.name),
                        selected: selected,
                        onSelected: (_) =>
                            setDialogState(() => chosenAccountId = acc.id),
                      );
                    }).toList(),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: p.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Confirmar pagamento'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    final paid = await store.payCreditCardBill(
      cardId: summary.card.id,
      billMonth: _selectedBillMonth,
      sourceAccountId: chosenAccountId,
    );
    if (!mounted || paid <= 0) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Fatura paga (${LotusFormatters.formatCurrency(paid)}) usando ${store.accountById(chosenAccountId).name}!',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final store = widget.store;
    final hideBalance = store.hideBalance;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = constraints.maxWidth >= 760 ? 24.0 : 18.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(hPad, 18, hPad, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Carteira',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                          ),
                        ),
                        Text(
                          'Contas bancárias, cartões e Open Finance',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => OpenFinanceSheet.show(context, store),
                    icon: Icon(Icons.sync_rounded, size: 16, color: p.primary),
                    label: Text(
                      'Open Finance',
                      style: TextStyle(
                        color: p.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.primary.withValues(alpha: 0.12),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Segmented Switch: Contas | Cartões
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: <Widget>[
                    _WalletTabPill(
                      label: 'Contas (${store.accounts.length})',
                      icon: Icons.account_balance_rounded,
                      selected: _section == 0,
                      onTap: () => setState(() => _section = 0),
                    ),
                    _WalletTabPill(
                      label: 'Cartões (${store.creditCards.length})',
                      icon: Icons.credit_card_rounded,
                      selected: _section == 1,
                      onTap: () => setState(() => _section = 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              if (_section == 0)
                _buildAccountsSection(context, store, hideBalance)
              else
                _buildCardsSection(context, store, hideBalance),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAccountsSection(
    BuildContext context,
    LotusStore store,
    bool hideBalance,
  ) {
    final p = context.lotus;
    final summaries = store.accountSummaries;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Consolidated bank total card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Total em contas',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              SplitCurrencyText(
                value: store.totalBalance,
                fontSize: 32,
                fontWeight: FontWeight.w700,
                color: store.totalBalance < 0 ? p.expense : p.textPrimary,
                hide: hideBalance,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () => AddEditAccountSheet.show(context, store),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Nova conta'),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => AddTransactionBottomSheet.show(
                      context,
                      store,
                      initialType: 'transferencia',
                    ),
                    icon: Icon(Icons.swap_horiz_rounded,
                        size: 17, color: p.accent),
                    label: Text(
                      'Transferir',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Account cards list
        ...summaries.map((item) {
          final acc = item.account;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.border),
            ),
            child: InkWell(
              onTap: () => _showAccountActions(item),
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: acc.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: acc.color.withValues(alpha: 0.35),
                        ),
                      ),
                      child:
                          Text(acc.icon, style: const TextStyle(fontSize: 20)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  acc.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (acc.isOpenFinanceLinked) ...<Widget>[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: p.primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Open Finance',
                                    style: TextStyle(
                                      color: p.primary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${acc.accountTypeLabel} · ${item.transactionCount} mov.',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          if (acc.linkedInvestmentBalance != null &&
                              acc.linkedInvestmentBalance! > 0) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              'Aplicação vinculada: ${hideBalance ? 'R\$ ••••' : LotusFormatters.formatCurrency(acc.linkedInvestmentBalance!)}',
                              style: TextStyle(
                                color: p.primary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SplitCurrencyText(
                      value: item.balance,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: item.balance < 0 ? p.expense : p.textPrimary,
                      hide: hideBalance,
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCardsSection(
    BuildContext context,
    LotusStore store,
    bool hideBalance,
  ) {
    final p = context.lotus;
    final cards = store.creditCards;

    if (cards.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.border),
        ),
        child: Column(
          children: <Widget>[
            Icon(Icons.credit_card_rounded, size: 42, color: p.textMuted),
            const SizedBox(height: 12),
            Text(
              'Nenhum cartão cadastrado ainda',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Adicione seus cartões para controlar limite, fechamento e faturas mensais.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => AddEditCreditCardSheet.show(context, store),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Adicionar cartão'),
              style: FilledButton.styleFrom(
                backgroundColor: p.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    final activeCard = cards.firstWhere(
      (c) => c.id == _selectedCardId,
      orElse: () => cards.first,
    );
    final summary = store.cardBillSummary(activeCard, _selectedBillMonth);

    final (statusLabel, statusColor) = switch (summary.status) {
      CreditBillStatus.paid => ('Paga', p.income),
      CreditBillStatus.closed => ('Fechada', p.warning),
      CreditBillStatus.open => ('Aberta', p.accent),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Top action row + Open Bills Total
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Meus cartões',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Total em faturas abertas: ${hideBalance ? 'R\$ ••••' : LotusFormatters.formatCurrency(store.totalOpenCreditBills)}',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontFeatures: LotusColors.tabularFigures,
                  ),
                ),
              ],
            ),
            TextButton.icon(
              onPressed: () => AddEditCreditCardSheet.show(context, store),
              icon: Icon(Icons.add_rounded, size: 18, color: p.primary),
              label: Text(
                'Novo cartão',
                style: TextStyle(
                  color: p.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Horizontal physical credit card carousel
        SizedBox(
          height: 178,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cards.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, idx) {
              final card = cards[idx];
              final cardSummary =
                  store.cardBillSummary(card, _selectedBillMonth);
              final isSelected = card.id == activeCard.id;

              return GestureDetector(
                onTap: () => setState(() => _selectedCardId = card.id),
                onLongPress: () => AddEditCreditCardSheet.show(
                  context,
                  store,
                  existing: card,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 280,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[
                        card.color,
                        Color.lerp(card.color, Colors.black, 0.45)!,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.85)
                          : Colors.white.withValues(alpha: 0.16),
                      width: isSelected ? 2 : 1,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: card.color.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              card.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => AddEditCreditCardSheet.show(
                              context,
                              store,
                              existing: card,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                card.brand,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        card.lastFourDigits.isNotEmpty
                            ? '•••• ${card.lastFourDigits}  ·  Fecha dia ${card.closingDay} · Vence dia ${card.dueDay}'
                            : 'Fecha dia ${card.closingDay} · Vence dia ${card.dueDay}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 11.5,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Fatura ${LotusFormatters.formatShortMonth(_selectedBillMonth)}',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 11,
                                ),
                              ),
                              SplitCurrencyText(
                                value: cardSummary.totalAmount,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                decimalColor:
                                    Colors.white.withValues(alpha: 0.7),
                                hide: hideBalance,
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Text(
                                'Disponível',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                hideBalance
                                    ? 'R\$ ••••'
                                    : LotusFormatters.formatCurrency(
                                        cardSummary.availableLimit,
                                      ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: LotusColors.tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: cardSummary.limitUsageRatio,
                          minHeight: 5,
                          backgroundColor:
                              Colors.white.withValues(alpha: 0.22),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),

        // Selected Card Invoice Details Panel
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Text(
                              'Fatura ${activeCard.name}',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                statusLabel,
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Vence ${LotusFormatters.formatShortDate(summary.dueDate)} · Fecha ${LotusFormatters.formatShortDate(summary.closingDate)} · Limite ${LotusFormatters.formatCurrency(activeCard.creditLimit)}',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        if (summary.hasOfficialBill) ...<Widget>[
                          const SizedBox(height: 4),
                          Row(
                            children: <Widget>[
                              Icon(Icons.verified_rounded,
                                  size: 13, color: p.primary),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  (summary.calculatedItemsTotal -
                                                  summary.totalAmount)
                                              .abs() >
                                          0.05
                                      ? 'Total oficial Open Finance (itens listados: ${hideBalance ? 'R\$ ••••' : LotusFormatters.formatCurrency(summary.calculatedItemsTotal)})'
                                      : 'Total oficial sincronizado via Open Finance',
                                  style: TextStyle(
                                    color: p.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  MonthSelector(
                    selectedMonth: _selectedBillMonth,
                    onChanged: (m) => setState(() => _selectedBillMonth = m),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  SplitCurrencyText(
                    value: summary.totalAmount,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                    hide: hideBalance,
                  ),
                  if (summary.transactions.isNotEmpty &&
                      summary.status != CreditBillStatus.paid)
                    FilledButton.icon(
                      onPressed: () => _payBillDialog(summary),
                      icon: const Icon(Icons.check_circle_outline_rounded,
                          size: 17),
                      label: const Text('Pagar fatura'),
                      style: FilledButton.styleFrom(
                        backgroundColor: p.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: () => AddTransactionBottomSheet.show(
                        context,
                        store,
                        initialType: 'despesa',
                        initialCreditCardId: activeCard.id,
                      ),
                      icon: Icon(Icons.add_rounded, size: 17, color: p.primary),
                      label: Text(
                        'Lançar no cartão',
                        style: TextStyle(color: p.primary),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: p.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: p.border),
              if (summary.transactions.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 26),
                  child: Text(
                    'Nenhuma compra lançada nesta fatura.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textMuted, fontSize: 13),
                  ),
                )
              else
                ...List<Widget>.generate(summary.transactions.length, (i) {
                  final tx = summary.transactions[i];
                  return TransactionTile(
                    transaction: tx,
                    hideBalance: hideBalance,
                    creditCardName: activeCard.name,
                    grouped: true,
                    showBottomDivider: i != summary.transactions.length - 1,
                    onTap: () => AddTransactionBottomSheet.show(
                      context,
                      store,
                      existing: tx,
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}

class _WalletTabPill extends StatelessWidget {
  const _WalletTabPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? p.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : p.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : p.textSecondary,
                  fontSize: 13,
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
