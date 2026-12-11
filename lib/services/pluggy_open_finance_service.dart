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
    this.lastUpdatedAt,
  });

  final String id;
  final String institutionName;
  final String status;
  final DateTime? lastUpdatedAt;
}

class PluggySyncedPayload {
  const PluggySyncedPayload({
    required this.accounts,
    required this.creditCards,
    required this.transactions,
    required this.items,
    required this.skippedDuplicates,
    required this.warnings,
  });

  final List<LotusAccount> accounts;
  final List<LotusCreditCard> creditCards;
  final List<LotusTransaction> transactions;
  final List<PluggyItemInfo> items;
  final int skippedDuplicates;
  final List<String> warnings;
}

class OpenFinanceSyncResult {
  const OpenFinanceSyncResult({
    required this.accountsSynced,
    required this.cardsSynced,
    required this.transactionsImported,
    required this.skippedDuplicates,
    required this.warnings,
  });

  final int accountsSynced;
  final int cardsSynced;
  final int transactionsImported;
  final int skippedDuplicates;
  final List<String> warnings;
}

/// Official REST client for Pluggy / Meu Pluggy Open Finance Brasil (`https://api.pluggy.ai`).
///
/// Meu Pluggy (`https://meu.pluggy.ai`) provides free, non-expiring personal
/// Open Finance access to your own Brazilian bank accounts and credit cards.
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

  /// Requests a short-lived Pluggy Connect Token from the Firebase Cloud Functions
  /// backend (keeping Client ID and Client Secret 100% off the device).
  Future<String> createConnectTokenViaBackend({String? itemId}) async {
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
        if (itemId != null && itemId.isNotEmpty) 'itemId': itemId,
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

  /// Pulls accounts, credit cards, and transactions through the Firebase Cloud
  /// Functions backend (`POST /pluggySync`), keeping Pluggy credentials server-side.
  Future<PluggySyncedPayload> fetchAllViaBackend({
    required List<LotusAccount> existingAccounts,
    required List<LotusCreditCard> existingCards,
    required List<LotusTransaction> existingTransactions,
    required List<LotusCategory> categories,
    String? newItemId,
    int daysBack = 90,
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
    final rawItems = (body['items'] as List<dynamic>?) ?? <dynamic>[];
    final rawAccounts = (body['accounts'] as List<dynamic>?) ?? <dynamic>[];
    final rawBills = (body['bills'] as List<dynamic>?) ?? <dynamic>[];
    final rawTxs = (body['transactions'] as List<dynamic>?) ?? <dynamic>[];
    final warnings = ((body['warnings'] as List<dynamic>?) ?? <dynamic>[])
        .map((e) => e.toString())
        .toList();

    // Map official Pluggy billId -> invoice month ("YYYY-MM") & paid status
    final billMonthByBillId = <String, String>{};
    final paidBillIds = <String>{};
    final now = DateTime.now();
    final startOfCurrentMonth = DateTime(now.year, now.month, 1);

    for (final entry in rawBills) {
      if (entry is! Map) continue;
      final b = Map<String, dynamic>.from(entry);
      final bid = b['id'] as String? ?? '';
      final dueRaw = b['dueDate'] as String?;
      final due = dueRaw != null ? DateTime.tryParse(dueRaw) : null;
      final payments = b['payments'];
      final hasPayments = payments is List && payments.isNotEmpty;
      if (bid.isNotEmpty && due != null) {
        final billMonthDate = DateTime(due.year, due.month, 1);
        billMonthByBillId[bid] = LotusCreditCard.billMonthKey(billMonthDate);
        if (hasPayments || billMonthDate.isBefore(startOfCurrentMonth)) {
          paidBillIds.add(bid);
        }
      }
    }

    final itemsInfo = rawItems.map((entry) {
      final m = Map<String, dynamic>.from(entry as Map);
      return PluggyItemInfo(
        id: (m['id'] as String?) ?? '',
        institutionName: (m['institutionName'] as String?) ?? 'Banco',
        status: (m['status'] as String?) ?? 'UPDATED',
        lastUpdatedAt: m['lastUpdatedAt'] is String
            ? DateTime.tryParse(m['lastUpdatedAt'] as String)
            : null,
      );
    }).toList();

    final syncedAccounts = <LotusAccount>[];
    final syncedCards = <LotusCreditCard>[];
    final cardByExtId = <String, LotusCreditCard>{};
    final accountByExtId = <String, LotusAccount>{};
    final seenExtAccIds = <String>{};

    for (final entry in rawAccounts) {
      final accMap = Map<String, dynamic>.from(entry as Map);
      final extAccId = accMap['id'] as String? ?? '';
      if (extAccId.isNotEmpty && !seenExtAccIds.add(extAccId)) continue;
      final itemId = accMap['itemId'] as String? ?? '';
      final institution =
          (accMap['institutionName'] as String?) ?? 'Banco Open Finance';
      final type = (accMap['type'] as String? ?? 'BANK').toUpperCase();
      final subtype = (accMap['subtype'] as String? ?? '').toUpperCase();
      final name = (accMap['name'] as String? ?? institution).trim();
      final balance = (accMap['balance'] as num?)?.toDouble() ?? 0.0;
      final number = (accMap['number'] as String? ?? '').trim();
      final bankColor = _brandColorForInstitution(institution);

      if (type == 'CREDIT' || subtype.contains('CREDIT')) {
        final creditData =
            accMap['creditData'] as Map<String, dynamic>? ?? <String, dynamic>{};
        final rawLimit = (creditData['creditLimit'] as num?)?.toDouble();
        final rawAvailable =
            (creditData['availableCreditLimit'] as num?)?.toDouble();
        final creditLimit = (rawLimit != null && rawLimit > 0)
            ? rawLimit
            : (rawAvailable != null
                ? (rawAvailable + balance.abs())
                : 3000.0);
        final usedLimit = (rawAvailable != null && creditLimit >= rawAvailable)
            ? (creditLimit - rawAvailable)
            : balance.abs();
        final brand = (creditData['brand'] as String?) ?? 'Mastercard';
        final closeDateRaw = creditData['balanceCloseDate'] as String?;
        final dueDateRaw = creditData['balanceDueDate'] as String?;
        final closeDate =
            closeDateRaw != null ? DateTime.tryParse(closeDateRaw) : null;
        final dueDate =
            dueDateRaw != null ? DateTime.tryParse(dueDateRaw) : null;

        final matchedCard = existingCards.cast<LotusCreditCard?>().firstWhere(
              (c) => c != null && c.externalAccountId == extAccId,
              orElse: () => null,
            );
        final digits = number.length >= 4
            ? number.substring(number.length - 4)
            : number;

        final card = LotusCreditCard(
          id: matchedCard?.id ?? 'card_of_$extAccId',
          name: name.isNotEmpty ? name : 'Cartão $institution',
          bankName: institution,
          color: matchedCard?.color ?? bankColor,
          creditLimit: creditLimit > 0 ? creditLimit : 3000.0,
          closingDay:
              (closeDate?.day ?? matchedCard?.closingDay ?? 25).clamp(1, 28),
          dueDay: (dueDate?.day ?? matchedCard?.dueDay ?? 5).clamp(1, 28),
          lastFourDigits: digits,
          brand: _normalizeBrand(brand),
          linkedAccountId: matchedCard?.linkedAccountId ??
              (existingAccounts.isNotEmpty
                  ? existingAccounts.first.id
                  : 'acc_main'),
          externalAccountId: extAccId,
          externalItemId: itemId,
          externalUsedLimit: usedLimit,
          lastSyncedAt: DateTime.now(),
        );
        syncedCards.add(card);
        cardByExtId[extAccId] = card;
      } else {
        final matchedAcc = existingAccounts.cast<LotusAccount?>().firstWhere(
              (a) => a != null && a.externalId == extAccId,
              orElse: () => null,
            );
        final accTypeKey = subtype.contains('SAVINGS')
            ? 'savings'
            : (type == 'INVESTMENT' ? 'investment' : 'checking');
        final prettyName = _formatBankAccountName(
          rawName: name,
          institution: institution,
          accountType: accTypeKey,
        );
        final account = LotusAccount(
          id: matchedAcc?.id ?? 'acc_of_$extAccId',
          name: prettyName,
          icon:
              matchedAcc?.icon ?? (accTypeKey == 'savings' ? '🐷' : '🏦'),
          color: matchedAcc?.color ?? bankColor,
          initialBalance: matchedAcc?.initialBalance ?? balance,
          accountType: accTypeKey,
          institution: institution,
          includeInTotal: matchedAcc?.includeInTotal ?? true,
          externalId: extAccId,
          externalItemId: itemId,
          externalBalance: balance,
          lastSyncedAt: DateTime.now(),
        );
        syncedAccounts.add(account);
        accountByExtId[extAccId] = account;
      }
    }

    final newTransactions = <LotusTransaction>[];
    final seenExtTxIds = <String>{};
    final hasAnyCreditCard = cardByExtId.isNotEmpty || existingCards.isNotEmpty;
    var skippedDuplicates = 0;

    for (final entry in rawTxs) {
      final rawTx = Map<String, dynamic>.from(entry as Map);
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

    var res = await _client.get(Uri.parse('$baseUrl/v2/items'), headers: headers);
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
      status: status,
      lastUpdatedAt:
          updatedRaw != null ? DateTime.tryParse(updatedRaw) : null,
    );
  }

  /// Pulls all accounts, credit cards, bills, and recent transactions for
  /// every configured Pluggy Item ID.
  Future<PluggySyncedPayload> fetchAll({
    required OpenFinanceConfig config,
    required List<LotusAccount> existingAccounts,
    required List<LotusCreditCard> existingCards,
    required List<LotusTransaction> existingTransactions,
    required List<LotusCategory> categories,
    int daysBack = 90,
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

    // Auto-discover connected items if none were pasted manually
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

    final syncedAccounts = <LotusAccount>[];
    final syncedCards = <LotusCreditCard>[];
    final newTransactions = <LotusTransaction>[];
    final itemsInfo = <PluggyItemInfo>[];
    final warnings = <String>[];
    var skippedDuplicates = 0;

    final existingExternalTxIds = existingTransactions
        .map((t) => t.externalId)
        .whereType<String>()
        .toSet();

    final fromDate = DateTime.now().subtract(Duration(days: daysBack));
    final fromStr =
        '${fromDate.year}-${fromDate.month.toString().padLeft(2, '0')}-${fromDate.day.toString().padLeft(2, '0')}';

    for (final rawItemId in effectiveItemIds) {
      final itemId = rawItemId.trim();
      if (itemId.isEmpty) continue;

      PluggyItemInfo itemInfo;
      try {
        itemInfo = await fetchItem(apiKey, itemId);
        itemsInfo.add(itemInfo);
      } catch (e) {
        warnings.add(e.toString().replaceFirst('Exception: ', ''));
        itemInfo = PluggyItemInfo(
          id: itemId,
          institutionName: 'Banco conectado',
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
      final rawAccounts = (accBody['results'] as List<dynamic>?) ?? <dynamic>[];
      final bankColor = _brandColorForInstitution(itemInfo.institutionName);

      // Keep track of first checking account in this item to link credit cards
      String? primaryBankAccountId;
      final itemHasCreditCard = existingCards.isNotEmpty ||
          rawAccounts.any((e) {
            final m = Map<String, dynamic>.from(e as Map);
            final t = (m['type'] as String? ?? '').toUpperCase();
            final s = (m['subtype'] as String? ?? '').toUpperCase();
            return t == 'CREDIT' || s.contains('CREDIT');
          });

      for (final entry in rawAccounts) {
        final accMap = Map<String, dynamic>.from(entry as Map);
        final extAccId = accMap['id'] as String? ?? '';
        final type = (accMap['type'] as String? ?? 'BANK').toUpperCase();
        final subtype = (accMap['subtype'] as String? ?? '').toUpperCase();
        final name = (accMap['name'] as String? ?? itemInfo.institutionName)
            .trim();
        final balance = (accMap['balance'] as num?)?.toDouble() ?? 0.0;
        final number = (accMap['number'] as String? ?? '').trim();

        if (type == 'CREDIT' || subtype.contains('CREDIT')) {
          final creditData =
              accMap['creditData'] as Map<String, dynamic>? ??
                  <String, dynamic>{};
          final creditLimit =
              (creditData['creditLimit'] as num?)?.toDouble() ?? 3000.0;
          final brand = (creditData['brand'] as String?) ?? 'Mastercard';
          final closeDateRaw = creditData['balanceCloseDate'] as String?;
          final dueDateRaw = creditData['balanceDueDate'] as String?;
          final closeDate =
              closeDateRaw != null ? DateTime.tryParse(closeDateRaw) : null;
          final dueDate =
              dueDateRaw != null ? DateTime.tryParse(dueDateRaw) : null;

          final matchedCard = existingCards.cast<LotusCreditCard?>().firstWhere(
                (c) => c != null && c.externalAccountId == extAccId,
                orElse: () => null,
              );

          final digits = number.length >= 4
              ? number.substring(number.length - 4)
              : number;

          final cardId = matchedCard?.id ?? 'card_of_$extAccId';
          final card = LotusCreditCard(
            id: cardId,
            name: name.isNotEmpty ? name : 'Cartão ${itemInfo.institutionName}',
            bankName: itemInfo.institutionName,
            color: matchedCard?.color ?? bankColor,
            creditLimit: creditLimit > 0 ? creditLimit : 3000.0,
            closingDay: (closeDate?.day ?? matchedCard?.closingDay ?? 25)
                .clamp(1, 28),
            dueDay:
                (dueDate?.day ?? matchedCard?.dueDay ?? 5).clamp(1, 28),
            lastFourDigits: digits,
            brand: _normalizeBrand(brand),
            linkedAccountId: primaryBankAccountId ??
                matchedCard?.linkedAccountId ??
                (existingAccounts.isNotEmpty
                    ? existingAccounts.first.id
                    : 'acc_inter'),
            externalAccountId: extAccId,
            externalItemId: itemId,
            externalUsedLimit: balance.abs(),
            lastSyncedAt: DateTime.now(),
          );
          syncedCards.add(card);

          // Fetch transactions for this credit card
          final rawTxs = await _fetchAccountTransactions(
            apiKey: apiKey,
            accountId: extAccId,
            fromDate: fromStr,
          );
          for (final rawTx in rawTxs) {
            final txId = rawTx['id'] as String? ?? '';
            if (txId.isNotEmpty && existingExternalTxIds.contains(txId)) {
              skippedDuplicates++;
              continue;
            }
            final mapped = _mapPluggyTransaction(
              rawTx: rawTx,
              accountId: card.linkedAccountId,
              creditCard: card,
              categories: categories,
            );
            if (mapped != null) {
              if (txId.isNotEmpty) existingExternalTxIds.add(txId);
              newTransactions.add(mapped);
            }
          }
        } else {
          final matchedAcc = existingAccounts.cast<LotusAccount?>().firstWhere(
                (a) => a != null && a.externalId == extAccId,
                orElse: () => null,
              );
          final accountId = matchedAcc?.id ?? 'acc_of_$extAccId';
          primaryBankAccountId ??= accountId;

          final account = LotusAccount(
            id: accountId,
            name: name.isNotEmpty ? name : itemInfo.institutionName,
            icon: matchedAcc?.icon ??
                (subtype.contains('SAVINGS') ? '🐷' : '🏦'),
            color: matchedAcc?.color ?? bankColor,
            initialBalance: matchedAcc?.initialBalance ?? balance,
            accountType: subtype.contains('SAVINGS')
                ? 'savings'
                : (type == 'INVESTMENT' ? 'investment' : 'checking'),
            institution: itemInfo.institutionName,
            includeInTotal: matchedAcc?.includeInTotal ?? true,
            externalId: extAccId,
            externalItemId: itemId,
            externalBalance: balance,
            lastSyncedAt: DateTime.now(),
          );
          syncedAccounts.add(account);

          // Fetch transactions for this bank account
          final rawTxs = await _fetchAccountTransactions(
            apiKey: apiKey,
            accountId: extAccId,
            fromDate: fromStr,
          );
          for (final rawTx in rawTxs) {
            final txId = rawTx['id'] as String? ?? '';
            if (txId.isNotEmpty && existingExternalTxIds.contains(txId)) {
              skippedDuplicates++;
              continue;
            }
            final mapped = _mapPluggyTransaction(
              rawTx: rawTx,
              accountId: account.id,
              creditCard: null,
              categories: categories,
              hasAnyCreditCard: itemHasCreditCard,
            );
            if (mapped != null) {
              if (txId.isNotEmpty) existingExternalTxIds.add(txId);
              newTransactions.add(mapped);
            }
          }
        }
      }
    }

    return PluggySyncedPayload(
      accounts: syncedAccounts,
      creditCards: syncedCards,
      transactions: newTransactions,
      items: itemsInfo,
      skippedDuplicates: skippedDuplicates,
      warnings: warnings,
    );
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

    // Pluggy v2 cursor endpoint uses `accountId` + `dateFrom` (no `pageSize`/`from`).
    final uri = Uri.parse(
      '$baseUrl/v2/transactions?accountId=$accountId&dateFrom=$fromDate',
    );
    final res = await _client.get(uri, headers: headers);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      return <Map<String, dynamic>>[];
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (decoded['results'] as List<dynamic>?) ?? <dynamic>[];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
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

    // Filter out non-cashflow Open Finance noise so Receitas & Despesas stay exact:
    // 1. Credit card CREDIT entries (bill payments / card credits are never income)
    // 2. Automatic bank investment sweeps (e.g. Bradesco Invest Fácil)
    // 3. Same-person transfers between own accounts
    // 4. Checking-account credit card bill payments (avoids double-counting card spend)
    final bool isExpense;
    if (creditCard != null) {
      if (rawType == 'CREDIT') {
        return null;
      }
      isExpense = true;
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
            lowerDesc.contains('fatura cartao') ||
            lowerDesc.contains('pagamento fatura') ||
            lowerDesc.contains('pagamento de fatura') ||
            lowerDesc.contains('pag fatura') ||
            lowerDesc.contains('bradescard') ||
            lowerDesc.contains('cartao de credito') ||
            lowerDesc.contains('cartao credito') ||
            lowerDesc.contains('visa platinum') ||
            lowerDesc.contains('deb aut cartao') ||
            lowerDesc.contains('debito automatico cartao');
        if (isCardBillPayment) return null;
      }

      isExpense = rawType == 'DEBIT' || (rawType.isEmpty && rawAmount < 0);
    }

    final txType = isExpense ? 'despesa' : 'receita';
    final dateRaw = rawTx['date'] as String?;
    final date = (dateRaw != null ? DateTime.tryParse(dateRaw) : null) ??
        DateTime.now();

    final category = BankStatementParser.suggestCategory(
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
    final isPastMonthBill = creditCard != null &&
        (billId != null && paidBillIds.contains(billId) ||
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
