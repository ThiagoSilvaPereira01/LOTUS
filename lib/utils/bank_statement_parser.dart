import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color, Rect;

import 'package:syncfusion_flutter_pdf/pdf.dart'
    show PdfDocument, PdfTextExtractor, TextLine;

import '../models/lotus_category.dart';
import '../models/lotus_transaction.dart';
import 'lotus_formatters.dart';

/// Thrown when an encrypted/password-protected PDF bank statement is opened
/// without a valid password.
class PdfPasswordRequiredException implements Exception {
  const PdfPasswordRequiredException({this.wrongPassword = false});

  final bool wrongPassword;

  @override
  String toString() => wrongPassword
      ? 'Senha incorreta para abrir o PDF.'
      : 'Este PDF é protegido por senha.';
}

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
  String type; // "receita" or "despesa"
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
    this.isPdfWithoutText = false,
    this.diagnosticSample,
  });

  final String sourceLabel;
  final String detectedAccountId;
  final List<ParsedBankTransaction> items;

  /// True when a PDF file was opened successfully but had no extractable text
  /// (e.g. a scanned image PDF).
  final bool isPdfWithoutText;

  /// Short excerpt of extracted PDF text when no transactions were matched,
  /// helping users report or inspect unsupported layouts.
  final String? diagnosticSample;

  int get duplicateCount => items.where((i) => i.isDuplicate).length;
  int get newCount => items.where((i) => !i.isDuplicate).length;
}

/// Multi-bank statement parser calibrated for Brazilian banks:
/// - Banco Inter (.PDF, .OFX, .CSV)
/// - Bradesco (.PDF, .OFX, .CSV with split Crédito / Débito columns)
/// - Mercado Pago (.PDF, .CSV activity reports)
/// - Nubank, Itaú, Santander, Banco do Brasil, Caixa, C6 Bank, PicPay
/// - Generic .PDF / .OFX / .CSV Brazilian bank exports
class BankStatementParser {
  BankStatementParser._();

  static const Map<String, int> _ptMonths = <String, int>{
    'jan': 1,
    'janeiro': 1,
    'fev': 2,
    'fevereiro': 2,
    'mar': 3,
    'marco': 3,
    'abr': 4,
    'abril': 4,
    'mai': 5,
    'maio': 5,
    'jun': 6,
    'junho': 6,
    'jul': 7,
    'julho': 7,
    'ago': 8,
    'agosto': 8,
    'set': 9,
    'setembro': 9,
    'out': 10,
    'outubro': 10,
    'nov': 11,
    'novembro': 11,
    'dez': 12,
    'dezembro': 12,
  };

  /// Matches Brazilian currency amounts like "-R$ 42,90", "R$ -35,50",
  /// "+ 5.200,00", "1.250,50-", "(150,00)", "120,00 D", "450,00 C", "45,90".
  static final RegExp _pdfMoneyRegex = RegExp(
    r'(?<![\dA-Za-z])(?:([+\-])\s*)?(?:R\$\s*)?(?:([+\-])\s*)?(\(?)\s*(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})(\)?)(?:\s*([+\-DC])(?=$|\s|[^A-Za-z%]))?',
  );

  /// Returns true when [filename] ends with `.pdf` or [bytes] starts with `%PDF-`.
  static bool isPdfFile(String filename, Uint8List bytes) {
    if (filename.toLowerCase().trim().endsWith('.pdf')) return true;
    return bytes.length >= 5 &&
        bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46 && // F
        bytes[4] == 0x2D; // -
  }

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

  /// Parses raw file bytes supporting `.PDF`, `.OFX`, and `.CSV` bank statements.
  static BankParseResult parseBytes({
    required String filename,
    required Uint8List bytes,
    required List<LotusCategory> categories,
    required List<LotusTransaction> existingTransactions,
    String? pdfPassword,
  }) {
    if (isPdfFile(filename, bytes)) {
      final extracted = _extractPdfDocument(bytes, password: pdfPassword);
      final probeText = extracted.bestText;
      if (probeText.trim().isEmpty) {
        return BankParseResult(
          sourceLabel: _detectBankSource(filename, _StatementFormat.pdf),
          detectedAccountId: _detectAccountId(filename, ''),
          items: const <ParsedBankTransaction>[],
          isPdfWithoutText: true,
        );
      }

      // Pass 1: Spatial table rows (handles Crédito/Débito columns & sidebar clipping)
      final spatialOutcome = _parsePdfRowsWithMeta(
        extracted.spatialRows,
        extracted.spatialText.isNotEmpty ? extracted.spatialText : probeText,
      );

      var bestRows = spatialOutcome.rows;

      // Pass 2: Native PDF text stream order (naturally separates multi-column
      // pages like Bradesco Fatura where left table & right sidebar share Y).
      if (!spatialOutcome.hasSplitCreditDebit || bestRows.isEmpty) {
        if (extracted.streamText.trim().isNotEmpty) {
          final streamRows = _plainTextToPdfRows(extracted.streamText);
          final streamOutcome = _parsePdfRowsWithMeta(
            streamRows,
            extracted.streamText,
          );
          if (streamOutcome.rows.length > bestRows.length) {
            bestRows = streamOutcome.rows;
          }
        }
      }

      // Pass 3: Layout-preserved plain text fallback if still empty
      if (bestRows.isEmpty && extracted.layoutText.trim().isNotEmpty) {
        final layoutRows = _plainTextToPdfRows(extracted.layoutText);
        final layoutOutcome = _parsePdfRowsWithMeta(
          layoutRows,
          extracted.layoutText,
        );
        if (layoutOutcome.rows.isNotEmpty) {
          bestRows = layoutOutcome.rows;
        }
      }

      final sample = bestRows.isEmpty
          ? _buildDiagnosticSample(
              extracted.streamText.isNotEmpty
                  ? extracted.streamText
                  : probeText,
            )
          : null;

      return _buildResult(
        filename: filename,
        probeText: probeText,
        format: _StatementFormat.pdf,
        rawRows: bestRows,
        categories: categories,
        existingTransactions: existingTransactions,
        diagnosticSample: sample,
      );
    }

    final text = decodeBytes(bytes);
    return parse(
      filename: filename,
      content: text,
      categories: categories,
      existingTransactions: existingTransactions,
    );
  }

  static List<_PdfRow> _plainTextToPdfRows(String text) {
    return const LineSplitter()
        .convert(text)
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .map((line) => _PdfRow(text: line, cells: const <_PdfCell>[]))
        .toList();
  }

  static String _buildDiagnosticSample(String text) {
    final compact = text
        .replaceAll(RegExp(r'\r\n?'), '\n')
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .take(25)
        .join('\n');
    return compact.length > 700 ? '${compact.substring(0, 700)}...' : compact;
  }

  /// Parses text content from `.OFX`, `.CSV`, or pre-extracted `.PDF` text.
  static BankParseResult parse({
    required String filename,
    required String content,
    required List<LotusCategory> categories,
    required List<LotusTransaction> existingTransactions,
  }) {
    final lowerName = filename.toLowerCase();
    final trimmed = content.trim();

    if (lowerName.endsWith('.pdf')) {
      final rows = _plainTextToPdfRows(trimmed);
      final rawRows = _parsePdfRows(rows, trimmed);
      return _buildResult(
        filename: filename,
        probeText: trimmed,
        format: _StatementFormat.pdf,
        rawRows: rawRows,
        categories: categories,
        existingTransactions: existingTransactions,
        diagnosticSample:
            rawRows.isEmpty ? _buildDiagnosticSample(trimmed) : null,
      );
    }

    final isOfx = lowerName.endsWith('.ofx') ||
        trimmed.contains('<OFX>') ||
        trimmed.contains('<STMTTRN>');

    final rawRows = isOfx ? _parseOfx(trimmed) : _parseCsv(trimmed);
    return _buildResult(
      filename: filename,
      probeText: trimmed,
      format: isOfx ? _StatementFormat.ofx : _StatementFormat.csv,
      rawRows: rawRows,
      categories: categories,
      existingTransactions: existingTransactions,
    );
  }

  static BankParseResult _buildResult({
    required String filename,
    required String probeText,
    required _StatementFormat format,
    required List<_RawRow> rawRows,
    required List<LotusCategory> categories,
    required List<LotusTransaction> existingTransactions,
    String? diagnosticSample,
  }) {
    final probe = '$filename\n$probeText';
    final sourceLabel = _detectBankSource(probe, format);
    final detectedAccountId = _detectAccountId(filename, probeText);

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
      diagnosticSample: diagnosticSample,
    );
  }

  static String _detectAccountId(String filename, String content) {
    final probe = '${filename.toLowerCase()} ${content.toLowerCase()}';
    if (probe.contains('bradesco') || probe.contains('banco 237')) {
      return 'acc_bradesco';
    }
    if (probe.contains('mercado pago') ||
        probe.contains('mercadopago') ||
        probe.contains('release_date')) {
      return 'acc_mp';
    }
    if (probe.contains('inter') || probe.contains('077')) {
      return 'acc_inter';
    }
    if (probe.contains('237')) {
      return 'acc_bradesco';
    }
    return 'acc_inter';
  }

  static String _detectBankSource(String content, _StatementFormat format) {
    final lower = _normalizeHeader(content);
    final fmt = switch (format) {
      _StatementFormat.pdf => 'PDF',
      _StatementFormat.ofx => 'OFX',
      _StatementFormat.csv => 'CSV',
    };

    if (lower.contains('banco inter') ||
        lower.contains('inter s.a') ||
        lower.contains('inter_')) {
      return 'Banco Inter ($fmt)';
    }
    if (lower.contains('bradesco')) {
      return 'Bradesco ($fmt)';
    }
    if (lower.contains('mercado pago') ||
        lower.contains('mercadopago') ||
        lower.contains('release_date')) {
      return 'Mercado Pago ($fmt)';
    }
    if (lower.contains('nubank') || lower.contains('nu pagamentos')) {
      return 'Nubank ($fmt)';
    }
    if (lower.contains('itau')) {
      return 'Itaú ($fmt)';
    }
    if (lower.contains('santander')) {
      return 'Santander ($fmt)';
    }
    if (lower.contains('banco do brasil')) {
      return 'Banco do Brasil ($fmt)';
    }
    if (lower.contains('caixa economica') || lower.contains('cef ')) {
      return 'Caixa Econômica ($fmt)';
    }
    if (lower.contains('c6 bank') || lower.contains('banco c6')) {
      return 'C6 Bank ($fmt)';
    }
    if (lower.contains('picpay')) {
      return 'PicPay ($fmt)';
    }
    if (lower.contains('inter') || lower.contains('077')) {
      return 'Banco Inter ($fmt)';
    }
    if (lower.contains('237')) {
      return 'Bradesco ($fmt)';
    }
    return 'Extrato $fmt';
  }

  // -------------------------
  // PDF Extraction & Parsing
  // -------------------------

  static _ExtractedPdf _extractPdfDocument(
    Uint8List bytes, {
    String? password,
  }) {
    PdfDocument? document;
    try {
      document = PdfDocument(
        inputBytes: bytes,
        password: (password != null && password.isNotEmpty) ? password : null,
      );
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('password') ||
          msg.contains('encrypt') ||
          msg.contains('decrypt') ||
          msg.contains('protected')) {
        throw PdfPasswordRequiredException(
          wrongPassword: password != null && password.isNotEmpty,
        );
      }
      rethrow;
    }

    try {
      final extractor = PdfTextExtractor(document);
      final allRows = <_PdfRow>[];
      final spatialTextBuffer = StringBuffer();

      for (var pageIdx = 0; pageIdx < document.pages.count; pageIdx++) {
        final textLines = extractor.extractTextLines(
          startPageIndex: pageIdx,
          endPageIndex: pageIdx,
        );
        final pageRows = _reconstructPageRows(textLines);
        for (final row in pageRows) {
          allRows.add(row);
          spatialTextBuffer.writeln(row.text);
        }
      }

      String streamText = '';
      String layoutText = '';
      try {
        streamText = extractor.extractText(layoutText: false).trim();
      } catch (_) {
        streamText = '';
      }
      try {
        layoutText = extractor.extractText(layoutText: true).trim();
      } catch (_) {
        layoutText = '';
      }

      return _ExtractedPdf(
        spatialRows: allRows,
        spatialText: spatialTextBuffer.toString(),
        streamText: streamText,
        layoutText: layoutText,
      );
    } finally {
      document.dispose();
    }
  }

  /// Groups PDF words by visual Y coordinate (reconstructing true table rows
  /// even when columns are stored out of order in the PDF stream) and splits
  /// each row into horizontal cells by X gap.
  static List<_PdfRow> _reconstructPageRows(List<TextLine> lines) {
    final tokens = <_PdfToken>[];
    for (final line in lines) {
      if (line.wordCollection.isNotEmpty) {
        for (final word in line.wordCollection) {
          final text = word.text.trim();
          if (text.isEmpty) continue;
          tokens.add(_PdfToken(text: text, bounds: word.bounds));
        }
      } else {
        final text = line.text.trim();
        if (text.isEmpty) continue;
        tokens.add(_PdfToken(text: text, bounds: line.bounds));
      }
    }

    if (tokens.isEmpty) return const <_PdfRow>[];

    tokens.sort((a, b) {
      final dy = a.centerY.compareTo(b.centerY);
      if (dy != 0) return dy;
      return a.bounds.left.compareTo(b.bounds.left);
    });

    final buckets = <_RowBucket>[];
    for (final token in tokens) {
      _RowBucket? bestBucket;
      var bestDistance = double.infinity;

      for (final bucket in buckets) {
        final minHeight = math.min(token.height, bucket.avgHeight);
        final tolerance = math.max(3.8, minHeight * 0.55);
        final dist = (token.centerY - bucket.avgCenterY).abs();
        if (dist <= tolerance && dist < bestDistance) {
          bestDistance = dist;
          bestBucket = bucket;
        }
      }

      if (bestBucket != null) {
        bestBucket.add(token);
      } else {
        buckets.add(_RowBucket(token));
      }
    }

    buckets.sort((a, b) => a.avgCenterY.compareTo(b.avgCenterY));

    final rows = <_PdfRow>[];
    for (final bucket in buckets) {
      bucket.tokens.sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
      final cells = <_PdfCell>[];

      var currentText = StringBuffer(bucket.tokens.first.text);
      var currentLeft = bucket.tokens.first.bounds.left;
      var currentRight = bucket.tokens.first.bounds.right;
      var currentHeight = bucket.tokens.first.height;

      for (var i = 1; i < bucket.tokens.length; i++) {
        final token = bucket.tokens[i];
        final gap = token.bounds.left - currentRight;
        final cellGapThreshold = math.max(11.0, currentHeight * 1.25);

        if (gap > cellGapThreshold) {
          cells.add(
            _PdfCell(
              text: currentText.toString().trim(),
              left: currentLeft,
              right: currentRight,
            ),
          );
          currentText = StringBuffer(token.text);
          currentLeft = token.bounds.left;
          currentRight = token.bounds.right;
          currentHeight = token.height;
        } else {
          // Join adjacent tokens inside the same visual column.
          // Only insert a space when there is a real horizontal gap between
          // words so split glyph chunks like "05", "/", "11" or "42,", "90"
          // stay intact as "05/11" and "42,90".
          final spaceThreshold = math.max(1.4, currentHeight * 0.16);
          if (gap > spaceThreshold) {
            currentText.write(' ');
          }
          currentText.write(token.text);
          currentRight = math.max(currentRight, token.bounds.right);
          currentHeight = math.max(currentHeight, token.height);
        }
      }

      cells.add(
        _PdfCell(
          text: currentText.toString().trim(),
          left: currentLeft,
          right: currentRight,
        ),
      );

      final rowText = cells.map((c) => c.text).join('  ').trim();
      if (rowText.isNotEmpty) {
        rows.add(_PdfRow(text: rowText, cells: cells));
      }
    }

    return rows;
  }

  static List<_RawRow> _parsePdfRows(List<_PdfRow> rows, String fullText) {
    return _parsePdfRowsWithMeta(rows, fullText).rows;
  }

  static _PdfParseOutcome _parsePdfRowsWithMeta(
    List<_PdfRow> rows,
    String fullText,
  ) {
    if (rows.isEmpty) {
      return const _PdfParseOutcome(
        rows: <_RawRow>[],
        hasSplitCreditDebit: false,
      );
    }

    final periodInfo = _detectStatementPeriod(fullText);
    final normalizedFull = _normalizeHeader(fullText);
    final isCreditCardBill = _isCreditCardStatement(normalizedFull);
    final documentHasBalance =
        !isCreditCardBill && _documentMentionsBalance(normalizedFull);

    final results = <_RawRow>[];
    var columnLayout = const _PdfColumnLayout();
    var sawSplitCreditDebit = false;
    DateTime? currentDate;
    int? sectionSign; // +1 for "Total de entradas", -1 for "Total de saídas"
    String? pendingDescription;
    var pendingFromDateRow = false;
    var appendedContinuationsToLast = 0;

    for (final rawRow in rows) {
      // 1. Detect table header rows on the full row before any sidebar clipping
      final detectedHeader = _detectPdfHeaderLayout(rawRow);
      if (detectedHeader != null) {
        columnLayout = detectedHeader;
        if (detectedHeader.hasSplitCreditDebit) {
          sawSplitCreditDebit = true;
        }
        pendingDescription = null;
        pendingFromDateRow = false;
        continue;
      }

      // If a table's rightmost column boundary is known, clip out right-hand
      // sidebars (e.g. Bradesco Fatura's Limites / Taxas / Fidelidade panel)
      // that sit at the same Y coordinates as the left Lançamentos table.
      final row = _clipSidebarCells(rawRow, columnLayout);
      final line = row.text.trim();
      if (line.isEmpty) continue;

      final normLine = _normalizeHeader(line);

      // 2. Skip boilerplate/footer/legal lines immediately
      if (_isPdfNoiseLine(normLine, hasMoney: _pdfMoneyRegex.hasMatch(line))) {
        continue;
      }

      // 3. Extract leading date (if present) and strip it from the remainder
      final dateMatch = _extractLeadingPdfDate(line, periodInfo);
      if (dateMatch != null) {
        currentDate = dateMatch.date;
        pendingDescription = null;
        pendingFromDateRow = false;
        appendedContinuationsToLast = 0;
        sectionSign = null;
      }

      final remainderAfterDate = dateMatch != null
          ? line.substring(dateMatch.endIndex).trim()
          : line;
      final normRemainder = _normalizeHeader(remainderAfterDate);

      // 4. Detect Nubank/Inter section headers like "Total de entradas" / "Total de saídas"
      if (_isIncomeSectionHeader(normRemainder)) {
        sectionSign = 1;
        pendingDescription = null;
        pendingFromDateRow = false;
        continue;
      }
      if (_isExpenseSectionHeader(normRemainder)) {
        sectionSign = -1;
        pendingDescription = null;
        pendingFromDateRow = false;
        continue;
      }

      // 5. Skip balance / summary lines (e.g. "Saldo Anterior", "Saldo do dia: R$ ...", "Total")
      if (_isPdfSummaryLine(normRemainder) || _isPdfSummaryLine(normLine)) {
        pendingDescription = null;
        pendingFromDateRow = false;
        continue;
      }

      // 6. Extract monetary amounts on this row (using spatial cells when available)
      final moneyCandidates = _extractPdfMoneyCandidates(
        row: row,
        textForFallback: remainderAfterDate,
        layout: columnLayout,
      );

      // No monetary amount on this row -> date header, pending description, or continuation
      if (moneyCandidates.isEmpty) {
        if (dateMatch != null) {
          final cleanedPending = _cleanPdfDescription(remainderAfterDate);
          if (cleanedPending.isNotEmpty &&
              !_isPdfSummaryLine(_normalizeHeader(cleanedPending))) {
            pendingDescription = cleanedPending;
            pendingFromDateRow = true;
          }
        } else if (currentDate != null && !isCreditCardBill) {
          final cleanedExtra = _cleanPdfDescription(line);
          if (cleanedExtra.isNotEmpty &&
              !_isPdfNoiseLine(_normalizeHeader(cleanedExtra), hasMoney: false) &&
              !_isPdfSummaryLine(_normalizeHeader(cleanedExtra))) {
            if (pendingDescription != null) {
              pendingDescription = '$pendingDescription $cleanedExtra';
            } else if (results.isNotEmpty &&
                appendedContinuationsToLast < 1 &&
                _looksLikeContinuationLine(cleanedExtra, results.last)) {
              final prev = results.removeLast();
              final mergedDesc = _cleanDescription(
                '${prev.description} - $cleanedExtra',
              );
              results.add(
                _RawRow(
                  date: prev.date,
                  type: prev.type,
                  amount: prev.amount,
                  description: mergedDesc,
                  paymentMethod: _detectPaymentMethod(mergedDesc, ''),
                ),
              );
              appendedContinuationsToLast++;
            } else if (cleanedExtra.length >= 4 && cleanedExtra.length <= 75) {
              pendingDescription = cleanedExtra;
            }
          }
        }
        continue;
      }

      // 7. Determine transaction date.
      // On credit card invoices (faturas), every real purchase row carries its
      // own leading date (or immediately follows a dated description line).
      // Ignoring undated summary rows prevents Page 1 / sidebar tables
      // ("Limite de compras R$ 8.800,00", "Parcelamento", "Compras R$ ...")
      // from being turned into fake transactions.
      DateTime? txDate;
      var workingText = remainderAfterDate;
      if (isCreditCardBill) {
        if (dateMatch != null) {
          txDate = dateMatch.date;
        } else if (pendingFromDateRow && currentDate != null) {
          txDate = currentDate;
        } else {
          continue;
        }
      } else {
        txDate = currentDate;
        if (txDate == null) {
          final inlineDate = _extractInlineFullDate(line);
          if (inlineDate == null) {
            // Monetary figure in header/preamble before any transaction date -> skip
            continue;
          }
          txDate = inlineDate.date;
          currentDate = txDate;
          workingText =
              '${line.substring(0, inlineDate.startIndex)} ${line.substring(inlineDate.endIndex)}'
                  .trim();
        }
      }

      // 8. Pick the transaction amount (filtering out the running Saldo column)
      final picked = _selectTransactionAmount(
        candidates: moneyCandidates,
        hasBalanceColumn:
            columnLayout.balanceCol != null || documentHasBalance,
        isCreditCardBill: isCreditCardBill,
      );
      if (picked == null || picked.absAmount <= 0) continue;

      // 9. Build clean description
      var description = _buildPdfDescription(
        workingText: workingText,
        candidates: moneyCandidates,
        pendingDescription: pendingDescription,
      );
      pendingDescription = null;
      pendingFromDateRow = false;
      appendedContinuationsToLast = 0;

      if (description.isEmpty) {
        description = 'Lançamento bancário';
      }

      final normDesc = _normalizeHeader(description);
      if (_isPdfSummaryLine(normDesc)) {
        continue;
      }

      // Skip previous-invoice payment rows on credit card bills
      // (e.g. Bradesco "09/11 PAGTO ANTECIPADO PIX 2.315,22 -")
      if (isCreditCardBill && _isCreditBillPaymentLine(normDesc)) {
        continue;
      }

      // 10. Resolve income ("receita") vs expense ("despesa")
      final isIncome = _resolvePdfIsIncome(
        candidate: picked,
        description: description,
        sectionSign: sectionSign,
        isCreditCardBill: isCreditCardBill,
      );

      final paymentMethod = isCreditCardBill
          ? 'Crédito'
          : _detectPaymentMethod(description, '');

      results.add(
        _RawRow(
          date: txDate,
          type: isIncome ? 'receita' : 'despesa',
          amount: picked.absAmount,
          description: description,
          paymentMethod: paymentMethod,
        ),
      );
    }

    return _PdfParseOutcome(
      rows: results,
      hasSplitCreditDebit: sawSplitCreditDebit,
    );
  }

  static _PdfRow _clipSidebarCells(_PdfRow row, _PdfColumnLayout layout) {
    final maxX = layout.tableMaxX;
    if (maxX == null || row.cells.isEmpty) return row;
    final clipped = row.cells.where((c) => c.left <= maxX).toList();
    if (clipped.length == row.cells.length) return row;
    return _PdfRow(
      text: clipped.map((c) => c.text).join('  ').trim(),
      cells: clipped,
    );
  }

  static bool _isCreditBillPaymentLine(String normDesc) {
    return normDesc.startsWith('pagto antecipado') ||
        normDesc.startsWith('pagamento antecipado') ||
        normDesc.startsWith('pagamento de fatura') ||
        normDesc.startsWith('pagamento fatura') ||
        normDesc.startsWith('pagto fatura') ||
        normDesc.startsWith('pagamento recebido') ||
        normDesc.startsWith('pagamento efetuado') ||
        normDesc.startsWith('debito automatico fatura');
  }

  static _StatementPeriod _detectStatementPeriod(String fullText) {
    final nowYear = DateTime.now().year;

    // Look for explicit date range like "15/12/2025 a 15/01/2026" or "01-11-2026 até 30-11-2026"
    final rangeNumeric = RegExp(
      r'(\d{2})[/\-\.](\d{2})[/\-\.](\d{4})\s*(?:a|ate|até|e|-)\s*(\d{2})[/\-\.](\d{2})[/\-\.](\d{4})',
      caseSensitive: false,
    ).firstMatch(fullText);
    if (rangeNumeric != null) {
      final startMonth = int.tryParse(rangeNumeric.group(2)!);
      final startYear = int.tryParse(rangeNumeric.group(3)!);
      final endMonth = int.tryParse(rangeNumeric.group(5)!);
      final endYear = int.tryParse(rangeNumeric.group(6)!);
      if (startMonth != null &&
          startYear != null &&
          endMonth != null &&
          endYear != null) {
        return _StatementPeriod(
          defaultYear: endYear,
          startMonth: startMonth,
          startYear: startYear,
          endMonth: endMonth,
          endYear: endYear,
        );
      }
    }

    // Look for "01 NOV 2026 a 30 NOV 2026"
    final rangeShortMonth = RegExp(
      r'(\d{1,2})\s+([A-Za-zçÇ]{3,9})\.?\s+(\d{4})\s*(?:a|ate|até|e|-)\s*(\d{1,2})\s+([A-Za-zçÇ]{3,9})\.?\s+(\d{4})',
      caseSensitive: false,
    ).firstMatch(fullText);
    if (rangeShortMonth != null) {
      final sm = _parsePtMonth(rangeShortMonth.group(2)!);
      final sy = int.tryParse(rangeShortMonth.group(3)!);
      final em = _parsePtMonth(rangeShortMonth.group(5)!);
      final ey = int.tryParse(rangeShortMonth.group(6)!);
      if (sm != null && sy != null && em != null && ey != null) {
        return _StatementPeriod(
          defaultYear: ey,
          startMonth: sm,
          startYear: sy,
          endMonth: em,
          endYear: ey,
        );
      }
    }

    // Look for credit card invoice due date like "Vencimento 10/12/2026" or "Vencimento\n10/12/2026"
    final dueMatch = RegExp(
      r'vencimento[\s:]*(\d{2})[/\-\.](\d{2})[/\-\.](\d{4})',
      caseSensitive: false,
    ).firstMatch(fullText);
    if (dueMatch != null) {
      final dm = int.tryParse(dueMatch.group(2)!);
      final dy = int.tryParse(dueMatch.group(3)!);
      if (dm != null && dy != null) {
        return _StatementPeriod(
          defaultYear: dy,
          dueMonth: dm,
          dueYear: dy,
        );
      }
    }

    // Fallback: pick most frequent plausible year (2015..2040)
    final yearCounts = <int, int>{};
    for (final match in RegExp(r'\b(20[1-3]\d)\b').allMatches(fullText)) {
      final y = int.tryParse(match.group(1)!);
      if (y != null) {
        yearCounts[y] = (yearCounts[y] ?? 0) + 1;
      }
    }
    if (yearCounts.isNotEmpty) {
      final best = yearCounts.entries.reduce(
        (a, b) => a.value >= b.value ? a : b,
      );
      return _StatementPeriod(defaultYear: best.key);
    }

    return _StatementPeriod(defaultYear: nowYear);
  }

  static bool _isCreditCardStatement(String normFullText) {
    final hasBillSignals = (normFullText.contains('fatura') ||
            normFullText.contains('numero do cartao')) &&
        (normFullText.contains('vencimento') ||
            normFullText.contains('pagamento minimo') ||
            normFullText.contains('total da fatura') ||
            normFullText.contains('cartao de credito') ||
            normFullText.contains('limite total') ||
            normFullText.contains('limite de compras') ||
            normFullText.contains('fatura mensal'));
    final hasCheckingSignals = normFullText.contains('extrato conta corrente') ||
        normFullText.contains('extrato de conta') ||
        normFullText.contains('saldo do dia') ||
        normFullText.contains('total de entradas');
    return hasBillSignals && !hasCheckingSignals;
  }

  static bool _documentMentionsBalance(String normFullText) {
    return normFullText.contains('saldo (r\$)') ||
        normFullText.contains('saldo r\$') ||
        normFullText.contains('saldo por transacao') ||
        normFullText.contains('saldo apos') ||
        normFullText.contains('saldo do dia') ||
        normFullText.contains('saldo anterior') ||
        RegExp(r'\bvalor\b.*\bsaldo\b').hasMatch(normFullText) ||
        RegExp(r'\bdebito\b.*\bsaldo\b').hasMatch(normFullText);
  }

  static _PdfColumnLayout? _detectPdfHeaderLayout(_PdfRow row) {
    if (row.cells.isEmpty) {
      // Plain-text fallback: detect header line so it gets skipped
      final norm = _normalizeHeader(row.text);
      final hits = <bool>[
        norm.contains('data'),
        norm.contains('lancamento') ||
            norm.contains('descricao') ||
            norm.contains('historico'),
        norm.contains('valor') ||
            norm.contains('credito') ||
            norm.contains('debito') ||
            norm.contains('r\$'),
        norm.contains('saldo') || norm.contains('cidade'),
      ].where((b) => b).length;
      if (hits >= 3 && !_pdfMoneyRegex.hasMatch(row.text)) {
        return const _PdfColumnLayout();
      }
      return null;
    }

    _ColumnBand? creditCol;
    _ColumnBand? debitCol;
    _ColumnBand? amountCol;
    _ColumnBand? balanceCol;
    var hasDate = false;
    var hasDesc = false;

    for (final cell in row.cells) {
      final norm = _normalizeHeader(cell.text);
      if (norm.isEmpty) continue;
      if (norm == 'data' ||
          norm.startsWith('data ') ||
          norm.contains('data lancamento')) {
        hasDate = true;
      } else if (norm.contains('lancamento') ||
          norm.contains('descricao') ||
          norm.contains('historico') ||
          norm.contains('estabelecimento')) {
        hasDesc = true;
      } else if (norm == 'credito' ||
          norm.startsWith('credito ') ||
          norm.contains('credito (') ||
          norm == 'entradas') {
        creditCol = _ColumnBand(left: cell.left, right: cell.right);
      } else if (norm == 'debito' ||
          norm.startsWith('debito ') ||
          norm.contains('debito (') ||
          norm == 'saidas') {
        debitCol = _ColumnBand(left: cell.left, right: cell.right);
      } else if (norm == 'valor' ||
          norm.startsWith('valor ') ||
          norm.contains('valor (') ||
          norm == 'r\$' ||
          norm.endsWith(' r\$')) {
        amountCol = _ColumnBand(left: cell.left, right: cell.right);
      } else if (norm == 'saldo' ||
          norm.startsWith('saldo ') ||
          norm.contains('saldo (')) {
        balanceCol = _ColumnBand(left: cell.left, right: cell.right);
      }
    }

    final moneyColsCount = <Object?>[
      creditCol,
      debitCol,
      amountCol,
      balanceCol,
    ].where((c) => c != null).length;

    if ((hasDate || hasDesc) && moneyColsCount >= 1) {
      return _PdfColumnLayout(
        creditCol: creditCol,
        debitCol: debitCol,
        amountCol: amountCol,
        balanceCol: balanceCol,
      );
    }
    return null;
  }

  static List<_PdfMoneyCandidate> _extractPdfMoneyCandidates({
    required _PdfRow row,
    required String textForFallback,
    required _PdfColumnLayout layout,
  }) {
    final candidates = <_PdfMoneyCandidate>[];

    if (row.cells.isNotEmpty) {
      for (final cell in row.cells) {
        final matches = _findMoneyMatchesInText(cell.text);
        for (final match in matches) {
          final role = layout.classifyCell(cell);
          candidates.add(
            _PdfMoneyCandidate(
              raw: match.raw,
              absAmount: match.absAmount,
              explicitSign: match.explicitSign,
              columnRole: role,
            ),
          );
        }
      }
      if (candidates.isNotEmpty) {
        return candidates;
      }
    }

    // Fallback: parse money directly from text
    for (final match in _findMoneyMatchesInText(textForFallback)) {
      candidates.add(
        _PdfMoneyCandidate(
          raw: match.raw,
          absAmount: match.absAmount,
          explicitSign: match.explicitSign,
          columnRole: _PdfColumnRole.unknown,
        ),
      );
    }
    return candidates;
  }

  static List<_MoneyTokenMatch> _findMoneyMatchesInText(String text) {
    final matches = <_MoneyTokenMatch>[];
    for (final m in _pdfMoneyRegex.allMatches(text)) {
      // Ignore percentages like "100,00%" or "1,25 %"
      final after = text.substring(m.end).trimLeft();
      if (after.startsWith('%')) continue;

      final numberPart = m.group(4);
      if (numberPart == null) continue;
      final value = LotusFormatters.parseAmount(numberPart);
      if (value <= 0) continue;

      final prefixSign1 = m.group(1);
      final prefixSign2 = m.group(2);
      final openParen = m.group(3) ?? '';
      final closeParen = m.group(5) ?? '';
      final suffix = m.group(6);

      int? explicitSign;
      if (prefixSign1 == '-' ||
          prefixSign2 == '-' ||
          suffix == '-' ||
          suffix == 'D' ||
          (openParen == '(' && closeParen == ')')) {
        explicitSign = -1;
      } else if (prefixSign1 == '+' ||
          prefixSign2 == '+' ||
          suffix == '+' ||
          suffix == 'C') {
        explicitSign = 1;
      }

      matches.add(
        _MoneyTokenMatch(
          raw: m.group(0)!,
          absAmount: value,
          explicitSign: explicitSign,
        ),
      );
    }
    return matches;
  }

  static _PdfMoneyCandidate? _selectTransactionAmount({
    required List<_PdfMoneyCandidate> candidates,
    required bool hasBalanceColumn,
    required bool isCreditCardBill,
  }) {
    if (candidates.isEmpty) return null;
    if (candidates.length == 1) {
      // If the only numeric figure on the row sits strictly in the Saldo column, skip it
      if (candidates.first.columnRole == _PdfColumnRole.balance) return null;
      return candidates.first;
    }

    // 1. Prefer explicitly classified credit/debit/amount cells over balance cells
    final nonBalance = candidates
        .where((c) => c.columnRole != _PdfColumnRole.balance)
        .toList();
    if (nonBalance.length == 1) {
      return nonBalance.first;
    }

    final pool = nonBalance.isNotEmpty ? nonBalance : candidates;
    if (pool.length == 1) return pool.first;

    // 2. If there are 2+ amounts and the statement has a running Saldo column,
    // the rightmost amount is Saldo and the second-to-last is the transaction value.
    if (hasBalanceColumn) {
      return pool[pool.length - 2];
    }

    final secondLast = pool[pool.length - 2];
    final last = pool.last;

    // 3. Banco do Brasil / Caixa format: both transaction and balance have D/C suffix
    // e.g. "120,00 D   880,00 C" -> first is transaction, last is running balance.
    final dcSuffix = RegExp(r'[DC]$');
    if (dcSuffix.hasMatch(secondLast.raw.trim()) &&
        dcSuffix.hasMatch(last.raw.trim())) {
      return secondLast;
    }

    // 4. If the second-to-last carries an explicit +/-/D/C sign and the last doesn't,
    // the last is almost certainly a running balance.
    if (secondLast.explicitSign != null && last.explicitSign == null) {
      return secondLast;
    }

    // 5. On checking account statements (not credit card bills), 2 trailing amounts
    // almost always represent [Valor, Saldo].
    if (!isCreditCardBill && pool.length == 2) {
      return secondLast;
    }

    // 6. Default (e.g. fatura or line where description contained a price): pick last
    return last;
  }

  static bool _resolvePdfIsIncome({
    required _PdfMoneyCandidate candidate,
    required String description,
    required int? sectionSign,
    required bool isCreditCardBill,
  }) {
    // 1. Explicit sign (-, +, D, C, parentheses)
    if (candidate.explicitSign != null) {
      // On credit card bills, "-R$ 50,00" is a credit/refund, while "+R$ 50,00" is rare
      if (isCreditCardBill && candidate.explicitSign! < 0) {
        final norm = _normalizeHeader(description);
        if (norm.contains('estorno') ||
            norm.contains('credito') ||
            norm.contains('cashback') ||
            norm.contains('reembolso') ||
            norm.contains('desconto')) {
          return true;
        }
      }
      return candidate.explicitSign! > 0;
    }

    // 2. Column position from table header (Bradesco Crédito / Débito columns)
    if (candidate.columnRole == _PdfColumnRole.credit) return true;
    if (candidate.columnRole == _PdfColumnRole.debit) return false;

    // 3. Active section ("Total de entradas" vs "Total de saídas")
    if (sectionSign != null) return sectionSign > 0;

    // 4. Credit card invoice unsigned rows are expenses unless explicitly a refund/credit
    final norm = _normalizeHeader(description);
    if (isCreditCardBill) {
      return _matchesAny(norm, const <String>[
        'estorno',
        'reembolso',
        'cashback',
        'credito na fatura',
      ]);
    }

    // 5. Portuguese banking description heuristics
    if (_matchesAny(norm, const <String>[
      'pix recebido',
      'transferencia recebida',
      'ted recebida',
      'doc recebido',
      'recebido',
      'recebida',
      'deposito',
      'credito em conta',
      'cred pix',
      'cred ted',
      'estorno',
      'reembolso',
      'cashback',
      'salario',
      'rendimento',
      'dividendos',
      'proventos',
      'resgate',
      'pagamento recebido',
      'venda',
    ])) {
      return true;
    }

    if (_matchesAny(norm, const <String>[
      'pix enviado',
      'transferencia enviada',
      'ted enviada',
      'enviado',
      'enviada',
      'compra',
      'pagamento',
      'pagto',
      'debito',
      'deb pix',
      'deb aut',
      'boleto',
      'fatura',
      'saque',
      'tarifa',
      'taxa',
      'iof',
      'anuidade',
      'juros',
      'aplicacao',
      'recarga',
      'parcela',
    ])) {
      return false;
    }

    return false;
  }

  static _PdfDateMatch? _extractLeadingPdfDate(
    String line,
    _StatementPeriod period,
  ) {
    var offset = 0;
    final leadingWs = RegExp(r'^\s*').firstMatch(line);
    if (leadingWs != null) offset = leadingWs.end;

    // Optional weekday prefix like "Sábado, " or "Seg - "
    final weekdayMatch = RegExp(
      r'^(?:seg(?:unda)?|ter(?:ca|ça)?|qua(?:rta)?|qui(?:nta)?|sex(?:ta)?|sab(?:ado)?|sáb(?:ado)?|dom(?:ingo)?)(?:-feira)?[,\s\-]+',
      caseSensitive: false,
    ).firstMatch(line.substring(offset));
    if (weekdayMatch != null) {
      offset += weekdayMatch.end;
    }

    final sub = line.substring(offset);

    // 1. dd/MM/yyyy or dd-MM-yyyy or dd.MM.yyyy
    final fullBr = RegExp(r'^(\d{1,2})[/\-\.](\d{2})[/\-\.](\d{4})\b')
        .firstMatch(sub);
    if (fullBr != null) {
      final d = int.tryParse(fullBr.group(1)!);
      final m = int.tryParse(fullBr.group(2)!);
      final y = int.tryParse(fullBr.group(3)!);
      final dt = _safeDate(y, m, d);
      if (dt != null) {
        return _PdfDateMatch(date: dt, startIndex: offset, endIndex: offset + fullBr.end);
      }
    }

    // 2. yyyy-MM-dd
    final iso = RegExp(r'^(\d{4})[/\-](\d{2})[/\-](\d{2})\b').firstMatch(sub);
    if (iso != null) {
      final y = int.tryParse(iso.group(1)!);
      final m = int.tryParse(iso.group(2)!);
      final d = int.tryParse(iso.group(3)!);
      final dt = _safeDate(y, m, d);
      if (dt != null) {
        return _PdfDateMatch(date: dt, startIndex: offset, endIndex: offset + iso.end);
      }
    }

    // 3. dd/MM/yy
    final shortYearBr =
        RegExp(r'^(\d{2})[/\-\.](\d{2})[/\-\.](\d{2})\b').firstMatch(sub);
    if (shortYearBr != null) {
      final d = int.tryParse(shortYearBr.group(1)!);
      final m = int.tryParse(shortYearBr.group(2)!);
      final yy = int.tryParse(shortYearBr.group(3)!);
      final dt = _safeDate(yy != null ? 2000 + yy : null, m, d);
      if (dt != null) {
        return _PdfDateMatch(
          date: dt,
          startIndex: offset,
          endIndex: offset + shortYearBr.end,
        );
      }
    }

    // 4. Portuguese long date: "14 de Novembro de 2026" or "5 de nov. de 2026"
    final ptLong = RegExp(
      r'^(\d{1,2})\s+de\s+([A-Za-zçÇáéíóúâêôãõ]+)\.?\s+(?:de\s+)?(\d{4})\b',
      caseSensitive: false,
    ).firstMatch(sub);
    if (ptLong != null) {
      final d = int.tryParse(ptLong.group(1)!);
      final m = _parsePtMonth(ptLong.group(2)!);
      final y = int.tryParse(ptLong.group(3)!);
      final dt = _safeDate(y, m, d);
      if (dt != null) {
        return _PdfDateMatch(
          date: dt,
          startIndex: offset,
          endIndex: offset + ptLong.end,
        );
      }
    }

    // 4b. Portuguese long date without year: "14 de Novembro"
    final ptLongNoYear = RegExp(
      r'^(\d{1,2})\s+de\s+([A-Za-zçÇáéíóúâêôãõ]+)\.?\b',
      caseSensitive: false,
    ).firstMatch(sub);
    if (ptLongNoYear != null) {
      final d = int.tryParse(ptLongNoYear.group(1)!);
      final m = _parsePtMonth(ptLongNoYear.group(2)!);
      if (m != null) {
        final y = period.resolveYearForMonth(m);
        final dt = _safeDate(y, m, d);
        if (dt != null) {
          return _PdfDateMatch(
            date: dt,
            startIndex: offset,
            endIndex: offset + ptLongNoYear.end,
          );
        }
      }
    }

    // 5. Short month with year: "14 NOV 2026"
    final ptShortYear = RegExp(
      r'^(\d{1,2})\s+([A-Za-zçÇáéíóúâêôãõ]{3,9})\.?\s+(\d{4})\b',
      caseSensitive: false,
    ).firstMatch(sub);
    if (ptShortYear != null) {
      final d = int.tryParse(ptShortYear.group(1)!);
      final m = _parsePtMonth(ptShortYear.group(2)!);
      final y = int.tryParse(ptShortYear.group(3)!);
      final dt = _safeDate(y, m, d);
      if (dt != null) {
        return _PdfDateMatch(
          date: dt,
          startIndex: offset,
          endIndex: offset + ptShortYear.end,
        );
      }
    }

    // 6. Short month without year: "14 NOV"
    final ptShortNoYear = RegExp(
      r'^(\d{1,2})\s+([A-Za-zçÇáéíóúâêôãõ]{3,9})\b',
      caseSensitive: false,
    ).firstMatch(sub);
    if (ptShortNoYear != null) {
      final d = int.tryParse(ptShortNoYear.group(1)!);
      final m = _parsePtMonth(ptShortNoYear.group(2)!);
      if (m != null) {
        final y = period.resolveYearForMonth(m);
        final dt = _safeDate(y, m, d);
        if (dt != null) {
          return _PdfDateMatch(
            date: dt,
            startIndex: offset,
            endIndex: offset + ptShortNoYear.end,
          );
        }
      }
    }

    // 7. Numeric dd/MM without year: "14/11" or "5/11" (only at start of row)
    final shortBr = RegExp(r'^(\d{1,2})[/\-](\d{2})\b').firstMatch(sub);
    if (shortBr != null) {
      final d = int.tryParse(shortBr.group(1)!);
      final m = int.tryParse(shortBr.group(2)!);
      if (m != null && m >= 1 && m <= 12) {
        final y = period.resolveYearForMonth(m);
        final dt = _safeDate(y, m, d);
        if (dt != null) {
          return _PdfDateMatch(
            date: dt,
            startIndex: offset,
            endIndex: offset + shortBr.end,
          );
        }
      }
    }

    return null;
  }

  static _PdfDateMatch? _extractInlineFullDate(String line) {
    final match = RegExp(r'\b(\d{2})[/\-\.](\d{2})[/\-\.](\d{4})\b')
        .firstMatch(line);
    if (match == null) return null;
    final d = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    final y = int.tryParse(match.group(3)!);
    final dt = _safeDate(y, m, d);
    if (dt == null) return null;
    return _PdfDateMatch(
      date: dt,
      startIndex: match.start,
      endIndex: match.end,
    );
  }

  static int? _parsePtMonth(String raw) {
    final norm = _normalizeHeader(raw).replaceAll('.', '');
    return _ptMonths[norm];
  }

  static DateTime? _safeDate(int? year, int? month, int? day) {
    if (year == null || month == null || day == null) return null;
    if (year < 2000 || year > 2100) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    final dt = DateTime(year, month, day, 12);
    if (dt.month != month || dt.day != day) return null;
    return dt;
  }

  static bool _isIncomeSectionHeader(String normText) {
    return normText.startsWith('total de entradas') ||
        normText == 'entradas' ||
        normText.startsWith('entradas do dia');
  }

  static bool _isExpenseSectionHeader(String normText) {
    return normText.startsWith('total de saidas') ||
        normText == 'saidas' ||
        normText.startsWith('saidas do dia');
  }

  static bool _isPdfSummaryLine(String normText) {
    if (normText.isEmpty) return false;
    const summaryPrefixes = <String>[
      'saldo anterior',
      'saldo inicial',
      'saldo final',
      'saldo atual',
      'saldo total',
      'saldo disponivel',
      'saldo do dia',
      'saldo bloqueado',
      'saldo em conta',
      'saldo consolidado',
      'saldo liquido',
      'saldo apos',
      'saldo por transacao',
      'saldo:',
      'total de entradas',
      'total de saidas',
      'total entradas',
      'total saidas',
      'total creditos',
      'total debitos',
      'total geral',
      'total da fatura',
      'total a pagar',
      'total de lancamentos',
      'subtotal',
      'resumo',
      'rendimento liquido',
      'limite total',
      'limite disponivel',
      'cheque especial',
      'pagamento minimo',
      'valor minimo',
      'fatura anterior',
      'encargos pag',
      'encargos financeiros',
      'encargos rotativo',
      'encargos do rotativo',
      'movimentacoes',
    ];
    for (final prefix in summaryPrefixes) {
      if (normText.startsWith(prefix)) return true;
    }
    return normText == 'total' ||
        normText == 'saldo' ||
        normText.startsWith('total ');
  }

  static bool _isPdfNoiseLine(String normLine, {required bool hasMoney}) {
    if (normLine.isEmpty) return true;
    const hardNoiseTokens = <String>[
      'ouvidoria',
      'central de atendimento',
      'central de relacionamento',
      'fale conosco',
      'sac ',
      '0800 ',
      '0800-',
      'periodo:',
      'periodo de ',
      'extrato gerado em',
      'emitido em',
      'emissao:',
      'documento emitido',
      'autenticacao',
      'codigo de autenticacao',
      'www.',
      'http://',
      'https://',
      'atendimento ao cliente',
      'deficiente auditivo',
      'banco central',
      'tem alguma duvida',
      'caso queira',
      'valores expressos em reais',
      'todos os direitos reservados',
      'instituicao de pagamento',
    ];
    for (final token in hardNoiseTokens) {
      if (normLine.contains(token)) return true;
    }
    if (!hasMoney) {
      const headerMetaTokens = <String>[
        'cnpj:',
        'cnpj ',
        'cpf:',
        'agencia:',
        'conta corrente:',
      ];
      for (final token in headerMetaTokens) {
        if (normLine.contains(token)) return true;
      }
    }
    // Page counters like "Pagina 1 de 3", "1/3", "Folha 1"
    if (RegExp(r'^(?:pagina|pag\.?|folha)\s*\d+').hasMatch(normLine)) {
      return true;
    }
    if (RegExp(r'^\d+\s*/\s*\d+$').hasMatch(normLine)) {
      return true;
    }
    return false;
  }

  static bool _looksLikeContinuationLine(String text, _RawRow previous) {
    if (text.length < 3 || text.length > 90) return false;
    if (previous.description.length > 95) return false;
    final norm = _normalizeHeader(text);
    // Explicit post-transaction detail prefixes (e.g. Bradesco "DES: Fulano")
    const explicitPrefixes = <String>[
      'des:',
      'rem:',
      'dest:',
      'favorecido',
      'pagador',
      'beneficiario',
      'chave',
      'ref:',
    ];
    for (final prefix in explicitPrefixes) {
      if (norm.startsWith(prefix)) return true;
    }
    // Never swallow lines that start a new transaction
    const newTxPrefixes = <String>[
      'pix ',
      'compra ',
      'pagamento ',
      'pagto ',
      'transferencia ',
      'ted ',
      'doc ',
      'saque ',
      'deposito ',
      'boleto ',
      'tarifa ',
      'estorno ',
      'rendimento ',
      'resgate ',
      'aplicacao ',
      'debito ',
      'credito ',
    ];
    for (final prefix in newTxPrefixes) {
      if (norm.startsWith(prefix)) return false;
    }
    // Avoid merging section titles or short bank headers
    if (norm.contains('extrato') ||
        norm.contains('banco ') ||
        norm.contains('bradesco') ||
        norm.contains('mercado pago') ||
        norm.contains('nubank')) {
      return false;
    }
    // Only attach unlabeled continuation when the previous description is short/generic
    final prevNorm = _normalizeHeader(previous.description);
    return prevNorm.length <= 28 &&
        (prevNorm.contains('pix') ||
            prevNorm.contains('transferencia') ||
            prevNorm.contains('ted') ||
            prevNorm.contains('doc') ||
            prevNorm.contains('pagamento'));
  }

  static String _buildPdfDescription({
    required String workingText,
    required List<_PdfMoneyCandidate> candidates,
    required String? pendingDescription,
  }) {
    var desc = workingText;
    for (final candidate in candidates) {
      desc = desc.replaceFirst(candidate.raw, ' ');
    }
    desc = _cleanPdfDescription(desc);

    if (pendingDescription != null && pendingDescription.isNotEmpty) {
      if (desc.isEmpty) {
        return pendingDescription;
      }
      if (!desc.toLowerCase().contains(pendingDescription.toLowerCase())) {
        return _cleanDescription('$pendingDescription - $desc');
      }
    }
    return desc;
  }

  static String _cleanPdfDescription(String raw) {
    var cleaned = raw
        // Remove standalone long document / operation ID numbers (6+ digits)
        .replaceAll(RegExp(r'(?:^|\s)\d{6,}(?=\s|$)'), ' ')
        // Remove stray R$ tokens left after amount removal
        .replaceAll(RegExp(r'\bR\$'), ' ')
        // Remove surrounding quotes used by Inter PDFs like Pix enviado: "Joao"
        .replaceAll('"', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    // Trim leading/trailing stray separators
    cleaned = cleaned.replaceAll(RegExp(r'^[\-\–\—:|•·]+\s*'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s*[\-\–\—:|•·]+$'), '');
    return cleaned.trim();
  }

  // -------------------------
  // OFX & CSV Parsing
  // -------------------------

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
        cleaned.endsWith('-') ||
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
    if (trnType == 'CREDIT_BILL') return 'Crédito';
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
      'ifd*',
      '99food',
      'rappi',
      'mercado',
      'supermercado',
      'atacadao',
      'assai',
      'carrefour',
      'condor',
      'pao de acucar',
      'padaria',
      'doceria',
      'marmit',
      'restaurante',
      'lanchonete',
      'boteco',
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
      '99 ride',
      '99ride',
      'metrocard',
      'transp coletivo',
      'posto',
      'combustivel',
      'shell',
      'ipiranga',
      'petrobras',
      'autozone',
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
      'farma',
      'drogaria',
      'drogasil',
      'droga raia',
      'droga',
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
      if (trimmed.length <= 4 && RegExp(r'^[a-z0-9]+$').hasMatch(trimmed)) {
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

enum _StatementFormat { pdf, ofx, csv }

enum _PdfColumnRole { unknown, credit, debit, amount, balance }

class _ExtractedPdf {
  const _ExtractedPdf({
    required this.spatialRows,
    required this.spatialText,
    required this.streamText,
    required this.layoutText,
  });

  final List<_PdfRow> spatialRows;
  final String spatialText;
  final String streamText;
  final String layoutText;

  String get bestText {
    if (streamText.trim().isNotEmpty) return streamText;
    if (spatialText.trim().isNotEmpty) return spatialText;
    return layoutText;
  }
}

class _PdfParseOutcome {
  const _PdfParseOutcome({
    required this.rows,
    required this.hasSplitCreditDebit,
  });

  final List<_RawRow> rows;
  final bool hasSplitCreditDebit;
}

class _PdfToken {
  const _PdfToken({
    required this.text,
    required this.bounds,
  });

  final String text;
  final Rect bounds;

  double get centerY => bounds.top + bounds.height / 2;
  double get height => bounds.height > 0 ? bounds.height : 10.0;
}

class _RowBucket {
  _RowBucket(_PdfToken first)
      : tokens = <_PdfToken>[first],
        _sumCenterY = first.centerY,
        _sumHeight = first.height;

  final List<_PdfToken> tokens;
  double _sumCenterY;
  double _sumHeight;

  double get avgCenterY => _sumCenterY / tokens.length;
  double get avgHeight => _sumHeight / tokens.length;

  void add(_PdfToken token) {
    tokens.add(token);
    _sumCenterY += token.centerY;
    _sumHeight += token.height;
  }
}

class _PdfCell {
  const _PdfCell({
    required this.text,
    required this.left,
    required this.right,
  });

  final String text;
  final double left;
  final double right;

  double get centerX => (left + right) / 2;
}

class _PdfRow {
  const _PdfRow({
    required this.text,
    required this.cells,
  });

  final String text;
  final List<_PdfCell> cells;
}

class _ColumnBand {
  const _ColumnBand({
    required this.left,
    required this.right,
  });

  final double left;
  final double right;

  double get centerX => (left + right) / 2;

  double distanceTo(_PdfCell cell) {
    final leftDist = (cell.left - left).abs();
    final centerDist = (cell.centerX - centerX).abs();
    final rightDist = (cell.right - right).abs();
    return math.min(leftDist, math.min(centerDist, rightDist));
  }
}

class _PdfColumnLayout {
  const _PdfColumnLayout({
    this.creditCol,
    this.debitCol,
    this.amountCol,
    this.balanceCol,
  });

  final _ColumnBand? creditCol;
  final _ColumnBand? debitCol;
  final _ColumnBand? amountCol;
  final _ColumnBand? balanceCol;

  bool get hasSplitCreditDebit => creditCol != null && debitCol != null;

  double? get tableMaxX {
    final rights = <double>[
      if (creditCol != null) creditCol!.right,
      if (debitCol != null) debitCol!.right,
      if (amountCol != null) amountCol!.right,
      if (balanceCol != null) balanceCol!.right,
    ];
    if (rights.isEmpty) return null;
    return rights.reduce(math.max) + 32.0;
  }

  _PdfColumnRole classifyCell(_PdfCell cell) {
    final entries = <(_PdfColumnRole, _ColumnBand)>[
      if (creditCol != null) (_PdfColumnRole.credit, creditCol!),
      if (debitCol != null) (_PdfColumnRole.debit, debitCol!),
      if (amountCol != null) (_PdfColumnRole.amount, amountCol!),
      if (balanceCol != null) (_PdfColumnRole.balance, balanceCol!),
    ];
    if (entries.isEmpty) return _PdfColumnRole.unknown;

    var bestRole = _PdfColumnRole.unknown;
    var bestDistance = double.infinity;

    for (final (role, band) in entries) {
      final dist = band.distanceTo(cell);
      if (dist < bestDistance) {
        bestDistance = dist;
        bestRole = role;
      }
    }

    // Only accept column match if within reasonable horizontal proximity (~65pt)
    if (bestDistance <= 65.0) {
      return bestRole;
    }
    return _PdfColumnRole.unknown;
  }
}

class _MoneyTokenMatch {
  const _MoneyTokenMatch({
    required this.raw,
    required this.absAmount,
    required this.explicitSign,
  });

  final String raw;
  final double absAmount;
  final int? explicitSign;
}

class _PdfMoneyCandidate {
  const _PdfMoneyCandidate({
    required this.raw,
    required this.absAmount,
    required this.explicitSign,
    required this.columnRole,
  });

  final String raw;
  final double absAmount;
  final int? explicitSign;
  final _PdfColumnRole columnRole;
}

class _PdfDateMatch {
  const _PdfDateMatch({
    required this.date,
    required this.startIndex,
    required this.endIndex,
  });

  final DateTime date;
  final int startIndex;
  final int endIndex;
}

class _StatementPeriod {
  const _StatementPeriod({
    required this.defaultYear,
    this.startMonth,
    this.startYear,
    this.endMonth,
    this.endYear,
    this.dueMonth,
    this.dueYear,
  });

  final int defaultYear;
  final int? startMonth;
  final int? startYear;
  final int? endMonth;
  final int? endYear;
  final int? dueMonth;
  final int? dueYear;

  int resolveYearForMonth(int month) {
    if (startYear != null &&
        endYear != null &&
        startYear != endYear &&
        startMonth != null &&
        endMonth != null) {
      if (month >= startMonth!) return startYear!;
      if (month <= endMonth!) return endYear!;
    }
    if (dueYear != null && dueMonth != null) {
      if (month > dueMonth!) return dueYear! - 1;
      return dueYear!;
    }
    return defaultYear;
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
