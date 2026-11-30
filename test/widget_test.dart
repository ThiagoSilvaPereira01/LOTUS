import 'package:flutter_test/flutter_test.dart';
import 'package:lotus/data/lotus_repository.dart';
import 'package:lotus/main.dart';
import 'package:lotus/models/lotus_transaction.dart';
import 'package:lotus/state/lotus_store.dart';
import 'package:lotus/utils/lotus_csv.dart';
import 'package:lotus/utils/lotus_formatters.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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

    // 6-month trend always returns 6 points ending in currentMonth
    final points = store.sixMonthCashflow(currentMonth);
    expect(points.length, 6);
    expect(points.last.month.month, currentMonth.month);
    expect(points.last.income, greaterThan(0));
    expect(points.last.expense, greaterThan(0));

    // Seeded recurring items (Salário, Aluguel, Streaming) should be pending next month
    final pendingNext = store.pendingRecurringForMonth(nextMonth);
    expect(pendingNext.length, 3);

    final appliedCount = await store.applyPendingRecurringForMonth(nextMonth);
    expect(appliedCount, 3);
    expect(store.pendingRecurringForMonth(nextMonth), isEmpty);

    // Calling again is idempotent (0 duplicates)
    expect(await store.applyPendingRecurringForMonth(nextMonth), 0);
  });

  testWidgets(
      'LotusApp supports 6-month chart, recurring 1-tap apply, 3x Crédito, edit, and CSV',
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

    // Home renders branding, balance card, and 6-month evolution chart
    expect(find.text('LOTUS'), findsOneWidget);
    expect(find.text('Saldo atual'), findsOneWidget);
    expect(find.text('Evolução (6 meses)'), findsOneWidget);

    // Navigate forward 1 month -> pending recurring banner appears -> Apply in 1 tap
    await tester.tap(find.byTooltip('Próximo mês'));
    await tester.pumpAndSettle();
    expect(find.text('3 conta(s) fixa(s) pendente(s)'), findsOneWidget);
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    expect(find.text('3 conta(s) fixa(s) pendente(s)'), findsNothing);

    // Navigate back to current month
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pumpAndSettle();

    // Toggle hideBalance with eye icon
    await tester.tap(find.byIcon(Icons.visibility_rounded));
    await tester.pumpAndSettle();
    expect(find.text('R\$ ••••••'), findsOneWidget);

    // Open Quick-Add Bottom Sheet and add a 3x Crédito purchase
    await tester.tap(find.byIcon(Icons.add_rounded));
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

    // Verify 1/3 installment badge appears and tap to edit it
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

    // Switch to Extrato and test CSV export button
    await tester.tap(find.text('Extrato'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Exportar CSV'));
    await tester.pumpAndSettle();

    // Switch to Limites
    await tester.tap(find.text('Limites'));
    await tester.pumpAndSettle();
    expect(find.text('Orçamento total do mês'), findsOneWidget);
  });
}
