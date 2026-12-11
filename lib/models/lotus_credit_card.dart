import 'package:material_ui/material_ui.dart';

/// Official credit card invoice snapshot returned by Open Finance (Pluggy `/bills`).
/// Keyed by canonical due month `"YYYY-MM"`.
class LotusOfficialBillSnapshot {
  const LotusOfficialBillSnapshot({
    required this.billId,
    required this.billMonth,
    required this.totalAmount,
    required this.dueDate,
    this.closingDate,
    this.minimumPayment,
    this.isPaid = false,
  });

  final String billId;
  final String billMonth; // "YYYY-MM" (due month)
  final double totalAmount;
  final DateTime dueDate;
  final DateTime? closingDate;
  final double? minimumPayment;
  final bool isPaid;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'bill_id': billId,
      'bill_month': billMonth,
      'total_amount': totalAmount,
      'due_date': dueDate.toIso8601String(),
      'closing_date': closingDate?.toIso8601String(),
      'minimum_payment': minimumPayment,
      'is_paid': isPaid,
    };
  }

  factory LotusOfficialBillSnapshot.fromMap(Map<String, dynamic> map) {
    final rawTotal = map['total_amount'];
    final rawMin = map['minimum_payment'];
    final rawDue = map['due_date'] as String?;
    final rawClose = map['closing_date'] as String?;
    return LotusOfficialBillSnapshot(
      billId: map['bill_id'] as String? ?? '',
      billMonth: map['bill_month'] as String? ?? '',
      totalAmount: rawTotal is num ? rawTotal.toDouble() : 0.0,
      dueDate:
          (rawDue != null ? DateTime.tryParse(rawDue) : null) ?? DateTime.now(),
      closingDate: rawClose != null ? DateTime.tryParse(rawClose) : null,
      minimumPayment: rawMin is num ? rawMin.toDouble() : null,
      isPaid: map['is_paid'] as bool? ?? false,
    );
  }
}

/// Represents a dedicated credit card with real credit limit, closing day,
/// due day, linked checking account, official Open Finance bills, and linkage.
///
/// Canonical `billMonth` convention (matches Brazilian banks & Pluggy `/bills`):
/// `billMonth` ALWAYS represents the **due month** (Mês de Vencimento).
/// Example: Card closes on day 25 and is due on day 10 (`dueDay < closingDay`):
///   - Bill "2026-12" closes on 25/11/2026 and is due on 10/12/2026.
///   - A purchase on 10/11/2026 belongs to "2026-12".
///   - A purchase on 26/11/2026 or 10/12/2026 belongs to "2027-01".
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
    this.officialBills = const <String, LotusOfficialBillSnapshot>{},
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

  /// Official synced bills keyed by "YYYY-MM" (due month)
  final Map<String, LotusOfficialBillSnapshot> officialBills;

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

  /// Computes the canonical due-month (`billMonth`) that a purchase on
  /// [purchaseDate] belongs to, based on [closingDay] and [dueDay].
  DateTime invoiceMonthForPurchase(DateTime purchaseDate) {
    final closingMonth = purchaseDate.day >= closingDay
        ? DateTime(purchaseDate.year, purchaseDate.month + 1, 1)
        : DateTime(purchaseDate.year, purchaseDate.month, 1);
    if (dueDay < closingDay) {
      return DateTime(closingMonth.year, closingMonth.month + 1, 1);
    }
    return closingMonth;
  }

  /// Returns the currently open bill month for this card at [reference].
  DateTime currentOpenBillMonth([DateTime? reference]) {
    return invoiceMonthForPurchase(reference ?? DateTime.now());
  }

  /// Computes the due date for a given canonical due-month [billMonth].
  DateTime dueDateForBillMonth(DateTime billMonth) {
    final official = officialBills[billMonthKey(billMonth)];
    if (official != null) {
      return official.dueDate;
    }
    final lastDay = DateTime(billMonth.year, billMonth.month + 1, 0).day;
    final clampedDay = dueDay > lastDay ? lastDay : dueDay;
    return DateTime(billMonth.year, billMonth.month, clampedDay);
  }

  /// Computes the closing date for a given canonical due-month [billMonth].
  DateTime closingDateForBillMonth(DateTime billMonth) {
    final official = officialBills[billMonthKey(billMonth)];
    if (official?.closingDate != null) {
      return official!.closingDate!;
    }
    final closingMonth = dueDay < closingDay
        ? DateTime(billMonth.year, billMonth.month - 1, 1)
        : DateTime(billMonth.year, billMonth.month, 1);
    final lastDay = DateTime(closingMonth.year, closingMonth.month + 1, 0).day;
    final clampedDay = closingDay > lastDay ? lastDay : closingDay;
    return DateTime(closingMonth.year, closingMonth.month, clampedDay);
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
    bool clearExternalUsedLimit = false,
    DateTime? lastSyncedAt,
    Map<String, LotusOfficialBillSnapshot>? officialBills,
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
      externalUsedLimit: clearExternalUsedLimit
          ? null
          : (externalUsedLimit ?? this.externalUsedLimit),
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      officialBills: officialBills ?? this.officialBills,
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
      if (officialBills.isNotEmpty)
        'official_bills': officialBills.map(
          (k, v) => MapEntry<String, dynamic>(k, v.toMap()),
        ),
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

    final parsedBills = <String, LotusOfficialBillSnapshot>{};
    final rawBills = map['official_bills'];
    if (rawBills is Map) {
      rawBills.forEach((key, value) {
        if (value is Map) {
          parsedBills[key.toString()] = LotusOfficialBillSnapshot.fromMap(
            Map<String, dynamic>.from(value),
          );
        }
      });
    }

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
      officialBills: parsedBills,
    );
  }
}
