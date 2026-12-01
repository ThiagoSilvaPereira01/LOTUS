import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Color;

import '../models/lotus_category.dart';
import '../models/lotus_transaction.dart';
import 'lotus_formatters.dart';

class ParsedBankTransaction {
  ParsedBankTransaction({
    required this.date,
    required this.type,
    required this.amount,
    required this.description,
    required this.paymentMethod,
    required this.suggestedCategory,
    required this.isDuplicate,
    required this.selected,
  });

  final DateTime date;
  final String type; // "receita" or "despesa"
  final double amount;
  final String description;
  final String paymentMethod;
  LotusCategory suggestedCategory;
  final bool isDuplicate;
  bool selected;
}

class BankParseResult {
  const BankParseResult({
    required this.sourceLabel,
    required this.detectedAccountId,
    required this.items,
  });

  final String sourceLabel;
  final String detectedAccountId;
  final List<ParsedBankTransaction> items;

  int get duplicateCount => items.where((i) => i.isDuplicate).length;
  int get newCount => items.where((i) => !i.isDuplicate).length;
}

/// Multi-bank statement parser calibrated for Brazilian banks:
/// - Banco Inter (.OFX and .CSV)
/// - Bradesco (.OFX and .CSV with split Crédito / Débito columns)
/// - Mercado Pago (.CSV activity reports)
/// - Generic .OFX / .CSV Brazilian bank exports
class BankStatementParser {
  BankStatementParser._();

  /// Decodes UTF-8 (removing BOM) with automatic fallback to Latin-1 (ISO-8859-1)
  /// used frequently by Bradesco and Inter exports.
  static String decodeBytes(Uint8List bytes) {
    String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } catch (_) {
      text = latin1.decode(bytes, allowInvalid: true);
    }
    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }
    return text;
  }

  static BankParseResult parse({
    required String filename,
    required String content,
    required List<LotusCategory> categories,
    required List<LotusTransaction> existingTransactions,
  }) {
    final lowerName = filename.toLowerCase();
    final trimmed = content.trim();
    final isOfx = lowerName.endsWith('.ofx') ||
        trimmed.contains('<OFX>') ||
        trimmed.contains('<STMTTRN>');

    final rawRows = isOfx ? _parseOfx(trimmed) : _parseCsv(trimmed);
    final sourceLabel = _detectBankSource(trimmed, isOfx);
    final detectedAccountId = _detectAccountId(filename, trimmed);

    final items = <ParsedBankTransaction>[];
    for (final raw in rawRows) {
      if (raw.amount <= 0) continue;
      final category = suggestCategory(
        description: raw.description,
        type: raw.type,
        categories: categories,
      );
      final duplicate = _isDuplicate(raw, existingTransactions);
      items.add(
        ParsedBankTransaction(
          date: raw.date,
          type: raw.type,
          amount: raw.amount,
          description: raw.description,
          paymentMethod: raw.paymentMethod,
          suggestedCategory: category,
          isDuplicate: duplicate,
          selected: !duplicate,
        ),
      );
    }

    items.sort((a, b) => b.date.compareTo(a.date));
    return BankParseResult(
      sourceLabel: sourceLabel,
      detectedAccountId: detectedAccountId,
      items: items,
    );
  }

  static String _detectAccountId(String filename, String content) {
    final probe = '${filename.toLowerCase()} ${content.toLowerCase()}';
    if (probe.contains('bradesco') || probe.contains('237')) {
      return 'acc_bradesco';
    }
    if (probe.contains('mercado pago') ||
        probe.contains('mercadopago') ||
        probe.contains('release_date')) {
      return 'acc_mp';
    }
    return 'acc_inter';
  }

  static String _detectBankSource(String content, bool isOfx) {
    final lower = content.toLowerCase();
    if (lower.contains('inter') || lower.contains('077')) {
      return isOfx ? 'Banco Inter (OFX)' : 'Banco Inter (CSV)';
    }
    if (lower.contains('bradesco') || lower.contains('237')) {
      return isOfx ? 'Bradesco (OFX)' : 'Bradesco (CSV)';
    }
    if (lower.contains('mercado pago') ||
        lower.contains('mercadopago') ||
        lower.contains('release_date')) {
      return 'Mercado Pago (CSV)';
    }
    return isOfx ? 'Extrato OFX' : 'Extrato CSV';
  }

  static List<_RawRow> _parseOfx(String content) {
    final results = <_RawRow>[];
    final blockRegex = RegExp(
      r'<STMTTRN>([\s\S]*?)(?:</STMTTRN>|(?=<STMTTRN>)|(?=</BANKTRANLIST>))',
      caseSensitive: false,
    );

    for (final match in blockRegex.allMatches(content)) {
      final block = match.group(1) ?? '';
      final trnType = _extractOfxTag(block, 'TRNTYPE').toUpperCase();
      final dtPosted = _extractOfxTag(block, 'DTPOSTED');
      final trnAmt = _extractOfxTag(block, 'TRNAMT');
      final memo = _extractOfxTag(block, 'MEMO');
      final name = _extractOfxTag(block, 'NAME');

      final signed = _parseSignedNumber(trnAmt);
      if (signed == null || signed == 0) continue;

      final date = _parseOfxDate(dtPosted) ?? DateTime.now();
      final descParts = <String>[
        if (name.isNotEmpty) name,
        if (memo.isNotEmpty && memo.toLowerCase() != name.toLowerCase()) memo,
      ];
      final description =
          descParts.isEmpty ? 'Lançamento bancário' : descParts.join(' - ');

      final isIncome = signed > 0 || (signed == 0 && trnType == 'CREDIT');
      final type = isIncome ? 'receita' : 'despesa';

      results.add(
        _RawRow(
          date: date,
          type: type,
          amount: signed.abs(),
          description: _cleanDescription(description),
          paymentMethod: _detectPaymentMethod(description, trnType),
        ),
      );
    }

    return results;
  }

  static String _extractOfxTag(String block, String tag) {
    final regex = RegExp(
      '<$tag>([^<\\r\\n]+)',
      caseSensitive: false,
    );
    return regex.firstMatch(block)?.group(1)?.trim() ?? '';
  }

  static DateTime? _parseOfxDate(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) return null;
    final year = int.tryParse(digits.substring(0, 4));
    final month = int.tryParse(digits.substring(4, 6));
    final day = int.tryParse(digits.substring(6, 8));
    if (year == null || month == null || day == null) return null;
    return DateTime(year, month, day, 12);
  }

  static List<_RawRow> _parseCsv(String content) {
    final lines = const LineSplitter()
        .convert(content)
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 2) return <_RawRow>[];

    // Find the real header row (skips Inter / Bradesco top metadata lines)
    var headerIndex = -1;
    var delimiter = ';';

    for (var i = 0; i < lines.length && i < 15; i++) {
      final line = lines[i];
      final semiCount = ';'.allMatches(line).length;
      final commaCount = ','.allMatches(line).length;
      final candidateDelim = semiCount >= commaCount ? ';' : ',';
      final cols = _splitCsvLine(line, candidateDelim)
          .map(_normalizeHeader)
          .toList();
      if (cols.length < 3) continue;

      final hasDateCol = cols.any(_isDateHeader);
      final hasMoneyCol = cols.any(
        (c) => _isAmountHeader(c) || _isCreditHeader(c) || _isDebitHeader(c),
      );
      if (hasDateCol && hasMoneyCol) {
        headerIndex = i;
        delimiter = candidateDelim;
        break;
      }
    }

    if (headerIndex < 0) return <_RawRow>[];

    final headers = _splitCsvLine(lines[headerIndex], delimiter)
        .map(_normalizeHeader)
        .toList();

    final dateIdx = headers.indexWhere(_isDateHeader);
    var descIdx = headers.indexWhere(
      (h) =>
          h.contains('descricao') ||
          (h.contains('lancamento') && !h.contains('data')) ||
          h.contains('estabelecimento') ||
          h.contains('description') ||
          h.contains('title') ||
          h == 'reason',
    );
    final histIdx = headers.indexWhere(
      (h) =>
          h.contains('historico') ||
          h.contains('tipo') ||
          h == 'transaction_type',
    );
    if (descIdx < 0) descIdx = histIdx;
    final amountIdx = headers.indexWhere(_isAmountHeader);
    final creditIdx = headers.indexWhere(_isCreditHeader);
    final debitIdx = headers.indexWhere(_isDebitHeader);
    final payIdx = headers.indexWhere(
      (h) => h.contains('pagamento') || h.contains('payment'),
    );

    final results = <_RawRow>[];
    for (var i = headerIndex + 1; i < lines.length; i++) {
      final cols = _splitCsvLine(lines[i], delimiter);
      if (cols.length <= dateIdx) continue;

      final date = _parseFlexibleDate(cols[dateIdx]);
      if (date == null) continue;

      double? signedAmount;
      if (creditIdx >= 0 && debitIdx >= 0) {
        final creditVal =
            creditIdx < cols.length ? _parseSignedNumber(cols[creditIdx]) : null;
        final debitVal =
            debitIdx < cols.length ? _parseSignedNumber(cols[debitIdx]) : null;
        if (creditVal != null && creditVal.abs() > 0) {
          signedAmount = creditVal.abs();
        } else if (debitVal != null && debitVal.abs() > 0) {
          signedAmount = -debitVal.abs();
        }
      } else if (amountIdx >= 0 && amountIdx < cols.length) {
        signedAmount = _parseSignedNumber(cols[amountIdx]);
      }

      if (signedAmount == null || signedAmount == 0) continue;

      final descParts = <String>[];
      if (histIdx >= 0 && histIdx < cols.length && histIdx != descIdx) {
        final h = cols[histIdx].trim();
        if (h.isNotEmpty) descParts.add(h);
      }
      if (descIdx >= 0 && descIdx < cols.length) {
        final d = cols[descIdx].trim();
        if (d.isNotEmpty &&
            !descParts.any((p) => p.toLowerCase() == d.toLowerCase())) {
          descParts.add(d);
        }
      }

      final description = descParts.isEmpty
          ? 'Lançamento importado'
          : _cleanDescription(descParts.join(' - '));

      // Skip balance summary lines like "Saldo Anterior" / "Total"
      final lowerDesc = _normalizeHeader(description);
      if (lowerDesc.startsWith('saldo anterior') ||
          lowerDesc.startsWith('saldo do dia') ||
          lowerDesc == 'total') {
        continue;
      }

      final rawPay =
          payIdx >= 0 && payIdx < cols.length ? cols[payIdx].trim() : '';

      results.add(
        _RawRow(
          date: date,
          type: signedAmount > 0 ? 'receita' : 'despesa',
          amount: signedAmount.abs(),
          description: description,
          paymentMethod: rawPay.isNotEmpty
              ? _normalizePayment(rawPay)
              : _detectPaymentMethod(description, ''),
        ),
      );
    }

    return results;
  }

  static List<String> _splitCsvLine(String line, String delimiter) {
    final fields = <String>[];
    final current = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          current.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delimiter && !inQuotes) {
        fields.add(current.toString().trim());
        current.clear();
      } else {
        current.write(ch);
      }
    }
    fields.add(current.toString().trim());
    return fields;
  }

  static String _normalizeHeader(String raw) {
    return raw
        .toLowerCase()
        .replaceAll('"', '')
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ã', 'a')
        .replaceAll('é', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ô', 'o')
        .replaceAll('õ', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ç', 'c')
        .trim();
  }

  static bool _isDateHeader(String h) =>
      h == 'data' ||
      h.startsWith('data ') ||
      h.contains('data lancamento') ||
      h == 'date' ||
      h == 'release_date' ||
      h == 'date_created';

  static bool _isAmountHeader(String h) =>
      h == 'valor' ||
      h.startsWith('valor ') ||
      h.contains('valor liquido') ||
      h == 'amount' ||
      h == 'transaction_net_amount' ||
      h == 'net_amount';

  static bool _isCreditHeader(String h) =>
      h == 'credito' || h.startsWith('credito ');

  static bool _isDebitHeader(String h) =>
      h == 'debito' || h.startsWith('debito ');

  static DateTime? _parseFlexibleDate(String raw) {
    final cleaned = raw.trim().split(' ').first.split('T').first;
    // dd/MM/yyyy or dd-MM-yyyy
    final brMatch =
        RegExp(r'^(\d{2})[/\-](\d{2})[/\-](\d{4})$').firstMatch(cleaned);
    if (brMatch != null) {
      final d = int.parse(brMatch.group(1)!);
      final m = int.parse(brMatch.group(2)!);
      final y = int.parse(brMatch.group(3)!);
      return DateTime(y, m, d, 12);
    }
    // yyyy-MM-dd or yyyy/MM/dd
    final isoMatch =
        RegExp(r'^(\d{4})[/\-](\d{2})[/\-](\d{2})$').firstMatch(cleaned);
    if (isoMatch != null) {
      final y = int.parse(isoMatch.group(1)!);
      final m = int.parse(isoMatch.group(2)!);
      final d = int.parse(isoMatch.group(3)!);
      return DateTime(y, m, d, 12);
    }
    return null;
  }

  static double? _parseSignedNumber(String raw) {
    var cleaned = raw
        .replaceAll('R\$', '')
        .replaceAll(' ', '')
        .replaceAll('"', '')
        .trim();
    if (cleaned.isEmpty || cleaned == '-') return null;

    var negative = false;
    if (cleaned.startsWith('-') ||
        (cleaned.startsWith('(') && cleaned.endsWith(')'))) {
      negative = true;
      cleaned = cleaned
          .replaceAll('-', '')
          .replaceAll('(', '')
          .replaceAll(')', '');
    } else if (cleaned.startsWith('+')) {
      cleaned = cleaned.substring(1);
    }

    final unsigned = LotusFormatters.parseAmount(cleaned);
    if (unsigned == 0) return null;
    return negative ? -unsigned : unsigned;
  }

  static String _cleanDescription(String raw) {
    return raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _normalizePayment(String raw) {
    final lower = _normalizeHeader(raw);
    if (lower.contains('pix')) return 'Pix';
    if (lower.contains('cred')) return 'Crédito';
    if (lower.contains('deb')) return 'Débito';
    if (lower.contains('dinheiro') || lower.contains('saque')) {
      return 'Dinheiro';
    }
    return 'Débito';
  }

  static String _detectPaymentMethod(String description, String trnType) {
    final lower = _normalizeHeader(description);
    if (lower.contains('pix')) return 'Pix';
    if (lower.contains('credito') ||
        lower.contains('fatura') ||
        lower.contains('parc ') ||
        lower.contains('mastercard') ||
        lower.contains('visa')) {
      return 'Crédito';
    }
    if (lower.contains('saque') || lower.contains('atm')) return 'Dinheiro';
    if (lower.contains('debito') ||
        lower.contains('compra no debito') ||
        trnType == 'POS') {
      return 'Débito';
    }
    return 'Pix';
  }

  /// Auto-categorizes Brazilian merchants and common bank descriptions.
  static LotusCategory suggestCategory({
    required String description,
    required String type,
    required List<LotusCategory> categories,
  }) {
    final typed = categories.where((c) => c.type == type).toList();
    final fallback = typed.isNotEmpty
        ? typed.first
        : (categories.isNotEmpty
            ? categories.first
            : const LotusCategory(
                id: 'cat_outros',
                name: 'Outros',
                icon: '📌',
                color: Color(0xFFE50914),
                monthlyLimit: 0,
                type: 'despesa',
              ));

    final norm = _normalizeHeader(description);

    LotusCategory? findByName(String target) {
      final normTarget = _normalizeHeader(target);
      for (final cat in typed) {
        if (_normalizeHeader(cat.name).contains(normTarget)) return cat;
      }
      return null;
    }

    if (type == 'receita') {
      if (_matchesAny(norm, <String>[
        'salario',
        'folha',
        'remuneracao',
        'pro-labore',
        'pagamento empresa',
      ])) {
        return findByName('salario') ?? fallback;
      }
      return findByName('freelance') ?? fallback;
    }

    if (_matchesAny(norm, <String>[
      'ifood',
      'rappi',
      'mercado',
      'supermercado',
      'atacadao',
      'assai',
      'carrefour',
      'pao de acucar',
      'padaria',
      'restaurante',
      'lanchonete',
      'burger',
      'pizza',
      'cafe',
      'acai',
      'mcdonald',
      'hortifruti',
      'churrascaria',
    ])) {
      return findByName('alimentacao') ?? fallback;
    }

    if (_matchesAny(norm, <String>[
      'uber',
      '99app',
      '99pop',
      'posto',
      'combustivel',
      'shell',
      'ipiranga',
      'petrobras',
      'estacionamento',
      'sem parar',
      'pedagio',
      'metro',
      'onibus',
      'bilhete',
    ])) {
      return findByName('transporte') ?? fallback;
    }

    if (_matchesAny(norm, <String>[
      'aluguel',
      'condominio',
      'enel',
      'cpfl',
      'cemig',
      'light',
      'energia',
      'sabesp',
      'copasa',
      'agua',
      'gas',
      'internet',
      'vivo',
      'claro',
      'tim',
      'iptu',
    ])) {
      return findByName('moradia') ?? fallback;
    }

    if (_matchesAny(norm, <String>[
      'netflix',
      'spotify',
      'amazon prime',
      'disney',
      'hbo',
      'youtube',
      'apple.com',
      'google one',
      'icloud',
      'openai',
      'chatgpt',
      'globoplay',
      'meli+',
      'assinatura',
    ])) {
      return findByName('assinaturas') ?? fallback;
    }

    if (_matchesAny(norm, <String>[
      'farmacia',
      'drogaria',
      'drogasil',
      'droga raia',
      'pague menos',
      'hospital',
      'clinica',
      'laboratorio',
      'medico',
      'dentista',
      'unimed',
      'amil',
      'smartfit',
      'academia',
    ])) {
      return findByName('saude') ?? fallback;
    }

    if (_matchesAny(norm, <String>[
      'cinema',
      'ingresso',
      'steam',
      'playstation',
      'xbox',
      'nintendo',
      'bar ',
      'show',
      'hotel',
      'airbnb',
      'viagem',
    ])) {
      return findByName('lazer') ?? fallback;
    }

    return fallback;
  }

  static bool _matchesAny(String text, List<String> keywords) {
    for (final kw in keywords) {
      final trimmed = kw.trim();
      if (trimmed.length <= 4) {
        if (RegExp('\\b${RegExp.escape(trimmed)}\\b').hasMatch(text)) {
          return true;
        }
      } else if (text.contains(trimmed)) {
        return true;
      }
    }
    return false;
  }

  static bool _isDuplicate(
    _RawRow candidate,
    List<LotusTransaction> existing,
  ) {
    final normDesc = _normalizeHeader(candidate.description);
    for (final tx in existing) {
      final sameDate = tx.date.year == candidate.date.year &&
          tx.date.month == candidate.date.month &&
          tx.date.day == candidate.date.day;
      if (!sameDate) continue;
      if (tx.type != candidate.type) continue;
      if ((tx.amount - candidate.amount).abs() > 0.01) continue;
      if (_normalizeHeader(tx.description) == normDesc) return true;
    }
    return false;
  }
}

class _RawRow {
  const _RawRow({
    required this.date,
    required this.type,
    required this.amount,
    required this.description,
    required this.paymentMethod,
  });

  final DateTime date;
  final String type;
  final double amount;
  final String description;
  final String paymentMethod;
}
