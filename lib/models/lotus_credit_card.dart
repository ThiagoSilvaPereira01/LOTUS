import 'package:material_ui/material_ui.dart';

/// Represents a dedicated credit card with real credit limit, closing day,
/// due day, linked checking account, and optional Open Finance linkage.
class LotusCreditCard {
  const LotusCreditCard({
    required this.id,
    required this.name,
    required this.bankName,
    required this.color,
    required this.creditLimit,
    required this.closingDay,
    required this.dueDay,
    this.lastFourDigits = '',
    this.brand = 'Mastercard',
    this.linkedAccountId = 'acc_inter',
    this.externalAccountId,
    this.externalItemId,
    this.externalUsedLimit,
    this.lastSyncedAt,
  });

  final String id;
  final String name;
  final String bankName;
  final Color color;
  final double creditLimit;
  final int closingDay; // 1..28
  final int dueDay; // 1..28
  final String lastFourDigits;
  final String brand; // Mastercard, Visa, Elo, Amex
  final String linkedAccountId;

  /// Open Finance (Pluggy) linkage fields
  final String? externalAccountId;
  final String? externalItemId;
  final double? externalUsedLimit;
  final DateTime? lastSyncedAt;

  bool get isOpenFinanceLinked =>
      externalAccountId != null && externalAccountId!.trim().isNotEmpty;

  /// Formats a DateTime into canonical invoice month key "YYYY-MM".
  static String billMonthKey(DateTime month) {
    final m = month.month.toString().padLeft(2, '0');
    return '${month.year}-$m';
  }

  /// Parses "YYYY-MM" back into a DateTime anchored on day 1.
  static DateTime? parseBillMonthKey(String? key) {
    if (key == null || !key.contains('-')) return null;
    final parts = key.split('-');
    if (parts.length != 2) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y == null || m == null || m < 1 || m > 12) return null;
    return DateTime(y, m, 1);
  }

  /// Computes which invoice month a purchase on [purchaseDate] belongs to,
  /// based on [closingDay]. Purchases on or after [closingDay] roll over
  /// to the following month's bill.
  DateTime invoiceMonthForPurchase(DateTime purchaseDate) {
    if (purchaseDate.day >= closingDay) {
      return DateTime(purchaseDate.year, purchaseDate.month + 1, 1);
    }
    return DateTime(purchaseDate.year, purchaseDate.month, 1);
  }

  /// Computes the due date for a given [billMonth].
  DateTime dueDateForBillMonth(DateTime billMonth) {
    final targetMonth = dueDay < closingDay
        ? DateTime(billMonth.year, billMonth.month + 1, 1)
        : DateTime(billMonth.year, billMonth.month, 1);
    final lastDay = DateTime(targetMonth.year, targetMonth.month + 1, 0).day;
    final clampedDay = dueDay > lastDay ? lastDay : dueDay;
    return DateTime(targetMonth.year, targetMonth.month, clampedDay);
  }

  /// Computes the closing date for a given [billMonth].
  DateTime closingDateForBillMonth(DateTime billMonth) {
    final lastDay = DateTime(billMonth.year, billMonth.month + 1, 0).day;
    final clampedDay = closingDay > lastDay ? lastDay : closingDay;
    return DateTime(billMonth.year, billMonth.month, clampedDay);
  }

  LotusCreditCard copyWith({
    String? id,
    String? name,
    String? bankName,
    Color? color,
    double? creditLimit,
    int? closingDay,
    int? dueDay,
    String? lastFourDigits,
    String? brand,
    String? linkedAccountId,
    String? externalAccountId,
    String? externalItemId,
    double? externalUsedLimit,
    DateTime? lastSyncedAt,
  }) {
    return LotusCreditCard(
      id: id ?? this.id,
      name: name ?? this.name,
      bankName: bankName ?? this.bankName,
      color: color ?? this.color,
      creditLimit: creditLimit ?? this.creditLimit,
      closingDay: closingDay ?? this.closingDay,
      dueDay: dueDay ?? this.dueDay,
      lastFourDigits: lastFourDigits ?? this.lastFourDigits,
      brand: brand ?? this.brand,
      linkedAccountId: linkedAccountId ?? this.linkedAccountId,
      externalAccountId: externalAccountId ?? this.externalAccountId,
      externalItemId: externalItemId ?? this.externalItemId,
      externalUsedLimit: externalUsedLimit ?? this.externalUsedLimit,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'bank_name': bankName,
      'color': color.toARGB32(),
      'credit_limit': creditLimit,
      'closing_day': closingDay,
      'due_day': dueDay,
      'last_four_digits': lastFourDigits,
      'brand': brand,
      'linked_account_id': linkedAccountId,
      'external_account_id': externalAccountId,
      'external_item_id': externalItemId,
      'external_used_limit': externalUsedLimit,
      'last_synced_at': lastSyncedAt?.toIso8601String(),
    };
  }

  factory LotusCreditCard.fromMap(Map<String, dynamic> map, {String? docId}) {
    final rawColor = map['color'];
    final colorInt = rawColor is int ? rawColor : 0xFF6366F1;
    final rawLimit = map['credit_limit'];
    final rawClosing = map['closing_day'];
    final rawDue = map['due_day'];
    final rawExtUsed = map['external_used_limit'];
    final rawSynced = map['last_synced_at'];

    return LotusCreditCard(
      id: docId ?? (map['id'] as String? ?? ''),
      name: map['name'] as String? ?? 'Cartão',
      bankName: map['bank_name'] as String? ?? 'Banco',
      color: Color(colorInt),
      creditLimit: rawLimit is num ? rawLimit.toDouble() : 3000.0,
      closingDay: rawClosing is num ? rawClosing.toInt().clamp(1, 28) : 25,
      dueDay: rawDue is num ? rawDue.toInt().clamp(1, 28) : 5,
      lastFourDigits: map['last_four_digits'] as String? ?? '',
      brand: map['brand'] as String? ?? 'Mastercard',
      linkedAccountId: map['linked_account_id'] as String? ?? 'acc_inter',
      externalAccountId: map['external_account_id'] as String?,
      externalItemId: map['external_item_id'] as String?,
      externalUsedLimit: rawExtUsed is num ? rawExtUsed.toDouble() : null,
      lastSyncedAt: rawSynced is String ? DateTime.tryParse(rawSynced) : null,
    );
  }
}
