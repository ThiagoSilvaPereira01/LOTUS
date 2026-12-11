import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/lotus_repository.dart';
import '../models/lotus_account.dart';
import '../models/lotus_category.dart';
import '../models/lotus_credit_card.dart';
import '../models/lotus_goal.dart';
import '../models/lotus_transaction.dart';
import '../services/pluggy_open_finance_service.dart';
import '../utils/bank_statement_parser.dart';
import '../utils/lotus_formatters.dart';

class CategoryChartSlice {
  const CategoryChartSlice({
    required this.name,
    required this.icon,
    required this.amount,
    required this.color,
  });

  final String name;
  final String icon;
  final double amount;
  final Color color;
}

class MonthlyCashflowPoint {
  const MonthlyCashflowPoint({
    required this.month,
    required this.income,
    required this.expense,
  });

  final DateTime month;
  final double income;
  final double expense;
}

class UpcomingCreditBill {
  const UpcomingCreditBill({
    required this.month,
    required this.amount,
    required this.itemCount,
  });

  final DateTime month;
  final double amount;
  final int itemCount;
}

class AccountBalanceSummary {
  const AccountBalanceSummary({
    required this.account,
    required this.balance,
    required this.transactionCount,
  });

  final LotusAccount account;
  final double balance;
  final int transactionCount;
}

enum CreditBillStatus { open, closed, paid }

class CreditCardBillSummary {
  const CreditCardBillSummary({
    required this.card,
    required this.billMonth,
    required this.transactions,
    required this.totalAmount,
    required this.usedLimit,
    required this.availableLimit,
    required this.status,
    required this.dueDate,
    required this.closingDate,
    this.officialTotalAmount,
    this.calculatedItemsTotal = 0.0,
    this.minimumPayment,
  });

  final LotusCreditCard card;
  final DateTime billMonth;
  final List<LotusTransaction> transactions;
  final double totalAmount;
  final double usedLimit;
  final double availableLimit;
  final CreditBillStatus status;
  final DateTime dueDate;
  final DateTime closingDate;
  final double? officialTotalAmount;
  final double calculatedItemsTotal;
  final double? minimumPayment;

  bool get hasOfficialBill => officialTotalAmount != null;

  double get limitUsageRatio => card.creditLimit > 0
      ? (usedLimit / card.creditLimit).clamp(0.0, 1.0)
      : 0.0;
}

/// Central App State for Lotus 2.0 (Accounts, Credit Cards, Bills, Categories,
/// Transactions, Transfers, Goals, and Open Finance).
class LotusStore extends ChangeNotifier {
  LotusStore({
    required this.repository,
    required this.prefs,
    this.autoSeedDemo = false,
  });

  final LotusRepository repository;
  final SharedPreferences prefs;
  final bool autoSeedDemo;

  static const String _hideBalanceKey = 'lotus_hide_balance';
  static const String _userNameKey = 'lotus_user_name';
  static const String _seededKey = 'lotus_initial_seed_v1';
  static const String _goalsSeededKey = 'lotus_goals_seed_v1';
  static const String _cardsSeededKey = 'lotus_cards_seed_v2';

  bool _hideBalance = false;
  String _userName = 'Você';
  bool _isLoading = true;
  List<LotusAccount> _accounts = <LotusAccount>[];
  List<LotusCreditCard> _creditCards = <LotusCreditCard>[];
  List<LotusCategory> _categories = <LotusCategory>[];
  List<LotusTransaction> _transactions = <LotusTransaction>[];
  List<LotusGoal> _goals = <LotusGoal>[];

  bool get hideBalance => _hideBalance;
  String get userName => _userName;
  bool get isLoading => _isLoading;
  bool get isCloudSynced => repository.isCloudSynced;
  List<LotusAccount> get accounts => List.unmodifiable(_accounts);
  List<LotusCreditCard> get creditCards => List.unmodifiable(_creditCards);
  List<LotusCategory> get categories => List.unmodifiable(_categories);
  List<LotusTransaction> get transactions => List.unmodifiable(_transactions);
  List<LotusGoal> get goals => List.unmodifiable(_goals);

  bool get hasOpenFinanceAccounts =>
      _accounts.any((a) => a.isOpenFinanceLinked) ||
      _creditCards.any((c) => c.isOpenFinanceLinked);

  Future<void> init() async {
    _isLoading = true;
    notifyListeners();

    _hideBalance = prefs.getBool(_hideBalanceKey) ?? false;
    _userName = prefs.getString(_userNameKey) ?? 'Você';

    _accounts = await repository.loadAccounts();
    _creditCards = await repository.loadCreditCards();
    _categories = await repository.loadCategories();
    _transactions = await repository.loadTransactions();
    _goals = await repository.loadGoals();

    if (_accounts.isEmpty) {
      if (autoSeedDemo) {
        await _seedDefaultAccounts();
      } else {
        await _seedMinimalCleanAccount();
      }
    }
    if (_categories.isEmpty) {
      await _seedDefaultCategories();
    }

    if (autoSeedDemo) {
      final cardsSeeded = prefs.getBool(_cardsSeededKey) ?? false;
      if (!cardsSeeded && _creditCards.isEmpty) {
        await _seedDefaultCreditCards();
        await prefs.setBool(_cardsSeededKey, true);
      }

      final alreadySeeded = prefs.getBool(_seededKey) ?? false;
      if (!alreadySeeded && _transactions.isEmpty) {
        await seedSampleTransactions();
        await prefs.setBool(_seededKey, true);
      }

      final goalsSeeded = prefs.getBool(_goalsSeededKey) ?? false;
      if (!goalsSeeded && _goals.isEmpty) {
        await _seedDefaultGoals();
        await prefs.setBool(_goalsSeededKey, true);
      }
    }

    _sortTransactions();
    _isLoading = false;
    notifyListeners();
  }

  Future<void> toggleHideBalance() async {
    _hideBalance = !_hideBalance;
    await prefs.setBool(_hideBalanceKey, _hideBalance);
    notifyListeners();
  }

  Future<void> setUserName(String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return;
    _userName = cleaned;
    await prefs.setString(_userNameKey, cleaned);
    notifyListeners();
  }

  // -------------------------
  // Accounts (Banks / Wallets)
  // -------------------------

  LotusAccount accountById(String accountId) {
    for (final acc in _accounts) {
      if (acc.id == accountId) return acc;
    }
    if (_accounts.isNotEmpty) return _accounts.first;
    return const LotusAccount(
      id: 'acc_inter',
      name: 'Inter',
      icon: '🏦',
      color: Color(0xFFFF7A00),
    );
  }

  double balanceForAccount(String accountId) {
    final acc = accountById(accountId);
    if (acc.externalBalance != null) {
      return acc.externalBalance!;
    }
    final now = DateTime.now();
    final endOfCurrentMonth = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    var balance = acc.initialBalance;
    for (final t in _transactions) {
      if (t.date.isAfter(endOfCurrentMonth)) continue;

      if (t.isTransfer) {
        if (t.accountId == accountId) {
          balance -= t.amount;
        }
        if (t.transferToAccountId == accountId) {
          balance += t.amount;
        }
        continue;
      }

      // Dedicated credit card purchases sit on the card invoice until paid
      if (t.hasCreditCard) continue;

      if (t.accountId != accountId) continue;

      if (t.isIncome) {
        balance += t.amount;
      } else {
        // Includes 'despesa' and 'pagamento_fatura'
        balance -= t.amount;
      }
    }
    return balance;
  }

  List<AccountBalanceSummary> get accountSummaries {
    final now = DateTime.now();
    final endOfCurrentMonth = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    return _accounts.map((acc) {
      var count = 0;
      for (final t in _transactions) {
        if (t.date.isAfter(endOfCurrentMonth)) continue;
        if (t.accountId == acc.id || t.transferToAccountId == acc.id) {
          count++;
        }
      }
      return AccountBalanceSummary(
        account: acc,
        balance: balanceForAccount(acc.id),
        transactionCount: count,
      );
    }).toList();
  }

  Future<void> saveAccount(LotusAccount account) async {
    final idx = _accounts.indexWhere((a) => a.id == account.id);
    if (idx >= 0) {
      _accounts[idx] = account;
    } else {
      _accounts.add(account);
    }
    notifyListeners();
    await repository.saveAccount(account);
  }

  Future<bool> deleteAccount(String accountId) async {
    if (_accounts.length <= 1) return false;
    _accounts.removeWhere((a) => a.id == accountId);
    notifyListeners();
    await repository.deleteAccount(accountId);
    return true;
  }

  /// Reconciles an account so its displayed balance equals [realBalance]
  /// exactly by adjusting `initialBalance` (and clearing stale externalBalance
  /// if overridden manually).
  Future<void> adjustAccountBalance(
    String accountId,
    double realBalance,
  ) async {
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx < 0) return;
    final acc = _accounts[idx];
    final currentDisplayed = balanceForAccount(accountId);
    final diff = realBalance - currentDisplayed;
    final updated = acc.copyWith(
      initialBalance: acc.initialBalance + diff,
      clearExternalBalance: true,
    );
    _accounts[idx] = updated;
    notifyListeners();
    await repository.saveAccount(updated);
  }

  /// Creates an internal transfer between two accounts without inflating
  /// monthly income/expense analytics.
  Future<void> addTransfer({
    required String fromAccountId,
    required String toAccountId,
    required double amount,
    required DateTime date,
    String description = '',
  }) async {
    if (fromAccountId == toAccountId || amount <= 0) return;
    final fromName = accountById(fromAccountId).name;
    final toName = accountById(toAccountId).name;
    final desc = description.trim().isEmpty
        ? 'Transferência $fromName → $toName'
        : description.trim();

    final tx = LotusTransaction(
      id: 'tx_tr_${DateTime.now().microsecondsSinceEpoch}',
      type: 'transferencia',
      amount: amount,
      categoryId: 'cat_transferencia',
      categoryName: 'Transferência',
      categoryIcon: '🔁',
      categoryColor: const Color(0xFF6366F1),
      description: desc,
      date: date,
      paymentMethod: 'Transferência',
      isRecurring: false,
      accountId: fromAccountId,
      transferToAccountId: toAccountId,
    );

    _transactions.insert(0, tx);
    _sortTransactions();
    notifyListeners();
    await repository.saveTransaction(tx);
  }

  // -------------------------
  // Credit Cards & Bills (Faturas)
  // -------------------------

  LotusCreditCard? creditCardById(String? cardId) {
    if (cardId == null || cardId.isEmpty) return null;
    for (final c in _creditCards) {
      if (c.id == cardId) return c;
    }
    return null;
  }

  Future<void> saveCreditCard(LotusCreditCard card) async {
    final idx = _creditCards.indexWhere((c) => c.id == card.id);
    if (idx >= 0) {
      _creditCards[idx] = card;
    } else {
      _creditCards.add(card);
    }
    notifyListeners();
    await repository.saveCreditCard(card);
  }

  Future<void> deleteCreditCard(String cardId) async {
    _creditCards.removeWhere((c) => c.id == cardId);
    notifyListeners();
    await repository.deleteCreditCard(cardId);
  }

  List<LotusTransaction> transactionsForCardBill(
    String cardId,
    DateTime billMonth,
  ) {
    final key = LotusCreditCard.billMonthKey(billMonth);
    final card = creditCardById(cardId);
    return _transactions.where((t) {
      if (t.creditCardId != cardId) return false;
      if (!t.isExpense && !t.isCreditRefund) return false;
      if (t.billMonth != null && t.billMonth!.isNotEmpty) {
        return t.billMonth == key;
      }
      if (card != null) {
        return LotusCreditCard.billMonthKey(
              card.invoiceMonthForPurchase(t.date),
            ) ==
            key;
      }
      return t.date.year == billMonth.year && t.date.month == billMonth.month;
    }).toList();
  }

  double _netItemsTotal(List<LotusTransaction> items) {
    var net = 0.0;
    for (final t in items) {
      if (t.isCreditRefund) {
        net -= t.amount;
      } else {
        net += t.amount;
      }
    }
    return net < 0 ? 0.0 : net;
  }

  double billTotalForCard(String cardId, DateTime billMonth) {
    final card = creditCardById(cardId);
    final key = LotusCreditCard.billMonthKey(billMonth);
    final official = card?.officialBills[key];
    final itemsTotal = _netItemsTotal(transactionsForCardBill(cardId, billMonth));
    if (official != null && official.totalAmount > 0) {
      return official.totalAmount;
    }
    return itemsTotal;
  }

  double usedLimitForCard(String cardId) {
    final card = creditCardById(cardId);
    if (card?.externalUsedLimit != null && card!.externalUsedLimit! > 0) {
      return card.externalUsedLimit!;
    }
    var used = 0.0;
    for (final t in _transactions) {
      if (t.creditCardId != cardId || t.isPaid) continue;
      if (t.isExpense) {
        used += t.amount;
      } else if (t.isCreditRefund) {
        used -= t.amount;
      }
    }
    if (used <= 0 && card != null && card.officialBills.isNotEmpty) {
      for (final b in card.officialBills.values) {
        if (!b.isPaid && b.totalAmount > 0) {
          used += b.totalAmount;
        }
      }
    }
    return used < 0 ? 0.0 : used;
  }

  double availableLimitForCard(String cardId) {
    final card = creditCardById(cardId);
    if (card == null) return 0.0;
    return (card.creditLimit - usedLimitForCard(cardId))
        .clamp(0.0, double.infinity);
  }

  bool isCardBillPaid(String cardId, DateTime billMonth) {
    final card = creditCardById(cardId);
    final official = card?.officialBills[LotusCreditCard.billMonthKey(billMonth)];
    if (official != null && official.isPaid) return true;
    final items = transactionsForCardBill(cardId, billMonth);
    if (items.isEmpty) return false;
    return items.every((t) => t.isPaid);
  }

  CreditCardBillSummary cardBillSummary(
    LotusCreditCard card,
    DateTime billMonth,
  ) {
    final key = LotusCreditCard.billMonthKey(billMonth);
    final official = card.officialBills[key];
    final items = transactionsForCardBill(card.id, billMonth);
    final calculatedItemsTotal = _netItemsTotal(items);
    final total = (official != null && official.totalAmount > 0)
        ? official.totalAmount
        : calculatedItemsTotal;
    final used = usedLimitForCard(card.id);
    final available =
        (card.creditLimit - used).clamp(0.0, double.infinity);
    final closing = official?.closingDate ?? card.closingDateForBillMonth(billMonth);
    final due = official?.dueDate ?? card.dueDateForBillMonth(billMonth);
    final now = DateTime.now();

    CreditBillStatus status;
    if ((official != null && official.isPaid) ||
        (items.isNotEmpty && items.every((t) => t.isPaid))) {
      status = CreditBillStatus.paid;
    } else if (now.isAfter(closing)) {
      status = CreditBillStatus.closed;
    } else {
      status = CreditBillStatus.open;
    }

    return CreditCardBillSummary(
      card: card,
      billMonth: billMonth,
      transactions: items,
      totalAmount: total,
      usedLimit: used,
      availableLimit: available,
      status: status,
      dueDate: due,
      closingDate: closing,
      officialTotalAmount:
          (official != null && official.totalAmount > 0)
              ? official.totalAmount
              : null,
      calculatedItemsTotal: calculatedItemsTotal,
      minimumPayment: official?.minimumPayment,
    );
  }

  double get totalOpenCreditBills {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month, 1);
    var total = 0.0;
    for (final card in _creditCards) {
      final monthsToCheck = <DateTime>{
        currentMonth,
        card.currentOpenBillMonth(now),
      };
      for (final m in monthsToCheck) {
        final summary = cardBillSummary(card, m);
        if (summary.status != CreditBillStatus.paid) {
          total += summary.totalAmount;
        }
      }
    }
    return total;
  }

  /// Marks all items in [cardId]'s [billMonth] invoice as paid and records a
  /// settlement debit (`pagamento_fatura`) against [sourceAccountId].
  Future<double> payCreditCardBill({
    required String cardId,
    required DateTime billMonth,
    required String sourceAccountId,
  }) async {
    final card = creditCardById(cardId);
    if (card == null) return 0.0;

    final unpaidItems = transactionsForCardBill(cardId, billMonth)
        .where((t) => !t.isPaid)
        .toList();
    if (unpaidItems.isEmpty) return 0.0;

    final total = _netItemsTotal(unpaidItems);
    final updatedItems = <LotusTransaction>[];

    for (final tx in unpaidItems) {
      final paidTx = tx.copyWith(isPaid: true);
      final idx = _transactions.indexWhere((t) => t.id == tx.id);
      if (idx >= 0) {
        _transactions[idx] = paidTx;
      }
      updatedItems.add(paidTx);
    }

    final paymentTx = LotusTransaction(
      id: 'tx_bill_${DateTime.now().microsecondsSinceEpoch}',
      type: 'pagamento_fatura',
      amount: total,
      categoryId: 'cat_fatura',
      categoryName: 'Fatura Cartão',
      categoryIcon: '💳',
      categoryColor: card.color,
      description:
          'Fatura ${card.name} (${LotusFormatters.formatMonthYear(billMonth)})',
      date: DateTime.now(),
      paymentMethod: 'Débito',
      isRecurring: false,
      accountId: sourceAccountId,
      billMonth: LotusCreditCard.billMonthKey(billMonth),
      isPaid: true,
    );

    _transactions.insert(0, paymentTx);
    _sortTransactions();
    notifyListeners();

    for (final tx in updatedItems) {
      await repository.saveTransaction(tx);
    }
    await repository.saveTransaction(paymentTx);
    return total;
  }

  // -------------------------
  // Open Finance (Meu Pluggy) Sync
  // -------------------------

  Future<OpenFinanceSyncResult> syncWithPluggy(
    PluggyOpenFinanceService service, {
    int daysBack = 180,
  }) async {
    final config = service.loadConfig();
    final payload = await service.fetchAll(
      config: config,
      existingAccounts: _accounts,
      existingCards: _creditCards,
      existingTransactions: _transactions,
      categories: _categories,
      daysBack: daysBack,
    );
    return _applyPluggyPayload(service, payload, daysBack: daysBack);
  }

  Future<OpenFinanceSyncResult> syncWithPluggyBackend(
    PluggyOpenFinanceService service, {
    String? newItemId,
    int daysBack = 180,
  }) async {
    final payload = await service.fetchAllViaBackend(
      existingAccounts: _accounts,
      existingCards: _creditCards,
      existingTransactions: _transactions,
      categories: _categories,
      newItemId: newItemId,
      daysBack: daysBack,
    );
    return _applyPluggyPayload(
      service,
      payload,
      daysBack: daysBack,
      pruneStaleOpenFinanceTx: true,
    );
  }

  /// Disconnects a specific Open Finance bank item and removes its synced
  /// accounts, credit cards, and Open Finance transactions locally & remotely.
  Future<void> disconnectOpenFinanceItem(
    PluggyOpenFinanceService service,
    String itemId, {
    bool purgeData = true,
  }) async {
    await service.disconnectItemViaBackend(itemId, purgeData: purgeData);
    if (!purgeData) return;

    final accIds = _accounts
        .where((a) => a.externalItemId == itemId)
        .map((a) => a.id)
        .toSet();
    final cardIds = _creditCards
        .where((c) => c.externalItemId == itemId)
        .map((c) => c.id)
        .toSet();

    for (final id in accIds) {
      if (_accounts.length > 1) {
        _accounts.removeWhere((a) => a.id == id);
        await repository.deleteAccount(id);
      }
    }
    for (final id in cardIds) {
      _creditCards.removeWhere((c) => c.id == id);
      await repository.deleteCreditCard(id);
    }

    final txToRemove = _transactions
        .where(
          (t) =>
              t.id.startsWith('tx_of_') &&
              (accIds.contains(t.accountId) ||
                  (t.creditCardId != null && cardIds.contains(t.creditCardId))),
        )
        .map((t) => t.id)
        .toList();

    for (final id in txToRemove) {
      _transactions.removeWhere((t) => t.id == id);
      await repository.deleteTransaction(id);
    }
    notifyListeners();
  }

  Future<OpenFinanceSyncResult> _applyPluggyPayload(
    PluggyOpenFinanceService service,
    PluggySyncedPayload payload, {
    int daysBack = 180,
    bool pruneStaleOpenFinanceTx = false,
  }) async {
    for (final acc in payload.accounts) {
      await saveAccount(acc);
    }
    for (final card in payload.creditCards) {
      await saveCreditCard(card);
    }

    var imported = 0;
    var skipped = payload.skippedDuplicates;
    var changed = false;

    if (pruneStaleOpenFinanceTx &&
        (payload.accounts.isNotEmpty || payload.creditCards.isNotEmpty)) {
      final validIds = payload.transactions.map((t) => t.id).toSet();
      final validExtIds = payload.transactions
          .map((t) => t.externalId)
          .whereType<String>()
          .toSet();
      final cutoff = DateTime.now().subtract(Duration(days: daysBack + 1));
      final stale = _transactions.where((existing) {
        if (!existing.id.startsWith('tx_of_')) return false;
        if (existing.date.isBefore(cutoff)) return false;
        final matchesId = validIds.contains(existing.id);
        final matchesExt = existing.externalId != null &&
            validExtIds.contains(existing.externalId);
        return !matchesId && !matchesExt;
      }).toList();

      for (final tx in stale) {
        _transactions.removeWhere((t) => t.id == tx.id);
        await repository.deleteTransaction(tx.id);
        changed = true;
      }
    }

    for (final tx in payload.transactions) {
      final existingIdx = _transactions.indexWhere(
        (existing) =>
            existing.id == tx.id ||
            (tx.externalId != null && existing.externalId == tx.externalId),
      );
      if (existingIdx >= 0) {
        final existing = _transactions[existingIdx];
        final needsRefresh = existing.type != tx.type ||
            existing.billMonth != tx.billMonth ||
            existing.isPaid != tx.isPaid ||
            existing.installmentTotal != tx.installmentTotal ||
            existing.creditCardId != tx.creditCardId ||
            existing.accountId != tx.accountId ||
            (existing.amount - tx.amount).abs() > 0.001;
        if (needsRefresh) {
          final refreshed = existing.copyWith(
            type: tx.type,
            amount: tx.amount,
            billMonth: tx.billMonth,
            isPaid: tx.isPaid,
            installmentNumber: tx.installmentNumber,
            installmentTotal: tx.installmentTotal,
            creditCardId: tx.creditCardId,
            accountId: tx.accountId,
          );
          _transactions[existingIdx] = refreshed;
          await repository.saveTransaction(refreshed);
          changed = true;
        }
        skipped++;
        continue;
      }
      _transactions.insert(0, tx);
      await repository.saveTransaction(tx);
      imported++;
      changed = true;
    }

    if (changed) {
      _sortTransactions();
      notifyListeners();
    }
    await service.markSyncedNow();

    return OpenFinanceSyncResult(
      accountsSynced: payload.accounts.length,
      cardsSynced: payload.creditCards.length,
      transactionsImported: imported,
      skippedDuplicates: skipped,
      warnings: payload.warnings,
      items: payload.items,
      diagnostics: payload.diagnostics,
      investmentsTotal: payload.investmentsTotal,
    );
  }

  // -------------------------
  // Transactions
  // -------------------------

  Future<void> addTransaction({
    required String type,
    required double amount,
    required LotusCategory category,
    required String description,
    required DateTime date,
    required String paymentMethod,
    required bool isRecurring,
    String accountId = 'acc_inter',
    String? creditCardId,
    int installments = 1,
  }) async {
    final cleanedDesc =
        description.trim().isEmpty ? category.name : description.trim();
    final card = creditCardById(creditCardId);
    final effectiveMethod = card != null ? 'Crédito' : paymentMethod;
    final canInstall = type == 'despesa' &&
        (effectiveMethod == 'Crédito' || card != null) &&
        installments > 1;
    final count = canInstall ? installments.clamp(2, 48) : 1;

    final firstBillMonth = card?.invoiceMonthForPurchase(date);

    if (count == 1) {
      final id = 'tx_${DateTime.now().microsecondsSinceEpoch}';
      final tx = LotusTransaction(
        id: id,
        type: type,
        amount: amount,
        categoryId: category.id,
        categoryName: category.name,
        categoryIcon: category.icon,
        categoryColor: category.color,
        description: cleanedDesc,
        date: date,
        paymentMethod: effectiveMethod,
        isRecurring: isRecurring,
        accountId: card?.linkedAccountId ?? accountId,
        creditCardId: card?.id,
        billMonth: firstBillMonth != null
            ? LotusCreditCard.billMonthKey(firstBillMonth)
            : null,
        isPaid: card == null,
      );

      _transactions.insert(0, tx);
      _sortTransactions();
      notifyListeners();
      await repository.saveTransaction(tx);
      return;
    }

    final baseTimestamp = DateTime.now().microsecondsSinceEpoch;
    final groupId = 'inst_$baseTimestamp';
    final parts = LotusFormatters.splitInstallmentAmounts(amount, count);
    final created = <LotusTransaction>[];

    for (var i = 0; i < count; i++) {
      final txDate = LotusFormatters.addMonthsClamped(date, i);
      final targetBillMonth = firstBillMonth != null
          ? LotusFormatters.changeMonth(firstBillMonth, i)
          : null;
      final tx = LotusTransaction(
        id: 'tx_${baseTimestamp}_${i + 1}',
        type: type,
        amount: parts[i],
        categoryId: category.id,
        categoryName: category.name,
        categoryIcon: category.icon,
        categoryColor: category.color,
        description: cleanedDesc,
        date: txDate,
        paymentMethod: effectiveMethod,
        isRecurring: false,
        accountId: card?.linkedAccountId ?? accountId,
        installmentGroupId: groupId,
        installmentNumber: i + 1,
        installmentTotal: count,
        creditCardId: card?.id,
        billMonth: targetBillMonth != null
            ? LotusCreditCard.billMonthKey(targetBillMonth)
            : null,
        isPaid: card == null,
      );
      created.add(tx);
      _transactions.insert(0, tx);
    }

    _sortTransactions();
    notifyListeners();

    for (final tx in created) {
      await repository.saveTransaction(tx);
    }
  }

  /// Batch-imports reviewed bank statement items from .PDF / .OFX / .CSV.
  Future<int> importParsedTransactions(
    List<ParsedBankTransaction> items, {
    String accountId = 'acc_inter',
  }) async {
    final selected = items.where((i) => i.selected && i.amount > 0).toList();
    if (selected.isEmpty) return 0;

    final baseTs = DateTime.now().microsecondsSinceEpoch;
    final created = <LotusTransaction>[];

    for (var i = 0; i < selected.length; i++) {
      final item = selected[i];
      final cat = item.suggestedCategory;
      final tx = LotusTransaction(
        id: 'tx_imp_${baseTs}_$i',
        type: item.type,
        amount: item.amount,
        categoryId: cat.id,
        categoryName: cat.name,
        categoryIcon: cat.icon,
        categoryColor: cat.color,
        description: item.description,
        date: item.date,
        paymentMethod: item.paymentMethod,
        isRecurring: false,
        accountId: accountId,
      );
      created.add(tx);
      _transactions.insert(0, tx);
    }

    _sortTransactions();
    notifyListeners();

    for (final tx in created) {
      await repository.saveTransaction(tx);
    }
    return created.length;
  }

  Future<void> updateTransaction({
    required LotusTransaction existing,
    required String type,
    required double amount,
    required LotusCategory category,
    required String description,
    required DateTime date,
    required String paymentMethod,
    required bool isRecurring,
    String? accountId,
    String? creditCardId,
    bool clearCreditCard = false,
  }) async {
    final card = clearCreditCard
        ? null
        : creditCardById(creditCardId ?? existing.creditCardId);
    final updated = existing.copyWith(
      type: type,
      amount: amount,
      categoryId: category.id,
      categoryName: category.name,
      categoryIcon: category.icon,
      categoryColor: category.color,
      description:
          description.trim().isEmpty ? category.name : description.trim(),
      date: date,
      paymentMethod: card != null ? 'Crédito' : paymentMethod,
      isRecurring: existing.isInstallment ? false : isRecurring,
      accountId: card?.linkedAccountId ?? accountId ?? existing.accountId,
      creditCardId: card?.id,
      billMonth: card != null
          ? LotusCreditCard.billMonthKey(card.invoiceMonthForPurchase(date))
          : null,
      clearCreditCard: clearCreditCard || card == null,
    );

    final idx = _transactions.indexWhere((t) => t.id == existing.id);
    if (idx >= 0) {
      _transactions[idx] = updated;
    } else {
      _transactions.insert(0, updated);
    }
    _sortTransactions();
    notifyListeners();
    await repository.saveTransaction(updated);
  }

  Future<void> deleteTransaction(String id) async {
    _transactions.removeWhere((t) => t.id == id);
    notifyListeners();
    await repository.deleteTransaction(id);
  }

  Future<void> deleteInstallmentGroup(String groupId) async {
    final toRemove = _transactions
        .where((t) => t.installmentGroupId == groupId)
        .map((t) => t.id)
        .toList();
    _transactions.removeWhere((t) => t.installmentGroupId == groupId);
    notifyListeners();
    for (final id in toRemove) {
      await repository.deleteTransaction(id);
    }
  }

  Future<void> clearAllTransactions() async {
    _transactions.clear();
    notifyListeners();
    await repository.clearAllTransactions();
  }

  // -------------------------
  // Categories
  // -------------------------

  Future<void> saveCategory(LotusCategory category) async {
    final idx = _categories.indexWhere((c) => c.id == category.id);
    if (idx >= 0) {
      _categories[idx] = category;
    } else {
      _categories.add(category);
    }
    notifyListeners();
    await repository.saveCategory(category);
  }

  Future<void> deleteCategory(String categoryId) async {
    _categories.removeWhere((c) => c.id == categoryId);
    notifyListeners();
    await repository.deleteCategory(categoryId);
  }

  List<LotusCategory> categoriesByType(String type) {
    return _categories.where((c) => c.type == type).toList();
  }

  // -------------------------
  // Goals (Caixinhas)
  // -------------------------

  double get totalGoalsSaved =>
      _goals.fold<double>(0.0, (sum, g) => sum + g.currentAmount);

  double get totalGoalsTarget =>
      _goals.fold<double>(0.0, (sum, g) => sum + g.targetAmount);

  Future<void> saveGoal(LotusGoal goal) async {
    final idx = _goals.indexWhere((g) => g.id == goal.id);
    if (idx >= 0) {
      _goals[idx] = goal;
    } else {
      _goals.add(goal);
    }
    notifyListeners();
    await repository.saveGoal(goal);
  }

  Future<void> deleteGoal(String goalId) async {
    _goals.removeWhere((g) => g.id == goalId);
    notifyListeners();
    await repository.deleteGoal(goalId);
  }

  /// Adds (or withdraws if negative) [delta] from a goal safely (>= 0).
  Future<void> contributeToGoal(String goalId, double delta) async {
    final idx = _goals.indexWhere((g) => g.id == goalId);
    if (idx < 0) return;
    final goal = _goals[idx];
    final nextAmount = (goal.currentAmount + delta).clamp(0.0, double.infinity);
    final updated = goal.copyWith(currentAmount: nextAmount);
    _goals[idx] = updated;
    notifyListeners();
    await repository.saveGoal(updated);
  }

  // -------------------------
  // Aggregations & Analytics
  // -------------------------

  /// Consolidated balance across all included accounts up to the end of current month.
  double get totalBalance {
    var total = 0.0;
    for (final acc in _accounts) {
      if (!acc.includeInTotal) continue;
      total += balanceForAccount(acc.id);
    }
    return total;
  }

  double monthlyTotal(DateTime month, String type) {
    var total = 0.0;
    for (final t in _transactions) {
      if (t.date.year == month.year && t.date.month == month.month) {
        if (t.type == type) {
          total += t.amount;
        } else if (type == 'despesa' && t.isCreditRefund) {
          total -= t.amount;
        }
      }
    }
    return total < 0 ? 0.0 : total;
  }

  List<LotusTransaction> latestTransactions([int limit = 5, DateTime? month]) {
    final Iterable<LotusTransaction> source;
    if (month != null) {
      source = _transactions.where(
        (t) => t.date.year == month.year && t.date.month == month.month,
      );
    } else {
      final now = DateTime.now();
      final endOfCurrentMonth =
          DateTime(now.year, now.month + 1, 0, 23, 59, 59);
      source = _transactions.where((t) => !t.date.isAfter(endOfCurrentMonth));
    }
    return List.unmodifiable(source.take(limit));
  }

  List<CategoryChartSlice> expenseSlicesForMonth(DateTime month) {
    final totals = <String, double>{};
    final icons = <String, String>{};
    final colors = <String, Color>{};

    for (final t in _transactions) {
      if (t.date.year == month.year &&
          t.date.month == month.month &&
          t.isExpense) {
        final key = t.categoryName.isNotEmpty ? t.categoryName : 'Outros';
        totals[key] = (totals[key] ?? 0.0) + t.amount;
        icons[key] = t.categoryIcon;
        colors[key] = t.categoryColor;
      }
    }

    final entries = totals.entries.toList()
      ..sort(
        (a, b) => b.value != a.value
            ? b.value.compareTo(a.value)
            : a.key.compareTo(b.key),
      );

    return entries
        .map(
          (e) => CategoryChartSlice(
            name: e.key,
            icon: icons[e.key] ?? '📌',
            amount: e.value,
            color: colors[e.key] ?? const Color(0xFF10B981),
          ),
        )
        .toList();
  }

  List<LotusTransaction> filterTransactions({
    required DateTime month,
    required String type,
    required String categoryName,
    required String searchQuery,
    String accountId = 'todas',
    String creditCardId = 'todos',
  }) {
    final normalizedType = type.toLowerCase().trim();
    final normalizedCategory = categoryName.trim();
    final query = searchQuery.toLowerCase().trim();

    return _transactions.where((t) {
      if (t.date.year != month.year || t.date.month != month.month) {
        return false;
      }
      if (normalizedType != 'todos' &&
          normalizedType.isNotEmpty &&
          t.type.toLowerCase() != normalizedType) {
        return false;
      }
      if (normalizedCategory != 'Todas' &&
          normalizedCategory.isNotEmpty &&
          t.categoryName != normalizedCategory) {
        return false;
      }
      if (accountId != 'todas' &&
          accountId.isNotEmpty &&
          t.accountId != accountId &&
          t.transferToAccountId != accountId) {
        return false;
      }
      if (creditCardId != 'todos' &&
          creditCardId.isNotEmpty &&
          t.creditCardId != creditCardId) {
        return false;
      }
      if (query.isNotEmpty) {
        final accName = accountById(t.accountId).name.toLowerCase();
        final cardName =
            creditCardById(t.creditCardId)?.name.toLowerCase() ?? '';
        final matchDesc = t.description.toLowerCase().contains(query);
        final matchCat = t.categoryName.toLowerCase().contains(query);
        final matchPay = t.paymentMethod.toLowerCase().contains(query);
        final matchAcc = accName.contains(query);
        final matchCard = cardName.contains(query);
        if (!matchDesc &&
            !matchCat &&
            !matchPay &&
            !matchAcc &&
            !matchCard) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  List<String> get filterCategoryOptions {
    final names = <String>{
      ..._categories.map((c) => c.name),
      ..._transactions.map((t) => t.categoryName),
    }..removeWhere((n) => n.isEmpty);
    final sorted = names.toList()..sort();
    return <String>['Todas', ...sorted];
  }

  double spentForCategory(LotusCategory category, DateTime month) {
    var total = 0.0;
    for (final t in _transactions) {
      if (t.date.year == month.year &&
          t.date.month == month.month &&
          t.isExpense &&
          (t.categoryId == category.id || t.categoryName == category.name)) {
        total += t.amount;
      }
    }
    return total;
  }

  double budgetProgress(double spent, double monthlyLimit) {
    if (monthlyLimit <= 0) return 0.0;
    return (spent / monthlyLimit).clamp(0.0, 1.0);
  }

  List<MonthlyCashflowPoint> sixMonthCashflow(DateTime anchorMonth) {
    return List<MonthlyCashflowPoint>.generate(6, (index) {
      final offset = index - 5;
      final month = LotusFormatters.changeMonth(anchorMonth, offset);
      return MonthlyCashflowPoint(
        month: month,
        income: monthlyTotal(month, 'receita'),
        expense: monthlyTotal(month, 'despesa'),
      );
    });
  }

  double savingsRateForMonth(DateTime month) {
    final income = monthlyTotal(month, 'receita');
    final expense = monthlyTotal(month, 'despesa');
    if (income <= 0) return 0.0;
    return (income - expense) / income;
  }

  CategoryChartSlice? topExpenseCategory(DateTime month) {
    final slices = expenseSlicesForMonth(month);
    return slices.isEmpty ? null : slices.first;
  }

  List<UpcomingCreditBill> upcomingCreditBills(
    DateTime anchorMonth, {
    int monthsAhead = 3,
  }) {
    return List<UpcomingCreditBill>.generate(monthsAhead, (index) {
      final month = LotusFormatters.changeMonth(anchorMonth, index + 1);
      final key = LotusCreditCard.billMonthKey(month);
      var total = 0.0;
      var count = 0;
      for (final tx in _transactions) {
        if (!tx.isExpense) continue;
        if (tx.hasCreditCard) {
          final matchesKey = tx.billMonth != null
              ? tx.billMonth == key
              : (tx.date.year == month.year && tx.date.month == month.month);
          if (matchesKey) {
            total += tx.amount;
            count++;
          }
        } else if (tx.paymentMethod == 'Crédito' &&
            tx.date.year == month.year &&
            tx.date.month == month.month) {
          total += tx.amount;
          count++;
        }
      }
      return UpcomingCreditBill(
        month: month,
        amount: total,
        itemCount: count,
      );
    });
  }

  // -------------------------
  // Recurring Bills
  // -------------------------

  String _recurringSignature(LotusTransaction tx) =>
      '${tx.type}|${tx.categoryId}|${tx.description.trim().toLowerCase()}';

  List<LotusTransaction> get recurringTemplates {
    final seen = <String>{};
    final result = <LotusTransaction>[];
    for (final tx in _transactions) {
      if (!tx.isRecurring || tx.isInstallment) continue;
      final sig = _recurringSignature(tx);
      if (seen.add(sig)) {
        result.add(tx);
      }
    }
    return List.unmodifiable(result);
  }

  bool isRecurringAppliedInMonth(LotusTransaction template, DateTime month) {
    final targetSig = _recurringSignature(template);
    return _transactions.any(
      (t) =>
          t.date.year == month.year &&
          t.date.month == month.month &&
          _recurringSignature(t) == targetSig,
    );
  }

  List<LotusTransaction> pendingRecurringForMonth(DateTime month) {
    return recurringTemplates
        .where((tpl) => !isRecurringAppliedInMonth(tpl, month))
        .toList();
  }

  Future<bool> applyRecurringTemplateToMonth(
    LotusTransaction template,
    DateTime month,
  ) async {
    if (isRecurringAppliedInMonth(template, month)) return false;

    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final day = template.date.day > lastDay ? lastDay : template.date.day;
    final targetDate = DateTime(
      month.year,
      month.month,
      day,
      template.date.hour,
      template.date.minute,
    );

    final clone = LotusTransaction(
      id: 'tx_${DateTime.now().microsecondsSinceEpoch}',
      type: template.type,
      amount: template.amount,
      categoryId: template.categoryId,
      categoryName: template.categoryName,
      categoryIcon: template.categoryIcon,
      categoryColor: template.categoryColor,
      description: template.description,
      date: targetDate,
      paymentMethod: template.paymentMethod,
      isRecurring: true,
      accountId: template.accountId,
      creditCardId: template.creditCardId,
      billMonth: template.hasCreditCard
          ? LotusCreditCard.billMonthKey(month)
          : null,
      isPaid: !template.hasCreditCard,
    );

    _transactions.insert(0, clone);
    _sortTransactions();
    notifyListeners();
    await repository.saveTransaction(clone);
    return true;
  }

  Future<int> applyPendingRecurringForMonth(DateTime month) async {
    final pending = pendingRecurringForMonth(month);
    if (pending.isEmpty) return 0;

    final baseTs = DateTime.now().microsecondsSinceEpoch;
    final created = <LotusTransaction>[];
    final lastDay = DateTime(month.year, month.month + 1, 0).day;

    for (var i = 0; i < pending.length; i++) {
      final tpl = pending[i];
      final day = tpl.date.day > lastDay ? lastDay : tpl.date.day;
      final tx = LotusTransaction(
        id: 'tx_${baseTs}_rec_$i',
        type: tpl.type,
        amount: tpl.amount,
        categoryId: tpl.categoryId,
        categoryName: tpl.categoryName,
        categoryIcon: tpl.categoryIcon,
        categoryColor: tpl.categoryColor,
        description: tpl.description,
        date: DateTime(
          month.year,
          month.month,
          day,
          tpl.date.hour,
          tpl.date.minute,
        ),
        paymentMethod: tpl.paymentMethod,
        isRecurring: true,
        accountId: tpl.accountId,
        creditCardId: tpl.creditCardId,
        billMonth:
            tpl.hasCreditCard ? LotusCreditCard.billMonthKey(month) : null,
        isPaid: !tpl.hasCreditCard,
      );
      created.add(tx);
      _transactions.insert(0, tx);
    }

    _sortTransactions();
    notifyListeners();
    for (final tx in created) {
      await repository.saveTransaction(tx);
    }
    return created.length;
  }

  // -------------------------
  // Initial Seeding
  // -------------------------

  Future<void> _seedMinimalCleanAccount() async {
    const clean = LotusAccount(
      id: 'acc_main',
      name: 'Carteira',
      icon: '💵',
      color: Color(0xFF10B981),
      accountType: 'wallet',
      institution: 'Carteira',
    );
    _accounts = <LotusAccount>[clean];
    await repository.saveAccount(clean);
  }

  Future<void> _seedDefaultAccounts() async {
    const defaults = <LotusAccount>[
      LotusAccount(
        id: 'acc_inter',
        name: 'Inter',
        icon: '🏦',
        color: Color(0xFFFF7A00),
        accountType: 'checking',
        institution: 'Banco Inter',
      ),
      LotusAccount(
        id: 'acc_bradesco',
        name: 'Bradesco',
        icon: '🏛️',
        color: Color(0xFFCC092F),
        accountType: 'checking',
        institution: 'Bradesco',
      ),
      LotusAccount(
        id: 'acc_mp',
        name: 'Mercado Pago',
        icon: '💳',
        color: Color(0xFF009EE3),
        accountType: 'checking',
        institution: 'Mercado Pago',
      ),
      LotusAccount(
        id: 'acc_cash',
        name: 'Dinheiro',
        icon: '💵',
        color: Color(0xFF10B981),
        accountType: 'wallet',
        institution: 'Carteira',
      ),
    ];

    _accounts = List<LotusAccount>.from(defaults);
    for (final acc in defaults) {
      await repository.saveAccount(acc);
    }
  }

  Future<void> _seedDefaultCreditCards() async {
    const defaults = <LotusCreditCard>[
      LotusCreditCard(
        id: 'card_inter_gold',
        name: 'Inter Black',
        bankName: 'Banco Inter',
        color: Color(0xFFFF7A00),
        creditLimit: 6000,
        closingDay: 25,
        dueDay: 5,
        lastFourDigits: '4821',
        brand: 'Mastercard',
        linkedAccountId: 'acc_inter',
      ),
      LotusCreditCard(
        id: 'card_bradesco_visa',
        name: 'Bradesco Visa',
        bankName: 'Bradesco',
        color: Color(0xFFCC092F),
        creditLimit: 4500,
        closingDay: 20,
        dueDay: 1,
        lastFourDigits: '9034',
        brand: 'Visa',
        linkedAccountId: 'acc_bradesco',
      ),
    ];

    _creditCards = List<LotusCreditCard>.from(defaults);
    for (final card in defaults) {
      await repository.saveCreditCard(card);
    }
  }

  Future<void> _seedDefaultCategories() async {
    const defaults = <LotusCategory>[
      LotusCategory(
        id: 'cat_alimentacao',
        name: 'Alimentação',
        icon: '🍔',
        color: Color(0xFFEF4444),
        monthlyLimit: 1200,
        type: 'despesa',
      ),
      LotusCategory(
        id: 'cat_moradia',
        name: 'Moradia',
        icon: '🏠',
        color: Color(0xFF3B82F6),
        monthlyLimit: 2000,
        type: 'despesa',
      ),
      LotusCategory(
        id: 'cat_transporte',
        name: 'Transporte',
        icon: '🚗',
        color: Color(0xFFF59E0B),
        monthlyLimit: 500,
        type: 'despesa',
      ),
      LotusCategory(
        id: 'cat_lazer',
        name: 'Lazer',
        icon: '🎮',
        color: Color(0xFF8B5CF6),
        monthlyLimit: 400,
        type: 'despesa',
      ),
      LotusCategory(
        id: 'cat_saude',
        name: 'Saúde',
        icon: '💊',
        color: Color(0xFF06B6D4),
        monthlyLimit: 350,
        type: 'despesa',
      ),
      LotusCategory(
        id: 'cat_assinaturas',
        name: 'Assinaturas',
        icon: '📱',
        color: Color(0xFFEC4899),
        monthlyLimit: 200,
        type: 'despesa',
      ),
      LotusCategory(
        id: 'cat_salario',
        name: 'Salário',
        icon: '💰',
        color: Color(0xFF10B981),
        monthlyLimit: 0,
        type: 'receita',
      ),
      LotusCategory(
        id: 'cat_freelance',
        name: 'Freelance',
        icon: '💻',
        color: Color(0xFF06B6D4),
        monthlyLimit: 0,
        type: 'receita',
      ),
    ];

    _categories = List<LotusCategory>.from(defaults);
    for (final cat in defaults) {
      await repository.saveCategory(cat);
    }
  }

  Future<void> _seedDefaultGoals() async {
    const defaults = <LotusGoal>[
      LotusGoal(
        id: 'goal_reserva',
        name: 'Reserva de Emergência',
        icon: '🛡️',
        color: Color(0xFF10B981),
        targetAmount: 15000,
        currentAmount: 4500,
      ),
      LotusGoal(
        id: 'goal_viagem',
        name: 'Viagem',
        icon: '✈️',
        color: Color(0xFF3B82F6),
        targetAmount: 5000,
        currentAmount: 1200,
      ),
      LotusGoal(
        id: 'goal_setup',
        name: 'Setup / Tech',
        icon: '💻',
        color: Color(0xFF6366F1),
        targetAmount: 4000,
        currentAmount: 950,
      ),
    ];

    _goals = List<LotusGoal>.from(defaults);
    for (final goal in defaults) {
      await repository.saveGoal(goal);
    }
  }

  Future<void> seedSampleTransactions() async {
    final now = DateTime.now();
    final sample = <LotusTransaction>[
      LotusTransaction(
        id: 'seed_1',
        type: 'receita',
        amount: 5400.00,
        categoryId: 'cat_salario',
        categoryName: 'Salário',
        categoryIcon: '💰',
        categoryColor: const Color(0xFF10B981),
        description: 'Salário mensal',
        date: DateTime(now.year, now.month, 5, 9, 0),
        paymentMethod: 'Pix',
        isRecurring: true,
        accountId: 'acc_inter',
      ),
      LotusTransaction(
        id: 'seed_2',
        type: 'despesa',
        amount: 1650.00,
        categoryId: 'cat_moradia',
        categoryName: 'Moradia',
        categoryIcon: '🏠',
        categoryColor: const Color(0xFF3B82F6),
        description: 'Aluguel + Condomínio',
        date: DateTime(now.year, now.month, 7, 10, 30),
        paymentMethod: 'Pix',
        isRecurring: true,
        accountId: 'acc_inter',
      ),
      LotusTransaction(
        id: 'seed_3',
        type: 'despesa',
        amount: 428.50,
        categoryId: 'cat_alimentacao',
        categoryName: 'Alimentação',
        categoryIcon: '🍔',
        categoryColor: const Color(0xFFEF4444),
        description: 'Supermercado do mês',
        date: DateTime(now.year, now.month, 12, 18, 15),
        paymentMethod: 'Crédito',
        isRecurring: false,
        accountId: 'acc_bradesco',
      ),
      LotusTransaction(
        id: 'seed_4',
        type: 'despesa',
        amount: 189.90,
        categoryId: 'cat_transporte',
        categoryName: 'Transporte',
        categoryIcon: '🚗',
        categoryColor: const Color(0xFFF59E0B),
        description: 'Combustível + Uber',
        date: DateTime(now.year, now.month, 16, 14, 40),
        paymentMethod: 'Débito',
        isRecurring: false,
        accountId: 'acc_mp',
      ),
      LotusTransaction(
        id: 'seed_5',
        type: 'despesa',
        amount: 179.80,
        categoryId: 'cat_assinaturas',
        categoryName: 'Assinaturas',
        categoryIcon: '📱',
        categoryColor: const Color(0xFFEC4899),
        description: 'Streaming + Nuvem',
        date: DateTime(now.year, now.month, 18, 8, 0),
        paymentMethod: 'Crédito',
        isRecurring: true,
        accountId: 'acc_inter',
      ),
      LotusTransaction(
        id: 'seed_6',
        type: 'receita',
        amount: 850.00,
        categoryId: 'cat_freelance',
        categoryName: 'Freelance',
        categoryIcon: '💻',
        categoryColor: const Color(0xFF06B6D4),
        description: 'Projeto UI Design',
        date: DateTime(now.year, now.month, 20, 16, 0),
        paymentMethod: 'Pix',
        isRecurring: false,
        accountId: 'acc_mp',
      ),
    ];

    for (final tx in sample) {
      final idx = _transactions.indexWhere((t) => t.id == tx.id);
      if (idx >= 0) {
        _transactions[idx] = tx;
      } else {
        _transactions.add(tx);
      }
      await repository.saveTransaction(tx);
    }
    _sortTransactions();
    notifyListeners();
  }

  void _sortTransactions() {
    _transactions.sort((a, b) => b.date.compareTo(a.date));
  }
}
