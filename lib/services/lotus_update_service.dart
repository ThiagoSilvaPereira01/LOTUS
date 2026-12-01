import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

class LotusUpdateInfo {
  const LotusUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.releaseNotes,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String downloadUrl;
  final String releasePageUrl;
  final String releaseNotes;
}

/// Checks GitHub Releases for newer Lotus APK versions without needing Play Store.
class LotusUpdateService {
  LotusUpdateService._();

  static const String repoOwner = 'ThiagoSilvaPereira01';
  static const String repoName = 'LOTUS';
  static const String fallbackVersion = '1.0.0';

  static Uri get latestReleaseApi => Uri.parse(
        'https://api.github.com/repos/$repoOwner/$repoName/releases/latest',
      );

  static Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version.isNotEmpty ? info.version : fallbackVersion;
    } catch (_) {
      return fallbackVersion;
    }
  }

  /// Compares semantic versions like "1.0.0" vs "v1.0.1" or "1.2.0+5".
  static bool isNewerVersion(String current, String remote) {
    final c = _parseSemver(current);
    final r = _parseSemver(remote);
    final len = c.length > r.length ? c.length : r.length;
    for (var i = 0; i < len; i++) {
      final cv = i < c.length ? c[i] : 0;
      final rv = i < r.length ? r[i] : 0;
      if (rv > cv) return true;
      if (rv < cv) return false;
    }
    return false;
  }

  static List<int> _parseSemver(String raw) {
    var cleaned = raw.trim().toLowerCase();
    if (cleaned.startsWith('v')) {
      cleaned = cleaned.substring(1);
    }
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx >= 0) cleaned = cleaned.substring(0, plusIdx);
    final dashIdx = cleaned.indexOf('-');
    if (dashIdx >= 0) cleaned = cleaned.substring(0, dashIdx);
    return cleaned
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
  }

  /// Fetches the latest GitHub Release and returns update metadata,
  /// or null if unreachable / no release has been published yet.
  static Future<LotusUpdateInfo?> checkForUpdates({
    http.Client? client,
    String? overrideCurrentVersion,
  }) async {
    final currentVersion =
        overrideCurrentVersion ?? await getCurrentVersion();
    final httpClient = client ?? http.Client();
    final shouldClose = client == null;

    try {
      final response = await httpClient.get(
        latestReleaseApi,
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final rawTag = (data['tag_name'] as String? ?? '').trim();
      if (rawTag.isEmpty) return null;

      final latestVersion =
          rawTag.startsWith('v') || rawTag.startsWith('V')
              ? rawTag.substring(1)
              : rawTag;
      final htmlUrl = data['html_url'] as String? ??
          'https://github.com/$repoOwner/$repoName/releases/latest';
      final body = (data['body'] as String? ?? '').trim();

      var apkUrl = htmlUrl;
      final assets = data['assets'];
      if (assets is List<dynamic>) {
        for (final item in assets) {
          if (item is Map<String, dynamic>) {
            final name = (item['name'] as String? ?? '').toLowerCase();
            final url = item['browser_download_url'] as String? ?? '';
            if (name.endsWith('.apk') && url.isNotEmpty) {
              apkUrl = url;
              break;
            }
          }
        }
      }

      return LotusUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: latestVersion,
        hasUpdate: isNewerVersion(currentVersion, latestVersion),
        downloadUrl: apkUrl,
        releasePageUrl: htmlUrl,
        releaseNotes: body.isNotEmpty
            ? body
            : 'Melhorias de desempenho, visual e estabilidade no Lotus.',
      );
    } catch (_) {
      return null;
    } finally {
      if (shouldClose) httpClient.close();
    }
  }
}
