import 'package:material_ui/material_ui.dart';

class LotusAccount {
  const LotusAccount({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    this.initialBalance = 0.0,
  });

  final String id;
  final String name;
  final String icon;
  final Color color;
  final double initialBalance;

  LotusAccount copyWith({
    String? id,
    String? name,
    String? icon,
    Color? color,
    double? initialBalance,
  }) {
    return LotusAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      initialBalance: initialBalance ?? this.initialBalance,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'icon': icon,
      'color': color.toARGB32(),
      'initial_balance': initialBalance,
    };
  }

  factory LotusAccount.fromMap(Map<String, dynamic> map, {String? docId}) {
    final rawColor = map['color'];
    final colorInt = rawColor is int ? rawColor : 0xFFE50914;
    final rawInitial = map['initial_balance'];
    final initial = rawInitial is num ? rawInitial.toDouble() : 0.0;

    return LotusAccount(
      id: docId ?? (map['id'] as String? ?? ''),
      name: map['name'] as String? ?? 'Conta',
      icon: map['icon'] as String? ?? '🏦',
      color: Color(colorInt),
      initialBalance: initial,
    );
  }
}
