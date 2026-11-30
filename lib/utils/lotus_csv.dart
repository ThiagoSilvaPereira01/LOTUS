import '../models/lotus_transaction.dart';

/// Generates Excel-friendly (PT-BR) CSV with UTF-8 BOM and semicolon delimiter.
class LotusCsvBuilder {
  LotusCsvBuilder._();

  static String buildTransactionsCsv(List<LotusTransaction> transactions) {
    final buffer = StringBuffer()
      ..write('\uFEFF')
      ..writeln(
        'Data;Tipo;Categoria;Descrição;Pagamento;Parcela;Recorrente;Valor',
      );

    for (final tx in transactions) {
      final date =
          '${tx.date.day.toString().padLeft(2, '0')}/${tx.date.month.toString().padLeft(2, '0')}/${tx.date.year}';
      final type = tx.isIncome ? 'Receita' : 'Despesa';
      final installment = tx.installmentLabel ?? 'À vista';
      final recurring = tx.isRecurring ? 'Sim' : 'Não';
      final signedAmount = tx.isIncome ? tx.amount : -tx.amount;
      final amountStr = signedAmount.toStringAsFixed(2).replaceAll('.', ',');

      final row = <String>[
        date,
        type,
        _escape(tx.categoryName),
        _escape(tx.description),
        _escape(tx.paymentMethod),
        installment,
        recurring,
        amountStr,
      ].join(';');

      buffer.writeln(row);
    }

    return buffer.toString();
  }

  static String _escape(String value) {
    final sanitized = value.replaceAll('\r', ' ').replaceAll('\n', ' ');
    if (sanitized.contains(';') || sanitized.contains('"')) {
      return '"${sanitized.replaceAll('"', '""')}"';
    }
    return sanitized;
  }
}
