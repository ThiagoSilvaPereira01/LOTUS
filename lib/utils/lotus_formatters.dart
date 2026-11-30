/// Utility helpers for currency parsing/formatting and Portuguese dates.
class LotusFormatters {
  LotusFormatters._();

  static const List<String> _shortMonths = <String>[
    'Jan',
    'Fev',
    'Mar',
    'Abr',
    'Mai',
    'Jun',
    'Jul',
    'Ago',
    'Set',
    'Out',
    'Nov',
    'Dez',
  ];

  /// Parses Brazilian or international currency strings like "45,90",
  /// "1.250,50", "R$ 120,00", or "45.90" into a safe double.
  static double parseAmount(String? rawValue) {
    if (rawValue == null || rawValue.trim().isEmpty) return 0.0;
    var cleaned = rawValue
        .replaceAll('R\$', '')
        .replaceAll(' ', '')
        .trim();
    if (cleaned.contains(',') && cleaned.contains('.')) {
      cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
    } else if (cleaned.contains(',')) {
      cleaned = cleaned.replaceAll(',', '.');
    }
    return double.tryParse(cleaned) ?? 0.0;
  }

  /// Formats a double into "R$ 1.250,50" (or "-R$ 120,00" for negatives).
  static String formatCurrency(double value, {bool showPlus = false}) {
    final isNegative = value < 0;
    final absVal = value.abs();
    final fixed = absVal.toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final decPart = parts[1];

    final buffer = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      final posFromEnd = intPart.length - i;
      buffer.write(intPart[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('.');
      }
    }

    final prefix = isNegative
        ? '-R\$ '
        : (showPlus && value > 0 ? '+R\$ ' : 'R\$ ');
    return '$prefix${buffer.toString()},$decPart';
  }

  /// Formats DateTime as "Nov 2026".
  static String formatMonthYear(DateTime date) {
    return '${_shortMonths[date.month - 1]} ${date.year}';
  }

  /// Formats DateTime as "Nov".
  static String formatShortMonth(DateTime date) {
    return _shortMonths[date.month - 1];
  }

  /// Formats DateTime as "30/11".
  static String formatShortDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month';
  }

  /// Moves a date by [monthDelta] months safely (anchored on day 1).
  static DateTime changeMonth(DateTime currentDate, int monthDelta) {
    return DateTime(currentDate.year, currentDate.month + monthDelta, 1);
  }

  /// Adds [monthOffset] months while preserving the original day when possible,
  /// clamping to the last valid day of the target month (e.g. Jan 31 -> Feb 28).
  static DateTime addMonthsClamped(DateTime date, int monthOffset) {
    final targetFirst = DateTime(date.year, date.month + monthOffset, 1);
    final lastDayOfMonth =
        DateTime(targetFirst.year, targetFirst.month + 1, 0).day;
    final clampedDay = date.day > lastDayOfMonth ? lastDayOfMonth : date.day;
    return DateTime(
      targetFirst.year,
      targetFirst.month,
      clampedDay,
      date.hour,
      date.minute,
      date.second,
    );
  }

  /// Splits [totalAmount] into [count] cent-accurate parts whose sum equals
  /// [totalAmount] exactly (any remainder cents go to the first installment).
  static List<double> splitInstallmentAmounts(double totalAmount, int count) {
    if (count <= 1) return <double>[totalAmount];
    final totalCents = (totalAmount * 100).round();
    final baseCents = totalCents ~/ count;
    final remainder = totalCents % count;
    return List<double>.generate(count, (index) {
      final cents = index == 0 ? baseCents + remainder : baseCents;
      return cents / 100.0;
    });
  }
}
