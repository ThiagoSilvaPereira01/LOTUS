import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/lotus_account.dart';
import '../models/lotus_category.dart';
import '../models/lotus_credit_card.dart';
import '../models/lotus_transaction.dart';
import '../utils/bank_statement_parser.dart';

class OpenFinanceConfig {
  const OpenFinanceConfig({
    this.clientId = '',
    this.clientSecret = '',
    this.itemIds = const <String>[],
    this.lastSyncedAt,
  });

  final String clientId;
  final String clientSecret;
  final List<String> itemIds;
  final DateTime? lastSyncedAt;

  bool get hasCredentials =>
      clientId.trim().isNotEmpty && clientSecret.trim().isNotEmpty;

  bool get isConfigured => hasCredentials && itemIds.isNotEmpty;

  OpenFinanceConfig copyWith({
    String? clientId,
    String? clientSecret,
    List<String>? itemIds,
    DateTime? lastSyncedAt,
  }) {
    return OpenFinanceConfig(
      clientId: clientId ?? this.clientId,
      clientSecret: clientSecret ?? this.clientSecret,
      itemIds: itemIds ?? this.itemIds,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

class PluggyItemInfo {
  const PluggyItemInfo({
    required this.id,
    required this.institutionName,
    required this.status,
    this.connectorName,
    this.executionStatus,
    this.errorMessage,
    this.accountCount = 0,
    this.cardCount = 0,
    this.lastUpdatedAt,
  });

  final String id;
  final String institutionName;
  final String? connectorName;
  final String status;
  final String? executionStatus;
  final String? errorMessage;
  final int accountCount;
  final int cardCount;
  final DateTime? lastUpdatedAt;

  bool get needsAttention {
    final s = status.toUpperCase();
    return s == 'LOGIN_ERROR' ||
        s == 'WAITING_USER_INPUT' ||
        s == 'OUTDATED';
  }

  bool get isUpdating {
    final s = status.toUpperCase();
    return s == 'UPDATING' || s == 'LOGIN_IN_PROGRESS';
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'institutionName': institutionName,
      'connectorName': connectorName,
      'status': status,
      'executionStatus': executionStatus,
      'errorMessage': errorMessage,
      'accountCount': accountCount,
      'cardCount': cardCount,
      'lastUpdatedAt': lastUpdatedAt?.toIso8601String(),
    };
  }

  factory PluggyItemInfo.fromMap(Map<String, dynamic> map) {
    final updatedRaw = map['lastUpdatedAt'] as String?;
    return PluggyItemInfo(
      id: (map['id'] as String?) ?? '',
      institutionName: (map['institutionName'] as String?) ?? 'Banco',
      connectorName: map['connectorName'] as String?,
      status: (map['status'] as String?) ?? 'UPDATED',
      executionStatus: map['executionStatus'] as String?,
      errorMessage: map['errorMessage'] as String?,
      accountCount: (map['accountCount'] as num?)?.toInt() ?? 0,
      cardCount: (map['cardCount'] as num?)?.toInt() ?? 0,
      lastUpdatedAt:
          updatedRaw != null ? DateTime.tryParse(updatedRaw) : null,
    );
  }
}

class PluggySyncedPayload {
  const PluggySyncedPayload({
    required this.accounts,
    required this.creditCards,
    required this.transactions,
    required this.items,
    required this.skippedDuplicates,
    required this.warnings,
    this.diagnostics = const <String, dynamic>{},
    this.investmentsTotal = 0.0,
  });

  final List<LotusAccount> accounts;
  final List<LotusCreditCard> creditCards;
  final List<LotusTransaction> transactions;
  final List<PluggyItemInfo> items;
  final int skippedDuplicates;
  final List<String> warnings;
  final Map<String, dynamic> diagnostics;
  final double investmentsTotal;
}

class OpenFinanceSyncResult {
  const OpenFinanceSyncResult({
    required this.accountsSynced,
    required this.cardsSynced,
    required this.transactionsImported,
    required this.skippedDuplicates,
    required this.warnings,
    this.items = const <PluggyItemInfo>[],
    this.diagnostics = const <String, dynamic>{},
    this.investmentsTotal = 0.0,
  });

  final int accountsSynced;
  final int cardsSynced;
  final int transactionsImported;
  final int skippedDuplicates;
  final List<String> warnings;
  final List<PluggyItemInfo> items;
  final Map<String, dynamic> diagnostics;
  final double investmentsTotal;
}

/// Official REST client for Pluggy / Meu Pluggy Open Finance Brasil (`https://api.pluggy.ai`).
///
/// Supports both:
/// 1. Secure Firebase Cloud Functions backend (`pluggyConnectToken`, `pluggySync`,
///    `pluggyDisconnectItem`, `pluggyWebhook`) with zero secrets on device.
/// 2. Direct local Meu Pluggy credentials fallback.
class PluggyOpenFinanceService {
  PluggyOpenFinanceService({
    required this.prefs,
    http.Client? client,
    this.baseUrl = 'https://api.pluggy.ai',
  }) : _client = client ?? http.Client();

  final SharedPreferences prefs;
  final http.Client _client;
  final String baseUrl;

  static const String defaultBackendBaseUrl =
      'https://southamerica-east1-lotus-41062.cloudfunctions.net';

  static const String _clientIdKey = 'lotus_pluggy_client_id';
  static const String _clientSecretKey = 'lotus_pluggy_client_secret';
  static const String _itemIdsKey = 'lotus_pluggy_item_ids';
  static const String _lastSyncKey = 'lotus_pluggy_last_sync';
  static const String _backendUrlKey = 'lotus_pluggy_backend_url';
  static const String _cachedItemsKey = 'lotus_pluggy_cached_items_v2';
  static const String _lastDiagKey = 'lotus_pluggy_last_diagnostics_v2';

  String? _cachedApiKey;
  DateTime? _cachedApiKeyExpiry;

  String get backendBaseUrl {
    final stored = prefs.getString(_backendUrlKey)?.trim();
    if (stored != null && stored.isNotEmpty) return stored;
    return defaultBackendBaseUrl;
  }

  Future<void> setBackendBaseUrl(String url) async {
    await prefs.setString(_backendUrlKey, url.trim());
  }

  List<PluggyItemInfo> loadCachedItems() {
    final raw = prefs.getString(_cachedItemsKey);
    if (raw == null || raw.isEmpty) return <PluggyItemInfo>[];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((m) => PluggyItemInfo.fromMap(Map<String, dynamic>.from(m)))
          .where((i) => i.id.isNotEmpty)
          .toList();
    } catch (_) {
      return <PluggyItemInfo>[];
    }
  }

  Future<void> saveCachedItems(List<PluggyItemInfo> items) async {
    await prefs.setString(
      _cachedItemsKey,
      jsonEncode(items.map((i) => i.toMap()).toList()),
    );
  }

  Map<String, dynamic> loadLastDiagnostics() {
    final raw = prefs.getString(_lastDiagKey);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> saveLastDiagnostics(Map<String, dynamic> diagnostics) async {
    await prefs.setString(_lastDiagKey, jsonEncode(diagnostics));
  }

  /// Requests a short-lived Pluggy Connect Token from the Firebase Cloud Functions
  /// backend (keeping Client ID and Client Secret 100% off the device).
  /// Pass [itemId] to reconnect/update an existing bank, or leave null to add a new bank.
  Future<String> createConnectTokenViaBackend({
    String? itemId,
    String? oauthRedirectUri,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception(
        'Entre na sua conta Lotus (Firebase) para conectar bancos automaticamente.',
      );
    }
    final idToken = await user.getIdToken();
    final base = backendBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/pluggyConnectToken');

    final res = await _client.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $idToken',
      },
      body: jsonEncode(<String, dynamic>{
        'webhookUrl': '$base/pluggyWebhook',
        'avoidDuplicates': false,
        if (itemId != null && itemId.isNotEmpty) 'itemId': itemId,
        if (oauthRedirectUri != null && oauthRedirectUri.isNotEmpty)
          'oauthRedirectUri': oauthRedirectUri,
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Backend Open Finance indisponível (HTTP ${res.statusCode}). Verifique se as Cloud Functions foram publicadas no Firebase.',
      );
    }

    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final token = map['accessToken'] as String?;
    if (token == null || token.isEmpty) {
      throw Exception('Backend não retornou um Connect Token válido.');
    }
    return token;
  }

  /// Disconnects a specific Open Finance bank item via Firebase Cloud Functions.
  Future<void> disconnectItemViaBackend(
    String itemId, {
    bool purgeData = true,
    bool deleteInPluggy = false,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception(
        'Entre na sua conta Lotus (Firebase) para desconectar bancos.',
      );
    }
    final idToken = await user.getIdToken();
    final base = backendBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/pluggyDisconnectItem');

    final res = await _client.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $idToken',
      },
      body: jsonEncode(<String, dynamic>{
        'itemId': itemId,
        'purgeData': purgeData,
        'deleteInPluggy': deleteInPluggy,
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Falha ao desconectar banco (HTTP ${res.statusCode}): ${res.body}',
      );
    }

    final remaining =
        loadCachedItems().where((item) => item.id != itemId).toList();
    await saveCachedItems(remaining);
  }

  /// Pulls accounts, credit cards, official bills, investments, and transactions
  /// through the Firebase Cloud Functions backend (`POST /pluggySync`).
  Future<PluggySyncedPayload> fetchAllViaBackend({
    required List<LotusAccount> existingAccounts,
    required List<LotusCreditCard> existingCards,
    required List<LotusTransaction> existingTransactions,
    required List<LotusCategory> categories,
    String? newItemId,
    int daysBack = 180,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception(
        'Entre na sua conta Lotus (Firebase) para sincronizar via Open Finance.',
      );
    }
    final idToken = await user.getIdToken();
    final base = backendBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/pluggySync');

    final res = await _client.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $idToken',
      },
      body: jsonEncode(<String, dynamic>{
        if (newItemId != null && newItemId.isNotEmpty) 'itemId': newItemId,
        'daysBack': daysBack,
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Falha ao sincronizar pelo backend (HTTP ${res.statusCode}): ${res.body}',
      );
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final payload = parseBackendSyncResponse(
      body: body,
      existingAccounts: existingAccounts,
      existingCards: existingCards,
      categories: categories,
    );

    await saveCachedItems(payload.items);
    await saveLastDiagnostics(payload.diagnostics);
    return payload;
  }

  /// Pure parser for the `/pluggySync` response payload (exposed for unit tests).
  PluggySyncedPayload parseBackendSyncResponse({
    required Map<String, dynamic> body,
    required List<LotusAccount> existingAccounts,
    required List<LotusCreditCard> existingCards,
    required List<LotusCategory> categories,
  }) {
    final rawItems = (body['items'] as List<dynamic>?) ?? <dynamic>[];
    final rawAccounts = (body['accounts'] as List<dynamic>?) ?? <dynamic>[];
    final rawBills = (body['bills'] as List<dynamic>?) ?? <dynamic>[];
    final rawTxs = (body['transactions'] as List<dynamic>?) ?? <dynamic>[];
    final rawInvestments =
        (body['investments'] as List<dynamic>?) ?? <dynamic>[];
    final warnings = ((body['warnings'] as List<dynamic>?) ?? <dynamic>[])
        .map((e) => e.toString())
        .toList();
    final diagnostics = body['diagnostics'] is Map
        ? Map<String, dynamic>.from(body['diagnostics'] as Map)
        : <String, dynamic>{};

    var investmentsTotal = 0.0;
    final investmentsByItem = <String, double>{};
    for (final invEntry in rawInvestments) {
      if (invEntry is! Map) continue;
      final inv = Map<String, dynamic>.from(invEntry);
      final bal = (inv['balance'] as num?)?.toDouble() ?? 0.0;
      final itemId = inv['itemId'] as String? ?? '';
      investmentsTotal += bal;
      if (itemId.isNotEmpty) {
        investmentsByItem[itemId] = (investmentsByItem[itemId] ?? 0.0) + bal;
      }
    }

    // Parse all official Pluggy bills grouped by credit card accountId
    final billsByExtAccountId =
        <String, Map<String, LotusOfficialBillSnapshot>>{};
    final billMonthByBillId = <String, String>{};
    final paidBillIds = <String>{};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Group raw bills per account to determine latest due date accurately
    final rawBillsByAcc = <String, List<Map<String, dynamic>>>{};
    for (final entry in rawBills) {
      if (entry is! Map) continue;
      final b = Map<String, dynamic>.from(entry);
      final accId = b['pluggyAccountId'] as String? ?? '';
      rawBillsByAcc.putIfAbsent(accId, () => <Map<String, dynamic>>[]).add(b);
    }

    for (final mapEntry in rawBillsByAcc.entries) {
      final accId = mapEntry.key;
      final list = mapEntry.value;
      final snapshots = <String, LotusOfficialBillSnapshot>{};

      for (final b in list) {
        final bid = b['id'] as String? ?? '';
        final dueRaw = b['dueDate'] as String?;
        final closeRaw = b['billClosingDate'] as String?;
        final due = dueRaw != null ? DateTime.tryParse(dueRaw) : null;
        final close = closeRaw != null ? DateTime.tryParse(closeRaw) : null;
        if (bid.isEmpty || due == null) continue;

        final totalAmount = (b['totalAmount'] as num?)?.toDouble() ?? 0.0;
        final minPayment = (b['minimumPaymentAmount'] as num?)?.toDouble();
        final payments = b['payments'];
        final hasPayments = payments is List && payments.isNotEmpty;

        final billMonthDate = DateTime(due.year, due.month, 1);
        final billMonthKey = LotusCreditCard.billMonthKey(billMonthDate);
        billMonthByBillId[bid] = billMonthKey;

        // A bill is paid if Pluggy reports payments, total <= 0, or its dueDate
        // already passed strictly before today AND it's from an earlier month.
        final isPastDueMonth =
            billMonthDate.isBefore(DateTime(now.year, now.month, 1)) &&
                due.isBefore(today);
        final isPaid = hasPayments || totalAmount <= 0 || isPastDueMonth;
        if (isPaid) {
          paidBillIds.add(bid);
        }

        final snapshot = LotusOfficialBillSnapshot(
          billId: bid,
          billMonth: billMonthKey,
          totalAmount: totalAmount.abs(),
          dueDate: due,
          closingDate: close,
          minimumPayment: minPayment,
          isPaid: isPaid,
        );
        snapshots[billMonthKey] = snapshot;
      }

      if (accId.isNotEmpty && snapshots.isNotEmpty) {
        billsByExtAccountId[accId] = snapshots;
      }
    }

    final itemsInfo = rawItems
        .whereType<Map>()
        .map((entry) => PluggyItemInfo.fromMap(Map<String, dynamic>.from(entry)))
        .toList();

    final syncedAccounts = <LotusAccount>[];
    final syncedCards = <LotusCreditCard>[];
    final cardByExtId = <String, LotusCreditCard>{};
    final accountByExtId = <String, LotusAccount>{};
    final checkingByItemId = <String, String>{};
    final checkingByInstitution = <String, String>{};
    final seenExtAccIds = <String>{};

    // Split raw accounts: process BANK accounts first so credit cards can link
    // to the real checking account of the same bank/item!
    final bankEntries = <Map<String, dynamic>>[];
    final creditEntries = <Map<String, dynamic>>[];
    for (final entry in rawAccounts) {
      if (entry is! Map) continue;
      final accMap = Map<String, dynamic>.from(entry);
      final extAccId = accMap['id'] as String? ?? '';
      if (extAccId.isNotEmpty && !seenExtAccIds.add(extAccId)) continue;
      final type = (accMap['type'] as String? ?? 'BANK').toUpperCase();
      final subtype = (accMap['subtype'] as String? ?? '').toUpperCase();
      if (type == 'CREDIT' || subtype.contains('CREDIT')) {
        creditEntries.add(accMap);
      } else {
        bankEntries.add(accMap);
      }
    }

    final appliedInvestmentItems = <String>{};

    // Pass A: Bank accounts
    for (final accMap in bankEntries) {
      final extAccId = accMap['id'] as String? ?? '';
      final itemId = accMap['itemId'] as String? ?? '';
      final rawInstitution =
          (accMap['institutionName'] as String?) ?? 'Banco Open Finance';
      final rawName = (accMap['name'] as String? ?? rawInstitution).trim();
      final institution = _resolveInstitutionName(
        rawInstitution: rawInstitution,
        accountName: rawName,
      );
      final type = (accMap['type'] as String? ?? 'BANK').toUpperCase();
      final subtype = (accMap['subtype'] as String? ?? '').toUpperCase();
      final balance = (accMap['balance'] as num?)?.toDouble() ?? 0.0;
      final bankColor = _brandColorForInstitution(institution);

      final matchedAcc = existingAccounts.cast<LotusAccount?>().firstWhere(
            (a) => a != null && a.externalId == extAccId,
            orElse: () => null,
          );
      final accTypeKey = subtype.contains('SAVINGS')
          ? 'savings'
          : (type == 'INVESTMENT' ? 'investment' : 'checking');
      final prettyName = _formatBankAccountName(
        rawName: rawName,
        institution: institution,
        accountType: accTypeKey,
      );

      double? linkedInvBalance;
      final itemInv = (accMap['itemInvestmentBalance'] as num?)?.toDouble() ??
          investmentsByItem[itemId] ??
          0.0;
      if (accTypeKey == 'checking' &&
          itemInv > 0 &&
          appliedInvestmentItems.add(itemId)) {
        linkedInvBalance = itemInv;
      }

      final account = LotusAccount(
        id: matchedAcc?.id ?? 'acc_of_$extAccId',
        name: prettyName,
        icon: matchedAcc?.icon ?? (accTypeKey == 'savings' ? '🐷' : '🏦'),
        color: matchedAcc?.color ?? bankColor,
        initialBalance: matchedAcc?.initialBalance ?? balance,
        accountType: accTypeKey,
        institution: institution,
        includeInTotal: matchedAcc?.includeInTotal ?? true,
        externalId: extAccId,
        externalItemId: itemId,
        externalBalance: balance,
        linkedInvestmentBalance: linkedInvBalance,
        lastSyncedAt: DateTime.now(),
      );
      syncedAccounts.add(account);
      accountByExtId[extAccId] = account;

      if (accTypeKey == 'checking') {
        checkingByItemId.putIfAbsent(itemId, () => account.id);
        checkingByInstitution.putIfAbsent(
          _normalizeForMatch(institution),
          () => account.id,
        );
      } else {
        checkingByItemId.putIfAbsent(itemId, () => account.id);
      }
    }

    // Pass B: Credit cards
    for (final accMap in creditEntries) {
      final extAccId = accMap['id'] as String? ?? '';
      final itemId = accMap['itemId'] as String? ?? '';
      final rawInstitution =
          (accMap['institutionName'] as String?) ?? 'Banco Open Finance';
      final rawName = (accMap['name'] as String? ?? rawInstitution).trim();
      final institution = _resolveInstitutionName(
        rawInstitution: rawInstitution,
        accountName: rawName,
      );
      final balance = (accMap['balance'] as num?)?.toDouble() ?? 0.0;
      final number = (accMap['number'] as String? ?? '').trim();
      final bankColor = _brandColorForInstitution(institution);

      final creditData =
          accMap['creditData'] as Map<String, dynamic>? ?? <String, dynamic>{};
      final rawLimit = (creditData['creditLimit'] as num?)?.toDouble();
      final rawAvailable =
          (creditData['availableCreditLimit'] as num?)?.toDouble();
      final officialBills =
          billsByExtAccountId[extAccId] ?? <String, LotusOfficialBillSnapshot>{};

      // Derive latest bill dates if creditData omits balanceCloseDate/balanceDueDate
      LotusOfficialBillSnapshot? latestBill;
      if (officialBills.isNotEmpty) {
        final sorted = officialBills.values.toList()
          ..sort((a, b) => b.dueDate.compareTo(a.dueDate));
        latestBill = sorted.first;
      }

      final creditLimit = (rawLimit != null && rawLimit > 0)
          ? rawLimit
          : (rawAvailable != null && rawAvailable > 0
              ? (rawAvailable + balance.abs())
              : 3000.0);

      // Compute usedLimit accurately:
      // Prefer (creditLimit - availableCreditLimit), then positive balance,
      // otherwise leave null so LotusStore calculates dynamically from unpaid bills!
      double? usedLimit;
      if (rawLimit != null &&
          rawLimit > 0 &&
          rawAvailable != null &&
          rawLimit >= rawAvailable) {
        usedLimit = (rawLimit - rawAvailable).clamp(0.0, double.infinity);
      } else if (balance.abs() > 0) {
        usedLimit = balance.abs();
      } else {
        usedLimit = null;
      }

      final brand = (creditData['brand'] as String?) ??
          _inferBrandFromName(rawName) ??
          'Mastercard';
      final closeDateRaw = creditData['balanceCloseDate'] as String?;
      final dueDateRaw = creditData['balanceDueDate'] as String?;
      final closeDate = (closeDateRaw != null
              ? DateTime.tryParse(closeDateRaw)
              : null) ??
          latestBill?.closingDate;
      final dueDate =
          (dueDateRaw != null ? DateTime.tryParse(dueDateRaw) : null) ??
              latestBill?.dueDate;

      final matchedCard = existingCards.cast<LotusCreditCard?>().firstWhere(
            (c) => c != null && c.externalAccountId == extAccId,
            orElse: () => null,
          );
      final digits = number.length >= 4
          ? number.substring(number.length - 4)
          : number;

      final linkedAccId = checkingByInstitution[_normalizeForMatch(institution)] ??
          checkingByItemId[itemId] ??
          matchedCard?.linkedAccountId ??
          (existingAccounts.isNotEmpty ? existingAccounts.first.id : 'acc_main');

      final displayName = rawName.isNotEmpty
          ? (institution != 'Banco Open Finance' &&
                  !_normalizeForMatch(rawName)
                      .contains(_normalizeForMatch(institution)) &&
                  !_normalizeForMatch(institution).contains('meupluggy')
              ? '$institution $rawName'
              : rawName)
          : 'Cartão $institution';

      final card = LotusCreditCard(
        id: matchedCard?.id ?? 'card_of_$extAccId',
        name: displayName,
        bankName: institution,
        color: bankColor,
        creditLimit: creditLimit > 0 ? creditLimit : 3000.0,
        closingDay:
            (closeDate?.day ?? matchedCard?.closingDay ?? 25).clamp(1, 28),
        dueDay: (dueDate?.day ?? matchedCard?.dueDay ?? 5).clamp(1, 28),
        lastFourDigits: digits,
        brand: _normalizeBrand(brand),
        linkedAccountId: linkedAccId,
        externalAccountId: extAccId,
        externalItemId: itemId,
        externalUsedLimit: usedLimit,
        lastSyncedAt: DateTime.now(),
        officialBills: officialBills,
      );
      syncedCards.add(card);
      cardByExtId[extAccId] = card;
    }

    final newTransactions = <LotusTransaction>[];
    final seenExtTxIds = <String>{};
    final hasAnyCreditCard = cardByExtId.isNotEmpty || existingCards.isNotEmpty;
    var skippedDuplicates = 0;

    for (final entry in rawTxs) {
      if (entry is! Map) continue;
      final rawTx = Map<String, dynamic>.from(entry);
      final extTxId = rawTx['id'] as String? ?? '';
      if (extTxId.isNotEmpty && !seenExtTxIds.add(extTxId)) {
        skippedDuplicates++;
        continue;
      }
      final extAccId = rawTx['pluggyAccountId'] as String? ?? '';
      final card = cardByExtId[extAccId];
      final bankAcc = accountByExtId[extAccId];
      final targetAccountId = card?.linkedAccountId ??
          bankAcc?.id ??
          (existingAccounts.isNotEmpty ? existingAccounts.first.id : 'acc_main');

      final mapped = _mapPluggyTransaction(
        rawTx: rawTx,
        accountId: targetAccountId,
        creditCard: card,
        categories: categories,
        billMonthByBillId: billMonthByBillId,
        paidBillIds: paidBillIds,
        hasAnyCreditCard: hasAnyCreditCard,
      );
      if (mapped != null) {
        newTransactions.add(mapped);
      }
    }

    return PluggySyncedPayload(
      accounts: syncedAccounts,
      creditCards: syncedCards,
      transactions: newTransactions,
      items: itemsInfo,
      skippedDuplicates: skippedDuplicates,
      warnings: warnings,
      diagnostics: diagnostics,
      investmentsTotal: investmentsTotal,
    );
  }

  OpenFinanceConfig loadConfig() {
    final clientId = prefs.getString(_clientIdKey) ?? '';
    final clientSecret = prefs.getString(_clientSecretKey) ?? '';
    final itemIds = prefs.getStringList(_itemIdsKey) ?? <String>[];
    final rawSync = prefs.getString(_lastSyncKey);
    return OpenFinanceConfig(
      clientId: clientId,
      clientSecret: clientSecret,
      itemIds: itemIds.where((id) => id.trim().isNotEmpty).toList(),
      lastSyncedAt: rawSync != null ? DateTime.tryParse(rawSync) : null,
    );
  }

  Future<void> saveConfig(OpenFinanceConfig config) async {
    _cachedApiKey = null;
    _cachedApiKeyExpiry = null;
    await prefs.setString(_clientIdKey, config.clientId.trim());
    await prefs.setString(_clientSecretKey, config.clientSecret.trim());
    final cleanedItems = config.itemIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    await prefs.setStringList(_itemIdsKey, cleanedItems);
    if (config.lastSyncedAt != null) {
      await prefs.setString(
        _lastSyncKey,
        config.lastSyncedAt!.toIso8601String(),
      );
    }
  }

  Future<void> markSyncedNow() async {
    await prefs.setString(_lastSyncKey, DateTime.now().toIso8601String());
  }

  /// Exchanges [clientId] + [clientSecret] for a short-lived Pluggy `apiKey`.
  Future<String> authenticate({
    required String clientId,
    required String clientSecret,
  }) async {
    final now = DateTime.now();
    if (_cachedApiKey != null &&
        _cachedApiKeyExpiry != null &&
        now.isBefore(_cachedApiKeyExpiry!)) {
      return _cachedApiKey!;
    }

    final uri = Uri.parse('$baseUrl/auth');
    final response = await _client.post(
      uri,
      headers: const <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(<String, String>{
        'clientId': clientId.trim(),
        'clientSecret': clientSecret.trim(),
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = '';
      try {
        final errBody = jsonDecode(response.body);
        if (errBody is Map && errBody['message'] != null) {
          detail = ' (${errBody['message']})';
        }
      } catch (_) {}
      throw Exception(
        'Falha na autenticação Pluggy (HTTP ${response.statusCode})$detail. Verifique seu Client ID e Client Secret.',
      );
    }

    final map = jsonDecode(response.body) as Map<String, dynamic>;
    final apiKey = map['apiKey'] as String?;
    if (apiKey == null || apiKey.isEmpty) {
      throw Exception('Resposta inválida da Pluggy: apiKey ausente.');
    }

    _cachedApiKey = apiKey;
    _cachedApiKeyExpiry = now.add(const Duration(minutes: 100));
    return apiKey;
  }

  /// Automatically discovers all connected Open Finance Items (banks)
  /// linked to the authenticated Meu Pluggy application.
  Future<List<PluggyItemInfo>> fetchItems(String apiKey) async {
    final headers = <String, String>{
      'X-API-KEY': apiKey,
      'Accept': 'application/json',
    };

    var res =
        await _client.get(Uri.parse('$baseUrl/v2/items'), headers: headers);
    if (res.statusCode == 404 || res.statusCode == 405) {
      res = await _client.get(Uri.parse('$baseUrl/items'), headers: headers);
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      return <PluggyItemInfo>[];
    }

    final decoded = jsonDecode(res.body);
    final rawList = decoded is List
        ? decoded
        : (decoded is Map<String, dynamic>
            ? (decoded['results'] as List<dynamic>? ?? <dynamic>[])
            : <dynamic>[]);

    final items = <PluggyItemInfo>[];
    for (final entry in rawList) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final id = map['id'] as String? ?? '';
      if (id.isEmpty) continue;
      final connector = map['connector'] as Map<String, dynamic>?;
      final name = (connector?['name'] as String?) ?? 'Banco Open Finance';
      final status = (map['status'] as String?) ?? 'UPDATED';
      final updatedRaw = map['lastUpdatedAt'] as String?;
      items.add(
        PluggyItemInfo(
          id: id,
          institutionName: name,
          connectorName: name,
          status: status,
          lastUpdatedAt:
              updatedRaw != null ? DateTime.tryParse(updatedRaw) : null,
        ),
      );
    }
    return items;
  }

  Future<PluggyItemInfo> fetchItem(String apiKey, String itemId) async {
    final uri = Uri.parse('$baseUrl/items/${itemId.trim()}');
    final response = await _client.get(
      uri,
      headers: <String, String>{
        'X-API-KEY': apiKey,
        'Accept': 'application/json',
      },
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Não foi possível ler o Item "$itemId" (HTTP ${response.statusCode}).',
      );
    }

    final map = jsonDecode(response.body) as Map<String, dynamic>;
    final connector = map['connector'] as Map<String, dynamic>?;
    final name = (connector?['name'] as String?) ?? 'Banco Open Finance';
    final status = (map['status'] as String?) ?? 'UPDATED';
    final updatedRaw = map['lastUpdatedAt'] as String?;
    return PluggyItemInfo(
      id: (map['id'] as String?) ?? itemId,
      institutionName: name,
      connectorName: name,
      status: status,
      lastUpdatedAt:
          updatedRaw != null ? DateTime.tryParse(updatedRaw) : null,
    );
  }

  /// Pulls all accounts, credit cards, official bills, and recent transactions
  /// directly from Pluggy API using local Client ID / Client Secret.
  Future<PluggySyncedPayload> fetchAll({
    required OpenFinanceConfig config,
    required List<LotusAccount> existingAccounts,
    required List<LotusCreditCard> existingCards,
    required List<LotusTransaction> existingTransactions,
    required List<LotusCategory> categories,
    int daysBack = 180,
  }) async {
    if (!config.hasCredentials) {
      throw Exception('Informe seu Client ID e Client Secret do Meu Pluggy.');
    }

    final apiKey = await authenticate(
      clientId: config.clientId,
      clientSecret: config.clientSecret,
    );

    final effectiveItemIds = <String>{
      ...config.itemIds.map((e) => e.trim()).where((e) => e.isNotEmpty),
    };

    if (effectiveItemIds.isEmpty) {
      final discovered = await fetchItems(apiKey);
      for (final item in discovered) {
        effectiveItemIds.add(item.id);
      }
      if (effectiveItemIds.isNotEmpty) {
        await saveConfig(
          config.copyWith(itemIds: effectiveItemIds.toList()),
        );
      }
    }

    if (effectiveItemIds.isEmpty) {
      throw Exception(
        'Nenhum banco encontrado ainda. Conecte seu banco em meu.pluggy.ai ou cole o Item ID abaixo.',
      );
    }

    final rawItems = <Map<String, dynamic>>[];
    final rawAccounts = <Map<String, dynamic>>[];
    final rawBills = <Map<String, dynamic>>[];
    final rawTransactions = <Map<String, dynamic>>[];
    final warnings = <String>[];

    final fromDate = DateTime.now().subtract(Duration(days: daysBack));
    final fromStr =
        '${fromDate.year}-${fromDate.month.toString().padLeft(2, '0')}-${fromDate.day.toString().padLeft(2, '0')}';

    for (final rawItemId in effectiveItemIds) {
      final itemId = rawItemId.trim();
      if (itemId.isEmpty) continue;

      PluggyItemInfo itemInfo;
      try {
        itemInfo = await fetchItem(apiKey, itemId);
      } catch (e) {
        warnings.add(e.toString().replaceFirst('Exception: ', ''));
        itemInfo = PluggyItemInfo(
          id: itemId,
          institutionName: 'Banco conectado',
          connectorName: 'Banco conectado',
          status: 'UNKNOWN',
        );
      }

      final accUri = Uri.parse('$baseUrl/accounts?itemId=$itemId');
      final accRes = await _client.get(
        accUri,
        headers: <String, String>{
          'X-API-KEY': apiKey,
          'Accept': 'application/json',
        },
      );

      if (accRes.statusCode < 200 || accRes.statusCode >= 300) {
        warnings.add(
          'Falha ao buscar contas do item $itemId (HTTP ${accRes.statusCode}).',
        );
        continue;
      }

      final accBody = jsonDecode(accRes.body) as Map<String, dynamic>;
      final itemAccounts = (accBody['results'] as List<dynamic>?) ?? <dynamic>[];
      var accCount = 0;
      var cardCount = 0;

      for (final entry in itemAccounts) {
        if (entry is! Map) continue;
        final accMap = Map<String, dynamic>.from(entry);
        final extAccId = accMap['id'] as String? ?? '';
        final type = (accMap['type'] as String? ?? 'BANK').toUpperCase();
        final subtype = (accMap['subtype'] as String? ?? '').toUpperCase();
        final isCredit = type == 'CREDIT' || subtype.contains('CREDIT');
        if (isCredit) {
          cardCount++;
        } else {
          accCount++;
        }

        rawAccounts.add(<String, dynamic>{
          ...accMap,
          'itemId': itemId,
          'connectorName': itemInfo.connectorName,
          'institutionName': itemInfo.institutionName,
        });

        if (isCredit && extAccId.isNotEmpty) {
          final billsRes = await _client.get(
            Uri.parse('$baseUrl/bills?accountId=$extAccId&pageSize=24'),
            headers: <String, String>{
              'X-API-KEY': apiKey,
              'Accept': 'application/json',
            },
          );
          if (billsRes.statusCode >= 200 && billsRes.statusCode < 300) {
            final billsBody =
                jsonDecode(billsRes.body) as Map<String, dynamic>;
            for (final b in (billsBody['results'] as List<dynamic>?) ??
                <dynamic>[]) {
              if (b is! Map) continue;
              rawBills.add(<String, dynamic>{
                ...Map<String, dynamic>.from(b),
                'pluggyAccountId': extAccId,
                'itemId': itemId,
              });
            }
          }
        }

        if (extAccId.isNotEmpty) {
          final accTxs = await _fetchAccountTransactions(
            apiKey: apiKey,
            accountId: extAccId,
            fromDate: fromStr,
          );
          for (final tx in accTxs) {
            rawTransactions.add(<String, dynamic>{
              ...tx,
              'pluggyAccountId': extAccId,
              'pluggyAccountType': type,
              'pluggyItemId': itemId,
            });
          }
        }
      }

      rawItems.add(
        PluggyItemInfo(
          id: itemInfo.id,
          institutionName: itemInfo.institutionName,
          connectorName: itemInfo.connectorName,
          status: itemInfo.status,
          accountCount: accCount,
          cardCount: cardCount,
          lastUpdatedAt: itemInfo.lastUpdatedAt,
        ).toMap(),
      );
    }

    final payload = parseBackendSyncResponse(
      body: <String, dynamic>{
        'items': rawItems,
        'accounts': rawAccounts,
        'bills': rawBills,
        'transactions': rawTransactions,
        'warnings': warnings,
      },
      existingAccounts: existingAccounts,
      existingCards: existingCards,
      categories: categories,
    );

    await saveCachedItems(payload.items);
    return payload;
  }

  Future<List<Map<String, dynamic>>> _fetchAccountTransactions({
    required String apiKey,
    required String accountId,
    required String fromDate,
  }) async {
    final headers = <String, String>{
      'X-API-KEY': apiKey,
      'Accept': 'application/json',
    };

    final all = <Map<String, dynamic>>[];
    String? nextUrl =
        '$baseUrl/v2/transactions?accountId=$accountId&dateFrom=$fromDate';

    for (var page = 0; page < 8 && nextUrl != null; page++) {
      final res = await _client.get(Uri.parse(nextUrl), headers: headers);
      if (res.statusCode < 200 || res.statusCode >= 300) break;

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final list = (decoded['results'] as List<dynamic>?) ?? <dynamic>[];
      for (final e in list) {
        if (e is Map) all.add(Map<String, dynamic>.from(e));
      }

      final next = decoded['next'];
      if (next is String && next.isNotEmpty) {
        nextUrl = next.startsWith('http')
            ? next
            : '$baseUrl/v2/transactions${next.startsWith('?') ? next : '?$next'}';
      } else {
        nextUrl = null;
      }
    }
    return all;
  }

  static bool _isCreditCardBillPayment(String lowerDesc, String lowerCat) {
    final isRefund = lowerDesc.contains('estorno') ||
        lowerDesc.contains('reembolso') ||
        lowerDesc.contains('refund') ||
        lowerDesc.contains('cashback') ||
        lowerDesc.contains('devolucao') ||
        lowerDesc.contains('chargeback') ||
        lowerDesc.contains('desconto') ||
        lowerDesc.contains('bonificacao') ||
        lowerDesc.contains('credito iof');
    if (isRefund) return false;

    return lowerCat.contains('credit card payment') ||
        lowerCat == 'payment' ||
        lowerDesc.contains('pagto') ||
        lowerDesc.contains('pgto') ||
        lowerDesc.contains('pagamento') ||
        lowerDesc.contains('pag boleto') ||
        lowerDesc.contains('pag fatura') ||
        lowerDesc.contains('payment received') ||
        lowerDesc.contains('deb aut') ||
        lowerDesc.contains('debito automatico') ||
        lowerDesc.contains('inclusao de pagamento') ||
        lowerDesc.contains('credito de pagamento') ||
        lowerDesc.contains('fatura paga') ||
        lowerDesc.contains('recebimento de fatura');
  }

  LotusTransaction? _mapPluggyTransaction({
    required Map<String, dynamic> rawTx,
    required String accountId,
    required LotusCreditCard? creditCard,
    required List<LotusCategory> categories,
    Map<String, String> billMonthByBillId = const <String, String>{},
    Set<String> paidBillIds = const <String>{},
    bool hasAnyCreditCard = false,
  }) {
    final rawAmount = (rawTx['amount'] as num?)?.toDouble() ?? 0.0;
    if (rawAmount == 0) return null;

    final description = (rawTx['description'] as String? ??
            rawTx['descriptionRaw'] as String? ??
            'Lançamento Open Finance')
        .trim();
    final lowerDesc = _normalizeForMatch(description);
    final lowerCat = _normalizeForMatch(rawTx['category'] as String? ?? '');
    final rawType = (rawTx['type'] as String? ?? '').toUpperCase();

    final String txType;
    if (creditCard != null) {
      if (rawType == 'CREDIT') {
        if (_isCreditCardBillPayment(lowerDesc, lowerCat)) {
          return null;
        }
        // Preserve refunds/estornos/cashback so card invoice totals match the bank!
        txType = 'estorno_cartao';
      } else {
        txType = 'despesa';
      }
    } else {
      final isInvestmentSweep = lowerCat.contains('investment') ||
          lowerCat.contains('investimento') ||
          lowerDesc.contains('invest facil') ||
          lowerDesc.contains('investf') ||
          lowerDesc.contains('aplic.invest') ||
          lowerDesc.contains('resg.invest') ||
          lowerDesc.contains('aplicacao autom') ||
          lowerDesc.contains('resgate autom') ||
          lowerDesc.contains('apl autom') ||
          lowerDesc.contains('resg autom') ||
          lowerDesc.contains('aplicacao financ') ||
          lowerDesc.contains('resgate financ') ||
          lowerDesc.contains('rende facil') ||
          lowerDesc.contains('aplicacao cdb') ||
          lowerDesc.contains('resgate cdb') ||
          lowerDesc.contains('aplic poupanca') ||
          lowerDesc.contains('resg poupanca') ||
          lowerDesc.contains('resgate invest') ||
          lowerDesc.contains('aplicacao invest');
      if (isInvestmentSweep) return null;

      final isSamePerson = lowerCat.contains('same person') ||
          lowerCat.contains('mesma titularidade') ||
          lowerDesc.contains('mesma titularidade') ||
          lowerDesc.contains('transf entre contas') ||
          lowerDesc.contains('transf.entre contas') ||
          lowerDesc.contains('entre contas proprias') ||
          lowerDesc.contains('transferencia propria');
      if (isSamePerson) return null;

      if (hasAnyCreditCard) {
        final isCardBillPayment = lowerCat.contains('credit card payment') ||
            lowerDesc.contains('pagto cartao') ||
            lowerDesc.contains('pgto cartao') ||
            lowerDesc.contains('pagamento cartao') ||
            lowerDesc.contains('pagamento de cartao') ||
            lowerDesc.contains('pagto eletronico cartao') ||
            lowerDesc.contains('fatura cartao') ||
            lowerDesc.contains('pagamento fatura') ||
            lowerDesc.contains('pagamento de fatura') ||
            lowerDesc.contains('pag fatura') ||
            lowerDesc.contains('pagto fatura') ||
            lowerDesc.contains('pgto fatura') ||
            lowerDesc.contains('bradescard') ||
            lowerDesc.contains('cartao de credito') ||
            lowerDesc.contains('cartao credito') ||
            lowerDesc.contains('visa platinum') ||
            lowerDesc.contains('deb aut cartao') ||
            lowerDesc.contains('debito automatico cartao') ||
            lowerDesc.contains('itaucard') ||
            lowerDesc.contains('nubank fatura') ||
            lowerDesc.contains('fatura nubank') ||
            lowerDesc.contains('fatura inter') ||
            lowerDesc.contains('fatura visa') ||
            lowerDesc.contains('fatura mastercard');
        if (isCardBillPayment) return null;
      }

      final isExpense =
          rawType == 'DEBIT' || (rawType.isEmpty && rawAmount < 0);
      txType = isExpense ? 'despesa' : 'receita';
    }

    final dateRaw = rawTx['date'] as String?;
    final date = (dateRaw != null ? DateTime.tryParse(dateRaw) : null) ??
        DateTime.now();

    final category = txType == 'estorno_cartao'
        ? const LotusCategory(
            id: 'cat_estorno',
            name: 'Estorno / Crédito',
            icon: '↩️',
            color: Color(0xFF10B981),
            monthlyLimit: 0,
            type: 'receita',
          )
        : BankStatementParser.suggestCategory(
            description: description,
            type: txType,
            categories: categories,
          );

    final extId = rawTx['id'] as String?;
    final paymentData = rawTx['paymentData'] as Map<String, dynamic>?;
    final ccMeta = rawTx['creditCardMetadata'] as Map<String, dynamic>?;
    final billId = (rawTx['pluggyBillId'] as String?) ??
        (ccMeta?['billId'] as String?);
    final instNum = (ccMeta?['installmentNumber'] as num?)?.toInt();
    final instTotal = (ccMeta?['totalInstallments'] as num?)?.toInt();

    final paymentMethod = creditCard != null
        ? 'Crédito'
        : ((paymentData?['paymentMethod'] as String?)
                    ?.toUpperCase()
                    .contains('PIX') ==
                true
            ? 'Pix'
            : (lowerDesc.contains('pix') ? 'Pix' : 'Débito'));

    final billMonth = creditCard != null
        ? (billId != null && billMonthByBillId.containsKey(billId)
            ? billMonthByBillId[billId]
            : LotusCreditCard.billMonthKey(
                creditCard.invoiceMonthForPurchase(date),
              ))
        : null;

    final now = DateTime.now();
    final officialBill =
        billMonth != null ? creditCard?.officialBills[billMonth] : null;
    final isPastMonthBill = creditCard != null &&
        ((officialBill?.isPaid == true) ||
            (billId != null && paidBillIds.contains(billId)) ||
            (billMonth != null &&
                billMonth.compareTo(
                      LotusCreditCard.billMonthKey(
                        DateTime(now.year, now.month, 1),
                      ),
                    ) <
                    0));

    return LotusTransaction(
      id: extId != null && extId.isNotEmpty
          ? 'tx_of_$extId'
          : 'tx_of_${DateTime.now().microsecondsSinceEpoch}',
      type: txType,
      amount: rawAmount.abs(),
      categoryId: category.id,
      categoryName: category.name,
      categoryIcon: category.icon,
      categoryColor: category.color,
      description: description,
      date: date,
      paymentMethod: paymentMethod,
      isRecurring: false,
      accountId: accountId,
      installmentNumber:
          (instTotal != null && instTotal > 1) ? instNum : null,
      installmentTotal:
          (instTotal != null && instTotal > 1) ? instTotal : null,
      creditCardId: creditCard?.id,
      billMonth: billMonth,
      externalId: extId,
      isPaid: creditCard == null || isPastMonthBill,
    );
  }

  static String _resolveInstitutionName({
    required String rawInstitution,
    required String accountName,
  }) {
    final normInst = _normalizeForMatch(rawInstitution);
    if (normInst.isNotEmpty &&
        !normInst.contains('meupluggy') &&
        !normInst.contains('meu pluggy')) {
      return rawInstitution;
    }
    final normAcc = _normalizeForMatch(accountName);
    if (normAcc.contains('bradesco') || normAcc.contains('bradescard')) {
      return 'Banco Bradesco';
    }
    if (normAcc.contains('nubank') || normAcc.contains('nu pagamentos')) {
      return 'Nubank';
    }
    if (normAcc.contains('inter')) return 'Banco Inter';
    if (normAcc.contains('itau')) return 'Itaú';
    if (normAcc.contains('mercado pago')) return 'Mercado Pago';
    if (normAcc.contains('santander')) return 'Santander';
    if (normAcc.contains('banco do brasil') || normAcc.contains('ourocard')) {
      return 'Banco do Brasil';
    }
    if (normAcc.contains('caixa')) return 'Caixa';
    if (normAcc.contains('c6')) return 'C6 Bank';
    if (normAcc.contains('btg')) return 'BTG Pactual';
    if (normAcc.contains('picpay')) return 'PicPay';
    if (normAcc.contains('pagbank') || normAcc.contains('pagseguro')) {
      return 'PagBank';
    }
    return rawInstitution;
  }

  static String? _inferBrandFromName(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('visa')) return 'Visa';
    if (lower.contains('elo')) return 'Elo';
    if (lower.contains('amex') || lower.contains('american')) return 'Amex';
    if (lower.contains('master')) return 'Mastercard';
    return null;
  }

  static String _normalizeForMatch(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c')
        .trim();
  }

  static String _formatBankAccountName({
    required String rawName,
    required String institution,
    required String accountType,
  }) {
    final base = rawName.isNotEmpty ? rawName : institution;
    final lower = base.toLowerCase();
    if (accountType == 'savings' && !lower.contains('poupan')) {
      return '$base (Poupança)';
    }
    if (accountType == 'checking' && !lower.contains('corrente')) {
      return '$base (Corrente)';
    }
    if (accountType == 'investment' && !lower.contains('invest')) {
      return '$base (Investimentos)';
    }
    return base;
  }

  static Color _brandColorForInstitution(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('nubank') || lower.contains('nu pagamentos')) {
      return const Color(0xFF820AD1);
    }
    if (lower.contains('inter')) return const Color(0xFFFF7A00);
    if (lower.contains('itaú') || lower.contains('itau')) {
      return const Color(0xFFEC7000);
    }
    if (lower.contains('bradesco')) return const Color(0xFFCC092F);
    if (lower.contains('santander')) return const Color(0xFFEC0000);
    if (lower.contains('mercado pago')) return const Color(0xFF009EE3);
    if (lower.contains('banco do brasil') || lower.contains('bb')) {
      return const Color(0xFFF5B800);
    }
    if (lower.contains('caixa')) return const Color(0xFF005CA9);
    if (lower.contains('c6')) return const Color(0xFF242424);
    if (lower.contains('btg')) return const Color(0xFF1D4ED8);
    if (lower.contains('picpay')) return const Color(0xFF11C76F);
    if (lower.contains('pagbank') || lower.contains('pagseguro')) {
      return const Color(0xFF00A859);
    }
    return const Color(0xFF10B981);
  }

  static String _normalizeBrand(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('visa')) return 'Visa';
    if (lower.contains('elo')) return 'Elo';
    if (lower.contains('amex') || lower.contains('american')) return 'Amex';
    return 'Mastercard';
  }
}
