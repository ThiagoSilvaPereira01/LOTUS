import 'package:material_ui/material_ui.dart';

class LotusAccount {
  const LotusAccount({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    this.initialBalance = 0.0,
    this.accountType = 'checking',
    this.institution,
    this.includeInTotal = true,
    this.externalId,
    this.externalItemId,
    this.externalBalance,
    this.linkedInvestmentBalance,
    this.lastSyncedAt,
  });

  final String id;
  final String name;
  final String icon;
  final Color color;
  final double initialBalance;

  /// 'checking', 'savings', 'investment', 'wallet'
  final String accountType;
  final String? institution;
  final bool includeInTotal;

  /// Open Finance (Pluggy) linkage fields
  final String? externalId;
  final String? externalItemId;
  final double? externalBalance;
  final double? linkedInvestmentBalance;
  final DateTime? lastSyncedAt;

  bool get isOpenFinanceLinked =>
      externalId != null && externalId!.trim().isNotEmpty;

  String get accountTypeLabel {
    switch (accountType) {
      case 'savings':
        return 'Poupança';
      case 'investment':
        return 'Investimentos';
      case 'wallet':
        return 'Carteira';
      case 'checking':
      default:
        return 'Conta corrente';
    }
  }

  LotusAccount copyWith({
    String? id,
    String? name,
    String? icon,
    Color? color,
    double? initialBalance,
    String? accountType,
    String? institution,
    bool? includeInTotal,
    String? externalId,
    String? externalItemId,
    double? externalBalance,
    double? linkedInvestmentBalance,
    DateTime? lastSyncedAt,
    bool clearExternalBalance = false,
  }) {
    return LotusAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      initialBalance: initialBalance ?? this.initialBalance,
      accountType: accountType ?? this.accountType,
      institution: institution ?? this.institution,
      includeInTotal: includeInTotal ?? this.includeInTotal,
      externalId: externalId ?? this.externalId,
      externalItemId: externalItemId ?? this.externalItemId,
      externalBalance: clearExternalBalance
          ? null
          : (externalBalance ?? this.externalBalance),
      linkedInvestmentBalance:
          linkedInvestmentBalance ?? this.linkedInvestmentBalance,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'icon': icon,
      'color': color.toARGB32(),
      'initial_balance': initialBalance,
      'account_type': accountType,
      'institution': institution,
      'include_in_total': includeInTotal,
      'external_id': externalId,
      'external_item_id': externalItemId,
      'external_balance': externalBalance,
      if (linkedInvestmentBalance != null)
        'linked_investment_balance': linkedInvestmentBalance,
      'last_synced_at': lastSyncedAt?.toIso8601String(),
    };
  }

  factory LotusAccount.fromMap(Map<String, dynamic> map, {String? docId}) {
    final rawColor = map['color'];
    final colorInt = rawColor is int ? rawColor : 0xFF10B981;
    final rawInitial = map['initial_balance'];
    final initial = rawInitial is num ? rawInitial.toDouble() : 0.0;
    final rawExtBal = map['external_balance'];
    final extBal = rawExtBal is num ? rawExtBal.toDouble() : null;
    final rawInvBal = map['linked_investment_balance'];
    final invBal = rawInvBal is num ? rawInvBal.toDouble() : null;
    final rawSynced = map['last_synced_at'];
    final syncedAt =
        rawSynced is String ? DateTime.tryParse(rawSynced) : null;

    return LotusAccount(
      id: docId ?? (map['id'] as String? ?? ''),
      name: map['name'] as String? ?? 'Conta',
      icon: map['icon'] as String? ?? '🏦',
      color: Color(colorInt),
      initialBalance: initial,
      accountType: map['account_type'] as String? ?? 'checking',
      institution: map['institution'] as String?,
      includeInTotal: map['include_in_total'] as bool? ?? true,
      externalId: map['external_id'] as String?,
      externalItemId: map['external_item_id'] as String?,
      externalBalance: extBal,
      linkedInvestmentBalance: invBal,
      lastSyncedAt: syncedAt,
    );
  }
}
