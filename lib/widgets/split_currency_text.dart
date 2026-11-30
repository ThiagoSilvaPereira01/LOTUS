import 'package:material_ui/material_ui.dart';

import '../theme/lotus_theme.dart';
import '../utils/lotus_formatters.dart';

/// Displays a currency figure with crisp whole units and subtly muted decimals
/// (e.g., "R$ 3.801" in crisp white + ",80" in muted gray), Apple/Revolut style.
class SplitCurrencyText extends StatelessWidget {
  const SplitCurrencyText({
    super.key,
    required this.value,
    required this.fontSize,
    this.fontWeight = FontWeight.w600,
    this.color = LotusColors.primaryText,
    this.decimalColor = LotusColors.mutedText,
    this.showPlus = false,
    this.hide = false,
  });

  final double value;
  final double fontSize;
  final FontWeight fontWeight;
  final Color color;
  final Color decimalColor;
  final bool showPlus;
  final bool hide;

  @override
  Widget build(BuildContext context) {
    if (hide) {
      return Text(
        'R\$ ••••••',
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          letterSpacing: -0.8,
        ),
      );
    }

    final formatted =
        LotusFormatters.formatCurrency(value, showPlus: showPlus);
    final commaIdx = formatted.lastIndexOf(',');
    if (commaIdx < 0) {
      return Text(
        formatted,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          letterSpacing: -1.2,
          fontFeatures: LotusColors.tabularFigures,
        ),
      );
    }

    final mainPart = formatted.substring(0, commaIdx);
    final decPart = formatted.substring(commaIdx);

    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          TextSpan(
            text: mainPart,
            style: TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: fontWeight,
              letterSpacing: fontSize >= 32 ? -1.4 : -0.4,
              fontFeatures: LotusColors.tabularFigures,
            ),
          ),
          TextSpan(
            text: decPart,
            style: TextStyle(
              color: decimalColor,
              fontSize: fontSize * 0.64,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.2,
              fontFeatures: LotusColors.tabularFigures,
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
