import 'package:flutter/services.dart';

import 'csv_downloader_stub.dart'
    if (dart.library.js_interop) 'csv_downloader_web.dart' as platform_dl;

/// Exports CSV: triggers a direct browser file download on Web and copies
/// to Clipboard as universal fallback on mobile/desktop.
Future<bool> exportCsvFile({
  required String filename,
  required String csvContent,
}) async {
  final downloaded = await platform_dl.downloadCsv(filename, csvContent);
  if (!downloaded) {
    await Clipboard.setData(ClipboardData(text: csvContent));
  }
  return downloaded;
}
