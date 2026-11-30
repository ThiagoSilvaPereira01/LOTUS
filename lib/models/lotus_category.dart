import 'package:material_ui/material_ui.dart';

class LotusCategory {
  const LotusCategory({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.monthlyLimit,
    required this.type,
  });

  final String id;
  final String name;
  final String icon; // Emoji rendered natively
  final Color color;
  final double monthlyLimit;
  final String type; // "despesa" or "receita"

  bool get isExpense => type == 'despesa';
  bool get isIncome => type == 'receita';

  LotusCategory copyWith({
    String? id,
    String? name,
    String? icon,
    Color? color,
    double? monthlyLimit,
    String? type,
  }) {
    return LotusCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      monthlyLimit: monthlyLimit ?? this.monthlyLimit,
      type: type ?? this.type,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'icon': icon,
      'color': color.toARGB32(),
      'monthly_limit': monthlyLimit,
      'type': type,
    };
  }

  factory LotusCategory.fromMap(Map<String, dynamic> map, {String? docId}) {
    final rawColor = map['color'];
    final colorInt = rawColor is int ? rawColor : 0xFFE50914;
    final rawLimit = map['monthly_limit'];
    final limit = rawLimit is num ? rawLimit.toDouble() : 0.0;

    return LotusCategory(
      id: docId ?? (map['id'] as String? ?? ''),
      name: map['name'] as String? ?? 'Outros',
      icon: map['icon'] as String? ?? '📌',
      color: Color(colorInt),
      monthlyLimit: limit,
      type: map['type'] as String? ?? 'despesa',
    );
  }
}
