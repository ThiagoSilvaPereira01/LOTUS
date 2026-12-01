import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/lotus_repository.dart';
import '../models/lotus_account.dart';
import '../models/lotus_category.dart';
import '../models/lotus_goal.dart';
import '../models/lotus_transaction.dart';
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

/// Central App State for Lotus (Accounts, Categories, Transactions, Goals).
class LotusStore extends ChangeNotifier {
  LotusStore({
    required this.repository,
    required this.prefs,
  });

  final LotusRepository repository;
  final SharedPreferences prefs;

  static const String _hideBalanceKey = 'lotus_hide_balance';
  static const String _userNameKey = 'lotus_user_name';
  static const String _seededKey = 'lotus_initial_seed_v1';
  static const String _goalsSeededKey = 'lotus_goals_seed_v1';

  bool _hideBalance = false;
  String _userName = 'Você';
  bool _isLoading = true;
  List<LotusAccount> _accounts = <LotusAccount>[];
  List<LotusCategory> _categories = <LotusCategory>[];
  List<LotusTransaction> _transactions = <LotusTransaction>[];
  List<LotusGoal> _goals = <LotusGoal>[];

  bool get hideBalance => _hideBalance;
  String get userName => _userName;
  bool get isLoading => _isLoading;
  bool get isCloudSynced => repository.isCloudSynced;
  List<LotusAccount> get accounts => List.unmodifiable(_accounts);
  List<LotusCategory> get categories => List.unmodifiable(_categories);
  List<LotusTransaction> get transactions => List.unmodifiable(_transactions);
  List<LotusGoal> get goals => List.unmodifiable(_goals);

  Future<void> init() async {
    _isLoading = true;
    notifyListeners();

    _hideBalance = prefs.getBool(_hideBalanceKey) ?? false;
    _userName = prefs.getString(_userNameKey) ?? 'Você';

    _accounts = await repository.loadAccounts();
    _categories = await repository.loadCategories();
    _transactions = await repository.loadTransactions();
    _goals = await repository.loadGoals();

    if (_accounts.isEmpty) {
      await _seedDefaultAccounts();
    }
    if (_categories.isEmpty) {
      await _seedDefaultCategories();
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
    final now = DateTime.now();
    final endOfCurrentMonth = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    var balance = acc.initialBalance;
    for (final t in _transactions) {
      if (t.accountId != accountId) continue;
      if (t.date.isAfter(endOfCurrentMonth)) continue;
      if (t.isIncome) {
        balance += t.amount;
      } else {
        balance -= t.amount;
      }
    }
    return balance;
  }

  List<AccountBalanceSummary> get accountSummaries {
    final now = DateTime.now();
    final endOfCurrentMonth = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    return _accounts.map((acc) {
      var bal = acc.initialBalance;
      var count = 0;
      for (final t in _transactions) {
        if (t.accountId != acc.id) continue;
        if (t.date.isAfter(endOfCurrentMonth)) continue;
        count++;
        bal += t.isIncome ? t.amount : -t.amount;
      }
      return AccountBalanceSummary(
        account: acc,
        balance: bal,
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
    int installments = 1,
  }) async {
    final cleanedDesc =
        description.trim().isEmpty ? category.name : description.trim();
    final canInstall =
        type == 'despesa' && paymentMethod == 'Crédito' && installments > 1;
    final count = canInstall ? installments.clamp(2, 48) : 1;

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
        paymentMethod: paymentMethod,
        isRecurring: isRecurring,
        accountId: accountId,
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
      final tx = LotusTransaction(
        id: 'tx_${baseTimestamp}_${i + 1}',
        type: type,
        amount: parts[i],
        categoryId: category.id,
        categoryName: category.name,
        categoryIcon: category.icon,
        categoryColor: category.color,
        description: cleanedDesc,
        date: LotusFormatters.addMonthsClamped(date, i),
        paymentMethod: paymentMethod,
        isRecurring: false,
        accountId: accountId,
        installmentGroupId: groupId,
        installmentNumber: i + 1,
        installmentTotal: count,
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
  }) async {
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
      paymentMethod: paymentMethod,
      isRecurring: existing.isInstallment ? false : isRecurring,
      accountId: accountId ?? existing.accountId,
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

  /// Consolidated balance across all accounts up to the end of current month.
  double get totalBalance {
    final now = DateTime.now();
    final endOfCurrentMonth = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    var balance =
        _accounts.fold<double>(0.0, (sum, a) => sum + a.initialBalance);
    for (final t in _transactions) {
      if (t.date.isAfter(endOfCurrentMonth)) continue;
      if (t.isIncome) {
        balance += t.amount;
      } else {
        balance -= t.amount;
      }
    }
    return balance;
  }

  double monthlyTotal(DateTime month, String type) {
    var total = 0.0;
    for (final t in _transactions) {
      if (t.date.year == month.year &&
          t.date.month == month.month &&
          t.type == type) {
        total += t.amount;
      }
    }
    return total;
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
            color: colors[e.key] ?? const Color(0xFFE50914),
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
          t.accountId != accountId) {
        return false;
      }
      if (query.isNotEmpty) {
        final accName = accountById(t.accountId).name.toLowerCase();
        final matchDesc = t.description.toLowerCase().contains(query);
        final matchCat = t.categoryName.toLowerCase().contains(query);
        final matchPay = t.paymentMethod.toLowerCase().contains(query);
        final matchAcc = accName.contains(query);
        if (!matchDesc && !matchCat && !matchPay && !matchAcc) {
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
      var total = 0.0;
      var count = 0;
      for (final tx in _transactions) {
        if (tx.isExpense &&
            tx.paymentMethod == 'Crédito' &&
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

  Future<void> _seedDefaultAccounts() async {
    const defaults = <LotusAccount>[
      LotusAccount(
        id: 'acc_inter',
        name: 'Inter',
        icon: '🏦',
        color: Color(0xFFFF7A00),
      ),
      LotusAccount(
        id: 'acc_bradesco',
        name: 'Bradesco',
        icon: '🏛️',
        color: Color(0xFFCC092F),
      ),
      LotusAccount(
        id: 'acc_mp',
        name: 'Mercado Pago',
        icon: '💳',
        color: Color(0xFF009EE3),
      ),
      LotusAccount(
        id: 'acc_cash',
        name: 'Dinheiro',
        icon: '💵',
        color: Color(0xFF10B981),
      ),
    ];

    _accounts = List<LotusAccount>.from(defaults);
    for (final acc in defaults) {
      await repository.saveAccount(acc);
    }
  }

  Future<void> _seedDefaultCategories() async {
    const defaults = <LotusCategory>[
      LotusCategory(
        id: 'cat_alimentacao',
        name: 'Alimentação',
        icon: '🍔',
        color: Color(0xFFE50914),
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
        color: Color(0xFFE50914),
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
        categoryColor: const Color(0xFFE50914),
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
