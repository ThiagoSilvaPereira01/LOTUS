import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

class LotusTransaction {
  const LotusTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.categoryName,
    required this.categoryIcon,
    required this.categoryColor,
    required this.description,
    required this.date,
    required this.paymentMethod,
    required this.isRecurring,
    this.accountId = 'acc_inter',
    this.installmentGroupId,
    this.installmentNumber,
    this.installmentTotal,
  });

  final String id;
  final String type; // "receita" or "despesa"
  final double amount;
  final String categoryId;
  final String categoryName;
  final String categoryIcon;
  final Color categoryColor;
  final String description;
  final DateTime date;
  final String paymentMethod; // "Pix", "Crédito", "Débito", "Dinheiro"
  final bool isRecurring;
  final String accountId;
  final String? installmentGroupId;
  final int? installmentNumber;
  final int? installmentTotal;

  bool get isIncome => type == 'receita';
  bool get isExpense => type == 'despesa';
  bool get isInstallment =>
      installmentTotal != null && installmentTotal! > 1;

  String? get installmentLabel =>
      isInstallment ? '${installmentNumber ?? 1}/$installmentTotal' : null;

  LotusTransaction copyWith({
    String? id,
    String? type,
    double? amount,
    String? categoryId,
    String? categoryName,
    String? categoryIcon,
    Color? categoryColor,
    String? description,
    DateTime? date,
    String? paymentMethod,
    bool? isRecurring,
    String? accountId,
    String? installmentGroupId,
    int? installmentNumber,
    int? installmentTotal,
  }) {
    return LotusTransaction(
      id: id ?? this.id,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      categoryIcon: categoryIcon ?? this.categoryIcon,
      categoryColor: categoryColor ?? this.categoryColor,
      description: description ?? this.description,
      date: date ?? this.date,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      isRecurring: isRecurring ?? this.isRecurring,
      accountId: accountId ?? this.accountId,
      installmentGroupId: installmentGroupId ?? this.installmentGroupId,
      installmentNumber: installmentNumber ?? this.installmentNumber,
      installmentTotal: installmentTotal ?? this.installmentTotal,
    );
  }

  Map<String, dynamic> toMap({bool forFirestore = false}) {
    return <String, dynamic>{
      'id': id,
      'type': type,
      'amount': amount,
      'category_id': categoryId,
      'category_name': categoryName,
      'category_icon': categoryIcon,
      'category_color': categoryColor.toARGB32(),
      'description': description,
      'date': forFirestore ? Timestamp.fromDate(date) : date.toIso8601String(),
      'payment_method': paymentMethod,
      'is_recurring': isRecurring,
      'account_id': accountId,
      'installment_group_id': installmentGroupId,
      'installment_number': installmentNumber,
      'installment_total': installmentTotal,
    };
  }

  factory LotusTransaction.fromMap(Map<String, dynamic> map, {String? docId}) {
    final rawAmount = map['amount'];
    final amount = rawAmount is num ? rawAmount.toDouble() : 0.0;

    final rawColor = map['category_color'];
    final colorInt = rawColor is int ? rawColor : 0xFFE50914;

    final rawDate = map['date'];
    DateTime parsedDate;
    if (rawDate is Timestamp) {
      parsedDate = rawDate.toDate();
    } else if (rawDate is String) {
      parsedDate = DateTime.tryParse(rawDate) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }

    final rawInstNum = map['installment_number'];
    final rawInstTot = map['installment_total'];

    return LotusTransaction(
      id: docId ?? (map['id'] as String? ?? ''),
      type: map['type'] as String? ?? 'despesa',
      amount: amount,
      categoryId: map['category_id'] as String? ?? '',
      categoryName: map['category_name'] as String? ?? 'Outros',
      categoryIcon: map['category_icon'] as String? ?? '📌',
      categoryColor: Color(colorInt),
      description: map['description'] as String? ?? '',
      date: parsedDate,
      paymentMethod: map['payment_method'] as String? ?? 'Pix',
      isRecurring: map['is_recurring'] as bool? ?? false,
      accountId: map['account_id'] as String? ?? 'acc_inter',
      installmentGroupId: map['installment_group_id'] as String?,
      installmentNumber: rawInstNum is num ? rawInstNum.toInt() : null,
      installmentTotal: rawInstTot is num ? rawInstTot.toInt() : null,
    );
  }
}
