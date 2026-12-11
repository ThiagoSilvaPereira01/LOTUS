import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/lotus_account.dart';
import '../models/lotus_category.dart';
import '../models/lotus_credit_card.dart';
import '../models/lotus_goal.dart';
import '../models/lotus_transaction.dart';

/// Persistence contract supporting both offline-first local storage
/// and Firebase Firestore (`users/{uid}/accounts`, `credit_cards`, `categories`,
/// `transactions`, `goals`).
abstract class LotusRepository {
  bool get isCloudSynced;

  Future<List<LotusAccount>> loadAccounts();
  Future<void> saveAccount(LotusAccount account);
  Future<void> deleteAccount(String accountId);

  Future<List<LotusCreditCard>> loadCreditCards();
  Future<void> saveCreditCard(LotusCreditCard card);
  Future<void> deleteCreditCard(String cardId);

  Future<List<LotusCategory>> loadCategories();
  Future<void> saveCategory(LotusCategory category);
  Future<void> deleteCategory(String categoryId);

  Future<List<LotusTransaction>> loadTransactions();
  Future<void> saveTransaction(LotusTransaction transaction);
  Future<void> deleteTransaction(String transactionId);
  Future<void> clearAllTransactions();

  Future<List<LotusGoal>> loadGoals();
  Future<void> saveGoal(LotusGoal goal);
  Future<void> deleteGoal(String goalId);
}

class LocalLotusRepository implements LotusRepository {
  LocalLotusRepository(this._prefs);

  final SharedPreferences _prefs;

  static const String _accountsKey = 'lotus_accounts_v1';
  static const String _creditCardsKey = 'lotus_credit_cards_v1';
  static const String _categoriesKey = 'lotus_categories_v1';
  static const String _transactionsKey = 'lotus_transactions_v1';
  static const String _goalsKey = 'lotus_goals_v1';

  @override
  bool get isCloudSynced => false;

  @override
  Future<List<LotusAccount>> loadAccounts() async {
    final raw = _prefs.getString(_accountsKey);
    if (raw == null || raw.isEmpty) return <LotusAccount>[];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => LotusAccount.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> _persistAccounts(List<LotusAccount> accounts) async {
    final encoded = jsonEncode(accounts.map((a) => a.toMap()).toList());
    await _prefs.setString(_accountsKey, encoded);
  }

  @override
  Future<void> saveAccount(LotusAccount account) async {
    final current = await loadAccounts();
    final idx = current.indexWhere((a) => a.id == account.id);
    if (idx >= 0) {
      current[idx] = account;
    } else {
      current.add(account);
    }
    await _persistAccounts(current);
  }

  @override
  Future<void> deleteAccount(String accountId) async {
    final current = await loadAccounts();
    current.removeWhere((a) => a.id == accountId);
    await _persistAccounts(current);
  }

  @override
  Future<List<LotusCreditCard>> loadCreditCards() async {
    final raw = _prefs.getString(_creditCardsKey);
    if (raw == null || raw.isEmpty) return <LotusCreditCard>[];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map(
          (e) => LotusCreditCard.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<void> _persistCreditCards(List<LotusCreditCard> cards) async {
    final encoded = jsonEncode(cards.map((c) => c.toMap()).toList());
    await _prefs.setString(_creditCardsKey, encoded);
  }

  @override
  Future<void> saveCreditCard(LotusCreditCard card) async {
    final current = await loadCreditCards();
    final idx = current.indexWhere((c) => c.id == card.id);
    if (idx >= 0) {
      current[idx] = card;
    } else {
      current.add(card);
    }
    await _persistCreditCards(current);
  }

  @override
  Future<void> deleteCreditCard(String cardId) async {
    final current = await loadCreditCards();
    current.removeWhere((c) => c.id == cardId);
    await _persistCreditCards(current);
  }

  @override
  Future<List<LotusCategory>> loadCategories() async {
    final raw = _prefs.getString(_categoriesKey);
    if (raw == null || raw.isEmpty) return <LotusCategory>[];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => LotusCategory.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> _persistCategories(List<LotusCategory> categories) async {
    final encoded = jsonEncode(categories.map((c) => c.toMap()).toList());
    await _prefs.setString(_categoriesKey, encoded);
  }

  @override
  Future<void> saveCategory(LotusCategory category) async {
    final current = await loadCategories();
    final idx = current.indexWhere((c) => c.id == category.id);
    if (idx >= 0) {
      current[idx] = category;
    } else {
      current.add(category);
    }
    await _persistCategories(current);
  }

  @override
  Future<void> deleteCategory(String categoryId) async {
    final current = await loadCategories();
    current.removeWhere((c) => c.id == categoryId);
    await _persistCategories(current);
  }

  @override
  Future<List<LotusTransaction>> loadTransactions() async {
    final raw = _prefs.getString(_transactionsKey);
    if (raw == null || raw.isEmpty) return <LotusTransaction>[];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map(
          (e) => LotusTransaction.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<void> _persistTransactions(List<LotusTransaction> transactions) async {
    final encoded = jsonEncode(transactions.map((t) => t.toMap()).toList());
    await _prefs.setString(_transactionsKey, encoded);
  }

  @override
  Future<void> saveTransaction(LotusTransaction transaction) async {
    final current = await loadTransactions();
    final idx = current.indexWhere((t) => t.id == transaction.id);
    if (idx >= 0) {
      current[idx] = transaction;
    } else {
      current.add(transaction);
    }
    await _persistTransactions(current);
  }

  @override
  Future<void> deleteTransaction(String transactionId) async {
    final current = await loadTransactions();
    current.removeWhere((t) => t.id == transactionId);
    await _persistTransactions(current);
  }

  @override
  Future<void> clearAllTransactions() async {
    await _prefs.remove(_transactionsKey);
  }

  @override
  Future<List<LotusGoal>> loadGoals() async {
    final raw = _prefs.getString(_goalsKey);
    if (raw == null || raw.isEmpty) return <LotusGoal>[];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => LotusGoal.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> _persistGoals(List<LotusGoal> goals) async {
    final encoded = jsonEncode(goals.map((g) => g.toMap()).toList());
    await _prefs.setString(_goalsKey, encoded);
  }

  @override
  Future<void> saveGoal(LotusGoal goal) async {
    final current = await loadGoals();
    final idx = current.indexWhere((g) => g.id == goal.id);
    if (idx >= 0) {
      current[idx] = goal;
    } else {
      current.add(goal);
    }
    await _persistGoals(current);
  }

  @override
  Future<void> deleteGoal(String goalId) async {
    final current = await loadGoals();
    current.removeWhere((g) => g.id == goalId);
    await _persistGoals(current);
  }
}

class FirestoreLotusRepository implements LotusRepository {
  FirestoreLotusRepository({
    required this.uid,
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final String uid;
  final FirebaseFirestore _firestore;

  @override
  bool get isCloudSynced => true;

  DocumentReference<Map<String, dynamic>> get _userDoc =>
      _firestore.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> get _accountsCol =>
      _userDoc.collection('accounts');

  CollectionReference<Map<String, dynamic>> get _creditCardsCol =>
      _userDoc.collection('credit_cards');

  CollectionReference<Map<String, dynamic>> get _categoriesCol =>
      _userDoc.collection('categories');

  CollectionReference<Map<String, dynamic>> get _transactionsCol =>
      _userDoc.collection('transactions');

  CollectionReference<Map<String, dynamic>> get _goalsCol =>
      _userDoc.collection('goals');

  @override
  Future<List<LotusAccount>> loadAccounts() async {
    final snap = await _accountsCol.get();
    return snap.docs
        .map((doc) => LotusAccount.fromMap(doc.data(), docId: doc.id))
        .toList();
  }

  @override
  Future<void> saveAccount(LotusAccount account) async {
    await _accountsCol.doc(account.id).set(account.toMap());
  }

  @override
  Future<void> deleteAccount(String accountId) async {
    await _accountsCol.doc(accountId).delete();
  }

  @override
  Future<List<LotusCreditCard>> loadCreditCards() async {
    try {
      final snap = await _creditCardsCol.get();
      return snap.docs
          .map((doc) => LotusCreditCard.fromMap(doc.data(), docId: doc.id))
          .toList();
    } catch (_) {
      return <LotusCreditCard>[];
    }
  }

  @override
  Future<void> saveCreditCard(LotusCreditCard card) async {
    await _creditCardsCol.doc(card.id).set(card.toMap());
  }

  @override
  Future<void> deleteCreditCard(String cardId) async {
    await _creditCardsCol.doc(cardId).delete();
  }

  @override
  Future<List<LotusCategory>> loadCategories() async {
    final snap = await _categoriesCol.get();
    return snap.docs
        .map((doc) => LotusCategory.fromMap(doc.data(), docId: doc.id))
        .toList();
  }

  @override
  Future<void> saveCategory(LotusCategory category) async {
    await _categoriesCol.doc(category.id).set(category.toMap());
  }

  @override
  Future<void> deleteCategory(String categoryId) async {
    await _categoriesCol.doc(categoryId).delete();
  }

  @override
  Future<List<LotusTransaction>> loadTransactions() async {
    final snap =
        await _transactionsCol.orderBy('date', descending: true).get();
    return snap.docs
        .map((doc) => LotusTransaction.fromMap(doc.data(), docId: doc.id))
        .toList();
  }

  @override
  Future<void> saveTransaction(LotusTransaction transaction) async {
    await _transactionsCol
        .doc(transaction.id)
        .set(transaction.toMap(forFirestore: true));
  }

  @override
  Future<void> deleteTransaction(String transactionId) async {
    await _transactionsCol.doc(transactionId).delete();
  }

  @override
  Future<void> clearAllTransactions() async {
    final snap = await _transactionsCol.get();
    final batch = _firestore.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  @override
  Future<List<LotusGoal>> loadGoals() async {
    final snap = await _goalsCol.get();
    return snap.docs
        .map((doc) => LotusGoal.fromMap(doc.data(), docId: doc.id))
        .toList();
  }

  @override
  Future<void> saveGoal(LotusGoal goal) async {
    await _goalsCol.doc(goal.id).set(goal.toMap());
  }

  @override
  Future<void> deleteGoal(String goalId) async {
    await _goalsCol.doc(goalId).delete();
  }
}
