import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lotus/data/lotus_repository.dart';
import 'package:lotus/main.dart';
import 'package:lotus/models/lotus_transaction.dart';
import 'package:lotus/services/lotus_auth_service.dart';
import 'package:lotus/services/lotus_update_service.dart';
import 'package:lotus/state/lotus_store.dart';
import 'package:lotus/utils/bank_statement_parser.dart';
import 'package:lotus/utils/lotus_csv.dart';
import 'package:lotus/utils/lotus_formatters.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('LotusFormatters parses currency and splits installments accurately', () {
    expect(LotusFormatters.parseAmount('45,90'), 45.90);
    expect(LotusFormatters.parseAmount('1.250,50'), 1250.50);
    expect(LotusFormatters.parseAmount('R\$ 89,99'), 89.99);
    expect(LotusFormatters.parseAmount('45.90'), 45.90);
    expect(LotusFormatters.parseAmount(''), 0.0);
    expect(LotusFormatters.formatCurrency(1250.5), 'R\$ 1.250,50');

    final parts = LotusFormatters.splitInstallmentAmounts(100.0, 3);
    expect(parts, <double>[33.34, 33.33, 33.33]);
    expect(parts.reduce((a, b) => a + b), closeTo(100.0, 0.001));

    final jan31 = DateTime(2026, 1, 31);
    expect(LotusFormatters.addMonthsClamped(jan31, 1), DateTime(2026, 2, 28));
    expect(LotusFormatters.addMonthsClamped(jan31, 2), DateTime(2026, 3, 31));
  });

  test('LotusCsvBuilder formats PT-BR Excel CSV with BOM and escaping', () {
    final tx = LotusTransaction(
      id: 'tx_1',
      type: 'despesa',
      amount: 1250.5,
      categoryId: 'cat_moradia',
      categoryName: 'Moradia',
      categoryIcon: '🏠',
      categoryColor: const Color(0xFF3B82F6),
      description: 'Aluguel; Condomínio',
      date: DateTime(2026, 11, 5),
      paymentMethod: 'Pix',
      isRecurring: true,
    );

    final csv = LotusCsvBuilder.buildTransactionsCsv(<LotusTransaction>[tx]);
    expect(csv.startsWith('\uFEFFData;Tipo;Categoria;'), isTrue);
    expect(
      csv.contains(
        '05/11/2026;Despesa;Moradia;"Aluguel; Condomínio";Pix;À vista;Sim;-1250,50',
      ),
      isTrue,
    );
  });

  test('LotusStore creates, updates, and deletes credit installment groups',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
    );
    await store.init();
    await store.clearAllTransactions();

    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 10);
    final category = store.categoriesByType('despesa').first;

    await store.addTransaction(
      type: 'despesa',
      amount: 300.0,
      category: category,
      description: 'Fone Bluetooth',
      date: start,
      paymentMethod: 'Crédito',
      isRecurring: false,
      installments: 3,
    );

    expect(store.transactions.length, 3);
    expect(store.totalBalance, closeTo(-100.0, 0.001));

    final firstInstallment =
        store.transactions.firstWhere((t) => t.installmentNumber == 1);
    expect(firstInstallment.installmentLabel, '1/3');

    await store.updateTransaction(
      existing: firstInstallment,
      type: 'despesa',
      amount: 110.0,
      category: category,
      description: 'Fone Bluetooth Pro',
      date: start,
      paymentMethod: 'Crédito',
      isRecurring: false,
    );
    expect(store.totalBalance, closeTo(-110.0, 0.001));

    await store.deleteInstallmentGroup(firstInstallment.installmentGroupId!);
    expect(store.transactions, isEmpty);
  });

  test('LotusStore computes 6-month trend and applies recurring bills once',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
    );
    await store.init();

    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month, 1);
    final nextMonth = LotusFormatters.changeMonth(currentMonth, 1);

    final points = store.sixMonthCashflow(currentMonth);
    expect(points.length, 6);
    expect(points.last.month.month, currentMonth.month);
    expect(points.last.income, greaterThan(0));
    expect(points.last.expense, greaterThan(0));

    final pendingNext = store.pendingRecurringForMonth(nextMonth);
    expect(pendingNext.length, 3);

    final appliedCount = await store.applyPendingRecurringForMonth(nextMonth);
    expect(appliedCount, 3);
    expect(store.pendingRecurringForMonth(nextMonth), isEmpty);
    expect(await store.applyPendingRecurringForMonth(nextMonth), 0);
  });

  testWidgets(
      'Minimalist Lotus supports unified analytics tabs, recurring apply, 3x Crédito, edit, and CSV',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
    );
    await store.init();

    await tester.pumpWidget(LotusApp(store: store));
    await tester.pumpAndSettle();

    // Editorial Hero & Unified Analytics tabs render cleanly
    expect(find.text('Saldo atual'), findsOneWidget);
    expect(find.text('Categorias'), findsOneWidget);
    expect(find.text('Evolução'), findsOneWidget);
    expect(find.text('Faturas'), findsOneWidget);

    // Switch analytics tabs: Contas -> Evolução -> Faturas -> Categorias
    await tester.tap(find.text('Contas'));
    await tester.pumpAndSettle();
    expect(find.text('Saldo por banco / conta'), findsOneWidget);

    await tester.tap(find.text('Evolução'));
    await tester.pumpAndSettle();
    expect(find.text('Últimos 6 meses'), findsOneWidget);

    await tester.tap(find.text('Faturas'));
    await tester.pumpAndSettle();
    expect(find.text('Taxa de economia do mês'), findsOneWidget);

    await tester.tap(find.text('Categorias'));
    await tester.pumpAndSettle();

    // Navigate forward 1 month -> apply pending recurring bills in 1 tap
    await tester.tap(find.byTooltip('Próximo mês'));
    await tester.pumpAndSettle();
    expect(find.text('Aplicar'), findsOneWidget);
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    expect(find.text('Aplicar'), findsNothing);

    // Back to current month
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pumpAndSettle();

    // Toggle hideBalance
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(find.text('R\$ ••••••'), findsWidgets);

    // Open Quick-Add via "+ Despesa" and create 3x Crédito purchase
    await tester.tap(find.text('Despesa'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '300,00');
    await tester.enterText(find.byType(TextField).last, 'Monitor 4K');

    await tester.ensureVisible(find.text('Crédito'));
    await tester.tap(find.text('Crédito'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('3x'));
    await tester.tap(find.text('3x'));
    await tester.pumpAndSettle();

    expect(find.text('Salvar em 3x'), findsOneWidget);
    await tester.ensureVisible(find.text('Salvar em 3x'));
    await tester.tap(find.text('Salvar em 3x'));
    await tester.pumpAndSettle();

    // Tap to edit the created 1/3 installment
    await tester.ensureVisible(find.text('Monitor 4K'));
    expect(find.text('1/3'), findsOneWidget);
    await tester.tap(find.text('Monitor 4K'));
    await tester.pumpAndSettle();

    expect(find.text('Editar lançamento'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Monitor Ultrawide');
    await tester.ensureVisible(find.text('Atualizar lançamento'));
    await tester.tap(find.text('Atualizar lançamento'));
    await tester.pumpAndSettle();
    expect(find.text('Monitor Ultrawide'), findsOneWidget);

    // Switch to Extrato and export CSV
    await tester.tap(find.text('Extrato').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Exportar CSV'));
    await tester.pumpAndSettle();

    // Switch to Limites and test Goals (Caixinhas) + 1-tap deposit
    await tester.tap(find.text('Limites'));
    await tester.pumpAndSettle();
    expect(find.text('Orçamento total do mês'), findsOneWidget);

    await tester.tap(find.text('Metas (Caixinhas)'));
    await tester.pumpAndSettle();
    expect(find.text('Reserva de Emergência'), findsOneWidget);
    await tester.tap(find.text('+ Aporte').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+R\$ 100'));
    await tester.pumpAndSettle();
  });

  test('LotusStore tracks per-bank balances and goal contributions accurately',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
    );
    await store.init();

    // Seeded banks: Inter, Bradesco, Mercado Pago, Dinheiro
    expect(store.accounts.length, 4);
    expect(store.balanceForAccount('acc_inter'), closeTo(3570.20, 0.01));
    expect(store.balanceForAccount('acc_bradesco'), closeTo(-428.50, 0.01));
    expect(store.balanceForAccount('acc_mp'), closeTo(660.10, 0.01));
    expect(
      store.balanceForAccount('acc_inter') +
          store.balanceForAccount('acc_bradesco') +
          store.balanceForAccount('acc_mp') +
          store.balanceForAccount('acc_cash'),
      closeTo(store.totalBalance, 0.01),
    );

    // Goals (Caixinhas) deposit & withdraw
    final reserva = store.goals.firstWhere((g) => g.id == 'goal_reserva');
    final before = reserva.currentAmount;
    await store.contributeToGoal('goal_reserva', 500.0);
    expect(
      store.goals.firstWhere((g) => g.id == 'goal_reserva').currentAmount,
      closeTo(before + 500.0, 0.01),
    );
    await store.contributeToGoal('goal_reserva', -200.0);
    expect(
      store.goals.firstWhere((g) => g.id == 'goal_reserva').currentAmount,
      closeTo(before + 300.0, 0.01),
    );
  });

  test('LotusUpdateService compares semantic versions accurately', () {
    expect(LotusUpdateService.isNewerVersion('1.0.0', 'v1.0.1'), isTrue);
    expect(LotusUpdateService.isNewerVersion('1.0.0', '1.1.0'), isTrue);
    expect(LotusUpdateService.isNewerVersion('1.2.0', '1.10.0'), isTrue);
    expect(LotusUpdateService.isNewerVersion('1.0.0', 'v1.0.0'), isFalse);
    expect(LotusUpdateService.isNewerVersion('1.2.0', '1.1.9'), isFalse);
  });

  test('BankStatementParser parses Inter OFX/CSV, Bradesco CSV, Mercado Pago CSV and detects duplicates',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
    );
    await store.init();
    await store.clearAllTransactions();

    // 1. Banco Inter OFX (SGML unclosed tags)
    const interOfx = '''
<OFX>
<BANKMSGSRSV1><STMTTRNRS><STMTRS><BANKTRANLIST>
<STMTTRN>
<TRNTYPE>DEBIT
<DTPOSTED>20261114
<TRNAMT>-42.90
<MEMO>Compra no debito IFOOD *RESTAURANTE
</STMTTRN>
<STMTTRN>
<TRNTYPE>CREDIT
<DTPOSTED>20261105
<TRNAMT>5200.00
<MEMO>Pix recebido Salario Empresa
</STMTTRN>
</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1>
</OFX>
''';
    final ofxParsed = BankStatementParser.parse(
      filename: 'extrato_inter.ofx',
      content: interOfx,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(ofxParsed.items.length, 2);
    expect(ofxParsed.items.first.suggestedCategory.name, 'Alimentação');
    expect(ofxParsed.items.last.type, 'receita');
    expect(ofxParsed.items.last.suggestedCategory.name, 'Salário');

    // Import and verify re-parsing marks both as duplicates
    final imported = await store.importParsedTransactions(ofxParsed.items);
    expect(imported, 2);
    final reparsed = BankStatementParser.parse(
      filename: 'extrato_inter.ofx',
      content: interOfx,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(reparsed.duplicateCount, 2);
    expect(reparsed.items.every((i) => !i.selected), isTrue);

    // 2. Banco Inter CSV (with 4-line preamble)
    const interCsv = '''
Extrato Conta Corrente
Conta;0001-9
Periodo;01/11/2026 a 30/11/2026
Saldo;3.500,00
Data Lançamento;Histórico;Descrição;Valor;Saldo
18/11/2026;Compra no débito;UBER *TRIP;-28,50;3.471,50
''';
    final interParsed = BankStatementParser.parse(
      filename: 'inter_nov.csv',
      content: interCsv,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(interParsed.items.length, 1);
    expect(interParsed.items.first.amount, 28.50);
    expect(interParsed.items.first.suggestedCategory.name, 'Transporte');

    // 3. Bradesco CSV (separate Crédito and Débito columns)
    const bradescoCsv = '''
Bradesco Internet Banking
Data;Lançamento;Dcto.;Crédito (R\$);Débito (R\$);Saldo (R\$)
20/11/2026;NETFLIX.COM;12345;;55,90;1.200,00
21/11/2026;PIX RECEBIDO FREELA;999;900,00;;2.100,00
''';
    final bradParsed = BankStatementParser.parse(
      filename: 'bradesco.csv',
      content: bradescoCsv,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(bradParsed.items.length, 2);
    final netflix = bradParsed.items.firstWhere(
      (i) => i.description.contains('NETFLIX'),
    );
    expect(netflix.type, 'despesa');
    expect(netflix.amount, 55.90);
    expect(netflix.suggestedCategory.name, 'Assinaturas');

    // 4. Mercado Pago CSV
    const mpCsv = '''
RELEASE_DATE;TRANSACTION_TYPE;DESCRIPTION;TRANSACTION_NET_AMOUNT
22-11-2026;Pagamento;Drogaria Drogasil;-64,20
''';
    final mpParsed = BankStatementParser.parse(
      filename: 'mercado_pago.csv',
      content: mpCsv,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(mpParsed.items.length, 1);
    expect(mpParsed.items.first.amount, 64.20);
    expect(mpParsed.items.first.suggestedCategory.name, 'Saúde');
  });

  testWidgets('LotusAuthGate shows Minimal AuthPage and enters Local Mode',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      LotusApp(
        prefs: prefs,
        authService: LotusAuthService(),
        enableUpdateCheck: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LOTUS'), findsOneWidget);
    expect(find.text('Entrar no Lotus'), findsOneWidget);

    await tester.tap(find.text('Criar conta'));
    await tester.pumpAndSettle();
    expect(find.text('Nome'), findsOneWidget);

    await tester.ensureVisible(find.text('Continuar no Modo Local (privado)'));
    await tester.tap(find.text('Continuar no Modo Local (privado)'));
    await tester.pumpAndSettle();

    expect(find.text('Saldo atual'), findsOneWidget);
  });
}
