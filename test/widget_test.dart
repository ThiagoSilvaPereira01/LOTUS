import 'dart:typed_data';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lotus/data/lotus_repository.dart';
import 'package:lotus/main.dart';
import 'package:lotus/models/lotus_credit_card.dart';
import 'package:lotus/models/lotus_transaction.dart';
import 'package:lotus/services/lotus_auth_service.dart';
import 'package:lotus/services/lotus_update_service.dart';
import 'package:lotus/services/pluggy_open_finance_service.dart';
import 'package:lotus/state/lotus_store.dart';
import 'package:lotus/theme/lotus_theme.dart';
import 'package:lotus/utils/bank_statement_parser.dart';
import 'package:lotus/utils/lotus_csv.dart';
import 'package:lotus/utils/lotus_formatters.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart'
    show
        PdfBrushes,
        PdfDocument,
        PdfEncryptionAlgorithm,
        PdfFontFamily,
        PdfStandardFont;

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
      autoSeedDemo: true,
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
      autoSeedDemo: true,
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
      autoSeedDemo: true,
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
    await tester.ensureVisible(find.text('Contas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contas'));
    await tester.pumpAndSettle();
    expect(find.text('Saldo por banco / conta'), findsOneWidget);

    await tester.ensureVisible(find.text('Evolução'));
    await tester.tap(find.text('Evolução'));
    await tester.pumpAndSettle();
    expect(find.text('Últimos 6 meses'), findsOneWidget);

    await tester.ensureVisible(find.text('Faturas'));
    await tester.tap(find.text('Faturas'));
    await tester.pumpAndSettle();
    expect(find.text('Taxa de economia do mês'), findsOneWidget);

    await tester.ensureVisible(find.text('Categorias'));
    await tester.tap(find.text('Categorias'));
    await tester.pumpAndSettle();

    // Navigate forward 1 month -> apply pending recurring bills in 1 tap
    await tester.ensureVisible(find.byTooltip('Próximo mês'));
    await tester.tap(find.byTooltip('Próximo mês'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Aplicar'));
    expect(find.text('Aplicar'), findsOneWidget);
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    expect(find.text('Aplicar'), findsNothing);

    // Back to current month
    await tester.ensureVisible(find.byTooltip('Mês anterior'));
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pumpAndSettle();

    // Toggle hideBalance
    await tester.ensureVisible(find.byIcon(Icons.visibility_outlined));
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(find.text('R\$ ••••••'), findsWidgets);

    // Open Quick-Add via "+ Despesa" and create 3x Crédito purchase
    await tester.ensureVisible(find.text('Despesa'));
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

    // Switch to Extrato so the newly created 1/3 installment is always visible
    // (regardless of the day of the month vs seeded transactions on days 5..20)
    await tester.tap(find.text('Extrato').last);
    await tester.pumpAndSettle();

    // Tap to edit the created 1/3 installment
    await tester.ensureVisible(find.text('Monitor 4K'));
    expect(find.text('1/3'), findsOneWidget);
    await tester.tap(find.text('Monitor 4K'));
    await tester.pumpAndSettle();

    expect(find.text('Editar lançamento'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Monitor 4K'),
      'Monitor Ultrawide',
    );
    await tester.ensureVisible(find.text('Atualizar lançamento'));
    await tester.tap(find.text('Atualizar lançamento'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Monitor Ultrawide'));
    expect(find.text('Monitor Ultrawide'), findsOneWidget);

    // Export CSV from Extrato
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
      autoSeedDemo: true,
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
      autoSeedDemo: true,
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

  test(
      'BankStatementParser parses real PDF bytes (Bradesco columns, Inter, Nubank, Mercado Pago, BB, Fatura and password-protected PDFs)',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
      autoSeedDemo: true,
    );
    await store.init();
    await store.clearAllTransactions();

    // 1. Real Bradesco PDF binary with separate Crédito / Débito / Saldo columns
    final bradescoPdf = PdfDocument();
    final page = bradescoPdf.pages.add();
    final font = PdfStandardFont(PdfFontFamily.helvetica, 10);
    void drawCell(String text, double x, double y, {double width = 120}) {
      page.graphics.drawString(
        text,
        font,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTWH(x, y, width, 16),
      );
    }

    drawCell('Bradesco Internet Banking', 20, 20, width: 300);
    drawCell('Entre 01/11/2026 e 30/11/2026', 20, 38, width: 300);
    drawCell('Data', 20, 64, width: 65);
    drawCell('Lançamento', 90, 64, width: 170);
    drawCell('Crédito (R\$)', 280, 64, width: 75);
    drawCell('Débito (R\$)', 365, 64, width: 75);
    drawCell('Saldo (R\$)', 450, 64, width: 75);

    drawCell('20/11/2026', 20, 86, width: 65);
    drawCell('SALDO ANTERIOR', 90, 86, width: 170);
    drawCell('1.000,00', 450, 86, width: 75);

    drawCell('20/11/2026', 20, 106, width: 65);
    drawCell('NETFLIX.COM', 90, 106, width: 170);
    drawCell('55,90', 365, 106, width: 75);
    drawCell('944,10', 450, 106, width: 75);

    drawCell('PIX RECEBIDO FREELA', 90, 126, width: 170);
    drawCell('900,00', 280, 126, width: 75);
    drawCell('1.844,10', 450, 126, width: 75);

    final bradescoBytes = Uint8List.fromList(bradescoPdf.saveSync());
    bradescoPdf.dispose();

    final bradPdfParsed = BankStatementParser.parseBytes(
      filename: 'extrato_bradesco.pdf',
      bytes: bradescoBytes,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(bradPdfParsed.sourceLabel, 'Bradesco (PDF)');
    expect(bradPdfParsed.detectedAccountId, 'acc_bradesco');
    expect(bradPdfParsed.items.length, 2);
    final bradNetflix = bradPdfParsed.items.firstWhere(
      (i) => i.description.contains('NETFLIX'),
    );
    expect(bradNetflix.type, 'despesa');
    expect(bradNetflix.amount, closeTo(55.90, 0.001));
    expect(bradNetflix.suggestedCategory.name, 'Assinaturas');
    final bradFreela = bradPdfParsed.items.firstWhere(
      (i) => i.description.contains('FREELA'),
    );
    expect(bradFreela.type, 'receita');
    expect(bradFreela.amount, closeTo(900.00, 0.001));
    expect(bradFreela.date, DateTime(2026, 11, 20, 12));

    // 2. Password-protected PDF binary
    final lockedPdf = PdfDocument();
    final lockedPage = lockedPdf.pages.add();
    lockedPage.graphics.drawString(
      'Banco Inter\n14/11/2026 Compra no debito IFOOD -R\$ 42,90 R\$ 957,10',
      PdfStandardFont(PdfFontFamily.helvetica, 10),
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(20, 20, 480, 60),
    );
    lockedPdf.security.algorithm = PdfEncryptionAlgorithm.aesx256Bit;
    lockedPdf.security.userPassword = '123456';
    lockedPdf.security.ownerPassword = 'owner123';
    final lockedBytes = Uint8List.fromList(lockedPdf.saveSync());
    lockedPdf.dispose();

    expect(
      () => BankStatementParser.parseBytes(
        filename: 'inter_protegido.pdf',
        bytes: lockedBytes,
        categories: store.categories,
        existingTransactions: store.transactions,
      ),
      throwsA(
        isA<PdfPasswordRequiredException>()
            .having((e) => e.wrongPassword, 'wrongPassword', false),
      ),
    );

    final unlockedParsed = BankStatementParser.parseBytes(
      filename: 'inter_protegido.pdf',
      bytes: lockedBytes,
      categories: store.categories,
      existingTransactions: store.transactions,
      pdfPassword: '123456',
    );
    expect(unlockedParsed.items.length, 1);
    expect(unlockedParsed.items.first.amount, closeTo(42.90, 0.001));
    expect(unlockedParsed.items.first.type, 'despesa');
    expect(unlockedParsed.items.first.suggestedCategory.name, 'Alimentação');

    // 3. Banco Inter grouped-by-day Portuguese long date PDF text
    const interPdfText = '''
Banco Inter S.A.
Extrato Conta Corrente
Período: 01/11/2026 a 30/11/2026
14 de Novembro de 2026 Saldo do dia: R\$ 1.250,00
Pix enviado: "Joao Silva" -R\$ 50,00 R\$ 1.250,00
Compra no débito: "IFOOD" -R\$ 42,90 R\$ 1.300,00
Pix recebido: "Salario Empresa" R\$ 5.200,00 R\$ 1.342,90
''';
    final interPdfParsed = BankStatementParser.parse(
      filename: 'extrato_inter.pdf',
      content: interPdfText,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(interPdfParsed.sourceLabel, 'Banco Inter (PDF)');
    expect(interPdfParsed.items.length, 3);
    expect(
      interPdfParsed.items
          .firstWhere((i) => i.description.contains('Salario'))
          .type,
      'receita',
    );
    expect(
      interPdfParsed.items
          .firstWhere((i) => i.description.contains('IFOOD'))
          .suggestedCategory
          .name,
      'Alimentação',
    );

    // 4. Mercado Pago PDF text (hyphen dates + R$ -value + operation ID)
    const mpPdfText = '''
Mercado Pago
Extrato de conta
Período: de 01-11-2026 até 30-11-2026
Data Descrição ID da operação Valor Saldo
22-11-2026 Transferência Pix recebida Fulano 98765432100 R\$ 250,00 R\$ 1.250,00
23-11-2026 Pagamento com código QR Drogasil 98765432101 R\$ -64,20 R\$ 1.185,80
''';
    final mpPdfParsed = BankStatementParser.parse(
      filename: 'extrato_mp.pdf',
      content: mpPdfText,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(mpPdfParsed.sourceLabel, 'Mercado Pago (PDF)');
    expect(mpPdfParsed.detectedAccountId, 'acc_mp');
    expect(mpPdfParsed.items.length, 2);
    expect(
      mpPdfParsed.items
          .firstWhere((i) => i.description.contains('Drogasil'))
          .amount,
      closeTo(64.20, 0.001),
    );

    // 5. Nubank PDF text (Total de entradas / Total de saídas sections)
    const nubankPdfText = '''
Nu Pagamentos S.A. - Nubank
01 NOV 2026 a 30 NOV 2026
14 NOV 2026 Total de entradas + 5.200,00
Transferência recebida pelo Pix - EMPRESA X 5.200,00
Total de saídas - 142,90
Transferência enviada pelo Pix - JOAO 100,00
Compra no débito - UBER *TRIP 42,90
''';
    final nubankParsed = BankStatementParser.parse(
      filename: 'extrato_nubank.pdf',
      content: nubankPdfText,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(nubankParsed.sourceLabel, 'Nubank (PDF)');
    expect(nubankParsed.items.length, 3);
    expect(
      nubankParsed.items
          .firstWhere((i) => i.description.contains('EMPRESA'))
          .type,
      'receita',
    );
    final uber = nubankParsed.items.firstWhere(
      (i) => i.description.contains('UBER'),
    );
    expect(uber.type, 'despesa');
    expect(uber.amount, closeTo(42.90, 0.001));
    expect(uber.suggestedCategory.name, 'Transporte');

    // 6. Banco do Brasil D/C suffix format
    const bbPdfText = '''
Banco do Brasil
Extrato de Conta Corrente
14/11/2026 Pix - Enviado Posto Shell 120,00 D 880,00 C
15/11/2026 Pix - Recebido Cliente 450,00 C 1.330,00 C
''';
    final bbParsed = BankStatementParser.parse(
      filename: 'extrato_bb.pdf',
      content: bbPdfText,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(bbParsed.sourceLabel, 'Banco do Brasil (PDF)');
    expect(bbParsed.items.length, 2);
    expect(
      bbParsed.items
          .firstWhere((i) => i.description.contains('Shell'))
          .type,
      'despesa',
    );
    expect(
      bbParsed.items
          .firstWhere((i) => i.description.contains('Cliente'))
          .type,
      'receita',
    );

    // 7. Real 2-column Bradesco Fatura PDF binary (Page 1 summary + Page 2
    // left Lançamentos table with right sidebar Limites/Fidelidade + Page 3 totals)
    final faturaPdf = PdfDocument();
    final fFont = PdfStandardFont(PdfFontFamily.helvetica, 9);

    // Page 1: Summary & payment options (must produce 0 fake transactions)
    final p1 = faturaPdf.pages.add();
    p1.graphics.drawString(
      'Fatura Mensal\nBradesco VISA PLATINUM\nTotal da fatura R\$ 482,63\nVencimento\n10/12/2026\nLimite de compras\nR\$ 8.800,00\nPagamento mínimo\nR\$ 249,45\nResumo da fatura\nSaldo anterior......................... R\$ 2.315,22\n(-) Créditos/Pagamentos..... R\$ 2.315,22\n(+)Compras/Débitos............ R\$ 482,63\n(=)Total.................................... R\$ 482,63',
      fFont,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(20, 20, 480, 300),
    );

    // Page 2: Two-column layout (left table x=20..340, right sidebar x=375..540)
    final p2 = faturaPdf.pages.add();
    void drawP2(String text, double x, double y, {double width = 160}) {
      p2.graphics.drawString(
        text,
        fFont,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTWH(x, y, width, 14),
      );
    }

    drawP2('Lançamentos', 20, 20, width: 140);
    drawP2('Total parcelados para próximas faturas', 375, 20, width: 170);
    drawP2('Data', 20, 40, width: 40);
    drawP2('Histórico de Lançamentos', 65, 40, width: 150);
    drawP2('Cidade', 220, 40, width: 70);
    drawP2('R\$', 310, 40, width: 40);
    drawP2('Limites', 375, 40, width: 120);

    drawP2('09/11', 20, 60, width: 40);
    drawP2('PAGTO ANTECIPADO PIX', 65, 60, width: 150);
    drawP2('2.315,22 -', 300, 60, width: 55);
    drawP2('Compras R\$ 8.800,00 R\$ 4.127,46', 375, 60, width: 170);

    drawP2('25/11', 20, 78, width: 40);
    drawP2('ENCARGOS DE SAQUE', 65, 78, width: 150);
    drawP2('17,00', 310, 78, width: 45);
    drawP2('Saque R\$ 3.520,00 R\$ 292,00', 375, 78, width: 170);

    drawP2('22/09', 20, 96, width: 40);
    drawP2('MP *SAMSUNGELETRONIC03/07', 65, 96, width: 150);
    drawP2('OSASCO', 220, 96, width: 70);
    drawP2('357,00', 310, 96, width: 45);
    drawP2('www.pontoslivelo.com.br 0800 757 8858', 375, 96, width: 170);

    drawP2('05/11', 20, 114, width: 40);
    drawP2('IFD*iFood', 65, 114, width: 150);
    drawP2('Osasco', 220, 114, width: 70);
    drawP2('8,95', 310, 114, width: 45);
    drawP2('CNPJ 60.746.948/0001-12', 375, 114, width: 170);

    drawP2('10/11', 20, 132, width: 40);
    drawP2('DL*99 RIDE', 65, 132, width: 150);
    drawP2('SAO PAULO', 220, 132, width: 70);
    drawP2('10,70', 310, 132, width: 45);

    // Page 3: Continuation without header + totals footer
    final p3 = faturaPdf.pages.add();
    p3.graphics.drawString(
      'Fatura Mensal\n19/11 EBN*SPOTIFY CURITIBA 12,90\n20/11 DROGA1000 COLOMBO 15,99\n24/11 ASSOCIACAO METROCARD CURITIBA 6,13\nTotal para CLIENTE EXEMPLO 428,67\nTotal da fatura em real 428,67',
      fFont,
      brush: PdfBrushes.black,
      bounds: const Rect.fromLTWH(20, 20, 340, 180),
    );

    final faturaBytes = Uint8List.fromList(faturaPdf.saveSync());
    faturaPdf.dispose();

    final faturaParsed = BankStatementParser.parseBytes(
      filename: 'Bradesco_Fatura.pdf',
      bytes: faturaBytes,
      categories: store.categories,
      existingTransactions: store.transactions,
    );
    expect(faturaParsed.sourceLabel, 'Bradesco (PDF)');
    expect(faturaParsed.detectedAccountId, 'acc_bradesco');
    expect(faturaParsed.items.length, 7);
    expect(
      faturaParsed.items.every(
        (i) => i.type == 'despesa' && i.paymentMethod == 'Crédito',
      ),
      isTrue,
    );
    expect(
      faturaParsed.items.any((i) => i.description.contains('PAGTO ANTECIPADO')),
      isFalse,
    );
    expect(
      faturaParsed.items
          .firstWhere((i) => i.description.contains('IFD*iFood'))
          .suggestedCategory
          .name,
      'Alimentação',
    );
    expect(
      faturaParsed.items
          .firstWhere((i) => i.description.contains('99 RIDE'))
          .suggestedCategory
          .name,
      'Transporte',
    );
    expect(
      faturaParsed.items
          .firstWhere((i) => i.description.contains('SPOTIFY'))
          .suggestedCategory
          .name,
      'Assinaturas',
    );
    expect(
      faturaParsed.items
          .firstWhere((i) => i.description.contains('DROGA1000'))
          .suggestedCategory
          .name,
      'Saúde',
    );
    final samsung = faturaParsed.items.firstWhere(
      (i) => i.description.contains('SAMSUNG'),
    );
    expect(samsung.amount, closeTo(357.00, 0.001));
    expect(samsung.date, DateTime(2026, 9, 22, 12));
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

  test('LotusThemeController persists and toggles Light/Dark/System modes',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final ctrl = LotusThemeController(prefs);
    expect(ctrl.themeMode, ThemeMode.dark);

    await ctrl.toggleLightDark(Brightness.dark);
    expect(ctrl.themeMode, ThemeMode.light);

    final reloaded = LotusThemeController(prefs);
    expect(reloaded.themeMode, ThemeMode.light);

    await reloaded.setThemeMode(ThemeMode.system);
    expect(LotusThemeController(prefs).themeMode, ThemeMode.system);
  });

  test(
      'LotusStore handles transfers, credit cards, invoice closing day, and bill payment',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
      autoSeedDemo: true,
    );
    await store.init();
    await store.clearAllTransactions();

    final card = LotusCreditCard(
      id: 'card_nu',
      name: 'Nubank',
      bankName: 'Nubank',
      color: const Color(0xFF820AD1),
      creditLimit: 5000,
      closingDay: 20,
      dueDay: 1,
      linkedAccountId: 'acc_inter',
    );
    await store.saveCreditCard(card);

    // Canonical due-month convention (closingDay: 20, dueDay: 1 -> dueDay < closingDay):
    // Purchase on Dec 10 closes Dec 20 and is due Jan 1, 2027 -> billMonth 2027-01
    final janBill = card.invoiceMonthForPurchase(DateTime(2026, 12, 10));
    expect(janBill, DateTime(2027, 1, 1));
    expect(card.closingDateForBillMonth(janBill), DateTime(2026, 12, 20));
    expect(card.dueDateForBillMonth(janBill), DateTime(2027, 1, 1));
    // Purchase on/after closing day (Dec 22) closes Jan 20 and is due Feb 1 -> billMonth 2027-02
    final febBill = card.invoiceMonthForPurchase(DateTime(2026, 12, 22));
    expect(febBill, DateTime(2027, 2, 1));

    final food = store.categoriesByType('despesa').first;
    await store.addTransaction(
      type: 'despesa',
      amount: 600,
      category: food,
      description: 'Jantar Especial',
      date: DateTime(2026, 12, 10),
      paymentMethod: 'Crédito',
      isRecurring: false,
      creditCardId: card.id,
    );

    expect(store.billTotalForCard(card.id, DateTime(2027, 1, 1)), 600);
    expect(store.usedLimitForCard(card.id), 600);
    expect(store.availableLimitForCard(card.id), 4400);
    // Dedicated credit purchase doesn't debit checking account until bill is paid
    expect(store.balanceForAccount('acc_inter'), 0);

    // Pay credit card bill from Inter account
    final paid = await store.payCreditCardBill(
      cardId: card.id,
      billMonth: DateTime(2027, 1, 1),
      sourceAccountId: 'acc_inter',
    );
    expect(paid, 600);
    expect(store.isCardBillPaid(card.id, DateTime(2027, 1, 1)), isTrue);
    expect(store.usedLimitForCard(card.id), 0);
    expect(store.balanceForAccount('acc_inter'), -600);

    // Transfer between accounts does not inflate monthly income/expense
    await store.addTransfer(
      fromAccountId: 'acc_inter',
      toAccountId: 'acc_mp',
      amount: 250,
      date: DateTime(2026, 12, 11),
    );
    expect(store.balanceForAccount('acc_inter'), -850);
    expect(store.balanceForAccount('acc_mp'), 250);
    expect(store.monthlyTotal(DateTime(2026, 12, 1), 'despesa'), 600);
    expect(store.monthlyTotal(DateTime(2026, 12, 1), 'receita'), 0);
  });

  test('PluggyOpenFinanceService authenticates, auto-discovers items, and syncs without duplicates',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
      autoSeedDemo: true,
    );
    await store.init();
    await store.clearAllTransactions();

    final mockClient = MockClient((request) async {
      final path = request.url.path;
      if (path == '/auth') {
        return http.Response(jsonEncode({'apiKey': 'mock_api_key'}), 200);
      }
      if (path == '/v2/items') {
        return http.Response(
          jsonEncode({
            'results': [
              {
                'id': 'item_nu_1',
                'status': 'UPDATED',
                'connector': {'name': 'Nubank'},
              },
            ],
          }),
          200,
        );
      }
      if (path == '/items/item_nu_1') {
        return http.Response(
          jsonEncode({
            'id': 'item_nu_1',
            'status': 'UPDATED',
            'connector': {'name': 'Nubank'},
          }),
          200,
        );
      }
      if (path == '/accounts') {
        return http.Response(
          jsonEncode({
            'results': [
              {
                'id': 'ext_bank_1',
                'type': 'BANK',
                'subtype': 'CHECKING_ACCOUNT',
                'name': 'Conta Nubank',
                'balance': 2450.75,
              },
              {
                'id': 'ext_card_1',
                'type': 'CREDIT',
                'subtype': 'CREDIT_CARD',
                'name': 'Nubank Ultravioleta',
                'balance': 820.40,
                'number': '****1234',
                'creditData': {
                  'creditLimit': 12000,
                  'brand': 'Mastercard',
                  'balanceCloseDate': '2026-12-24T00:00:00.000Z',
                  'balanceDueDate': '2027-01-01T00:00:00.000Z',
                },
              },
            ],
          }),
          200,
        );
      }
      if (path == '/v2/transactions') {
        final accId = request.url.queryParameters['accountId'];
        if (accId == 'ext_bank_1') {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'id': 'ext_tx_1',
                  'type': 'DEBIT',
                  'amount': -49.90,
                  'description': 'IFOOD *RESTAURANTE',
                  'date': '2026-12-08T12:00:00.000Z',
                },
                {
                  'id': 'ext_tx_noise_invest',
                  'type': 'CREDIT',
                  'amount': 2749.00,
                  'category': 'Investments',
                  'description': 'RESGATE AUTOMATICO INVEST FACIL',
                  'date': '2026-12-08T12:05:00.000Z',
                },
                {
                  'id': 'ext_tx_noise_same_person',
                  'type': 'CREDIT',
                  'amount': 500.00,
                  'category': 'Same person transfer',
                  'description': 'TRANSF ENTRE CONTAS PROPRIAS',
                  'date': '2026-12-08T12:10:00.000Z',
                },
                {
                  'id': 'ext_tx_noise_bill_pay',
                  'type': 'DEBIT',
                  'amount': -1800.00,
                  'category': 'Credit card payment',
                  'description': 'PAGTO CARTAO CREDITO BRADESCARD',
                  'date': '2026-12-08T12:15:00.000Z',
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'results': [
              {
                'id': 'ext_tx_2',
                'type': 'DEBIT',
                'amount': 120.00,
                'description': 'UBER *TRIP',
                'date': '2026-12-09T18:00:00.000Z',
              },
              {
                'id': 'ext_tx_noise_card_credit',
                'type': 'CREDIT',
                'amount': -1800.00,
                'description': 'PAG BOLETO RECEBIDO',
                'date': '2026-12-09T18:05:00.000Z',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final service = PluggyOpenFinanceService(prefs: prefs, client: mockClient);
    await service.saveConfig(
      const OpenFinanceConfig(
        clientId: 'client_123',
        clientSecret: 'secret_456',
      ),
    );

    final firstSync = await store.syncWithPluggy(service);
    expect(firstSync.accountsSynced, 1);
    expect(firstSync.cardsSynced, 1);
    expect(firstSync.transactionsImported, 2);
    expect(firstSync.skippedDuplicates, 0);
    expect(store.hasOpenFinanceAccounts, isTrue);

    // Second sync should skip both existing transactions as duplicates
    final secondSync = await store.syncWithPluggy(service);
    expect(secondSync.transactionsImported, 0);
    expect(secondSync.skippedDuplicates, 2);
  });

  test('New accounts start 100% clean by default and support real balance reconciliation',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
    );
    await store.init();

    // Clean start: 1 default Carteira account, zero fake transactions/cards/goals
    expect(store.accounts.length, 1);
    expect(store.accounts.first.name, 'Carteira');
    expect(store.transactions, isEmpty);
    expect(store.creditCards, isEmpty);
    expect(store.goals, isEmpty);

    // Adjust real balance to R$ 1.245,80
    await store.adjustAccountBalance(store.accounts.first.id, 1245.80);
    expect(store.balanceForAccount(store.accounts.first.id), closeTo(1245.80, 0.01));
    expect(store.totalBalance, closeTo(1245.80, 0.01));
  });

  test(
      'Open Finance multi-bank sync reconciles official bills, preserves card refunds, infers bank names and computes dynamic limit',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = LotusStore(
      repository: LocalLotusRepository(prefs),
      prefs: prefs,
    );
    await store.init();

    final service = PluggyOpenFinanceService(prefs: prefs);
    final payload = service.parseBackendSyncResponse(
      body: <String, dynamic>{
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'item_mp_1',
            'connectorName': 'MeuPluggy',
            'institutionName': 'Banco Bradesco',
            'status': 'UPDATED',
            'accountCount': 1,
            'cardCount': 1,
          },
          <String, dynamic>{
            'id': 'item_nu_2',
            'connectorName': 'Nubank',
            'institutionName': 'Nubank',
            'status': 'UPDATED',
            'accountCount': 1,
            'cardCount': 0,
          },
        ],
        'accounts': <Map<String, dynamic>>[
          // Put credit card BEFORE checking account to verify 2-pass linking!
          <String, dynamic>{
            'id': 'ext_visa_1',
            'itemId': 'item_mp_1',
            'type': 'CREDIT',
            'subtype': 'CREDIT_CARD',
            'name': 'VISA PLATINUM',
            'institutionName': 'Banco Bradesco',
            'balance': 0.0,
            'number': '****4421',
            'creditData': <String, dynamic>{
              'creditLimit': 8800.0,
              'brand': 'VISA',
            },
          },
          <String, dynamic>{
            'id': 'ext_brad_chk',
            'itemId': 'item_mp_1',
            'type': 'BANK',
            'subtype': 'CHECKING_ACCOUNT',
            'name': 'Banco Bradesco',
            'institutionName': 'Banco Bradesco',
            'balance': 0.0,
            'itemInvestmentBalance': 1520.40,
          },
          <String, dynamic>{
            'id': 'ext_nu_chk',
            'itemId': 'item_nu_2',
            'type': 'BANK',
            'subtype': 'CHECKING_ACCOUNT',
            'name': 'Conta Nubank',
            'institutionName': 'Nubank',
            'balance': 3100.00,
          },
        ],
        'bills': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'bill_dec_2026',
            'pluggyAccountId': 'ext_visa_1',
            'dueDate': '2026-12-10T00:00:00.000Z',
            'billClosingDate': '2026-11-25T00:00:00.000Z',
            'totalAmount': 482.63,
            'minimumPaymentAmount': 120.0,
            'payments': <dynamic>[],
          },
        ],
        'transactions': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'tx_card_1',
            'pluggyAccountId': 'ext_visa_1',
            'pluggyBillId': 'bill_dec_2026',
            'type': 'DEBIT',
            'amount': 500.00,
            'description': 'SUPERMERCADO EXTRA',
            'date': '2026-11-18T12:00:00.000Z',
          },
          <String, dynamic>{
            'id': 'tx_card_refund',
            'pluggyAccountId': 'ext_visa_1',
            'pluggyBillId': 'bill_dec_2026',
            'type': 'CREDIT',
            'amount': -50.00,
            'description': 'ESTORNO UBER *TRIP',
            'date': '2026-11-20T12:00:00.000Z',
          },
          <String, dynamic>{
            'id': 'tx_card_pay_noise',
            'pluggyAccountId': 'ext_visa_1',
            'pluggyBillId': 'bill_dec_2026',
            'type': 'CREDIT',
            'amount': -482.63,
            'description': 'PAGTO ANTECIPADO PIX',
            'date': '2026-12-09T12:00:00.000Z',
          },
        ],
        'investments': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'inv_1',
            'itemId': 'item_mp_1',
            'name': 'Invest Fácil Bradesco',
            'balance': 1520.40,
          },
        ],
        'warnings': <String>[],
        'diagnostics': <String, dynamic>{'billsCount': 1},
      },
      existingAccounts: store.accounts,
      existingCards: store.creditCards,
      categories: store.categories,
    );

    expect(payload.items.length, 2);
    expect(payload.accounts.length, 2);
    expect(payload.creditCards.length, 1);

    final visaCard = payload.creditCards.first;
    expect(visaCard.bankName, 'Banco Bradesco');
    expect(visaCard.linkedAccountId, 'acc_of_ext_brad_chk');
    expect(visaCard.closingDay, 25);
    expect(visaCard.dueDay, 10);
    expect(visaCard.officialBills['2026-12']?.totalAmount, closeTo(482.63, 0.01));

    // Card bill payment excluded, refund preserved as 'estorno_cartao'
    expect(payload.transactions.length, 2);
    final refundTx =
        payload.transactions.firstWhere((t) => t.id == 'tx_of_tx_card_refund');
    expect(refundTx.type, 'estorno_cartao');
    expect(refundTx.billMonth, '2026-12');

    // Linked automatic investment captured on Bradesco checking account
    final bradAcc =
        payload.accounts.firstWhere((a) => a.id == 'acc_of_ext_brad_chk');
    expect(bradAcc.linkedInvestmentBalance, closeTo(1520.40, 0.01));

    // Persist into store & verify official bill total + net items + dynamic used limit
    for (final a in payload.accounts) {
      await store.saveAccount(a);
    }
    for (final c in payload.creditCards) {
      await store.saveCreditCard(c);
    }
    for (final t in payload.transactions) {
      await store.repository.saveTransaction(t);
    }
    await store.init();

    final summary = store.cardBillSummary(
      store.creditCardById(visaCard.id)!,
      DateTime(2026, 12, 1),
    );
    expect(summary.hasOfficialBill, isTrue);
    expect(summary.totalAmount, closeTo(482.63, 0.01));
    expect(summary.calculatedItemsTotal, closeTo(450.00, 0.01));
    // Dynamic used limit falls back to unpaid card transactions (450.00) when Pluggy balance is 0!
    expect(summary.usedLimit, closeTo(450.00, 0.01));
    expect(summary.availableLimit, closeTo(8350.00, 0.01));
    // Refund reduces net monthly expense instead of inflating income
    expect(store.monthlyTotal(DateTime(2026, 11, 1), 'despesa'), closeTo(450.00, 0.01));
    expect(store.monthlyTotal(DateTime(2026, 11, 1), 'receita'), 0.0);
  });
}
