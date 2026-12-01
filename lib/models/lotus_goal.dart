import 'package:material_ui/material_ui.dart';

class LotusGoal {
  const LotusGoal({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.targetAmount,
    required this.currentAmount,
  });

  final String id;
  final String name;
  final String icon;
  final Color color;
  final double targetAmount;
  final double currentAmount;

  double get progress =>
      targetAmount <= 0 ? 0.0 : (currentAmount / targetAmount).clamp(0.0, 1.0);

  int get percentage =>
      targetAmount <= 0 ? 0 : (currentAmount / targetAmount * 100).round();

  double get remaining =>
      (targetAmount - currentAmount).clamp(0.0, double.infinity);

  bool get isCompleted => targetAmount > 0 && currentAmount >= targetAmount;

  LotusGoal copyWith({
    String? id,
    String? name,
    String? icon,
    Color? color,
    double? targetAmount,
    double? currentAmount,
  }) {
    return LotusGoal(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      targetAmount: targetAmount ?? this.targetAmount,
      currentAmount: currentAmount ?? this.currentAmount,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'icon': icon,
      'color': color.toARGB32(),
      'target_amount': targetAmount,
      'current_amount': currentAmount,
    };
  }

  factory LotusGoal.fromMap(Map<String, dynamic> map, {String? docId}) {
    final rawColor = map['color'];
    final colorInt = rawColor is int ? rawColor : 0xFFE50914;
    final rawTarget = map['target_amount'];
    final rawCurrent = map['current_amount'];

    return LotusGoal(
      id: docId ?? (map['id'] as String? ?? ''),
      name: map['name'] as String? ?? 'Meta',
      icon: map['icon'] as String? ?? '🎯',
      color: Color(colorInt),
      targetAmount: rawTarget is num ? rawTarget.toDouble() : 0.0,
      currentAmount: rawCurrent is num ? rawCurrent.toDouble() : 0.0,
    );
  }
}
