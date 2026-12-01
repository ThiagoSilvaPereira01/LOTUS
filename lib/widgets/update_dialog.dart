import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/lotus_update_service.dart';
import '../theme/lotus_theme.dart';

Future<void> showLotusUpdateDialog(
  BuildContext context,
  LotusUpdateInfo info,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text(
            'Atualização disponível',
            style: TextStyle(
              color: LotusColors.primaryText,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: LotusColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'v${info.currentVersion}  →  v${info.latestVersion}',
              style: const TextStyle(
                color: LotusColors.primary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFeatures: LotusColors.tabularFigures,
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220),
        child: SingleChildScrollView(
          child: Text(
            info.releaseNotes,
            style: const TextStyle(
              color: LotusColors.secondaryText,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text(
            'Depois',
            style: TextStyle(color: LotusColors.secondaryText),
          ),
        ),
        FilledButton.icon(
          onPressed: () async {
            final uri = Uri.tryParse(info.downloadUrl);
            if (uri != null) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
            if (dialogContext.mounted) {
              Navigator.of(dialogContext).pop();
            }
          },
          icon: const Icon(Icons.download_rounded, size: 17),
          label: const Text('Baixar APK'),
          style: FilledButton.styleFrom(
            backgroundColor: LotusColors.primary,
            foregroundColor: LotusColors.primaryText,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ],
    ),
  );
}
