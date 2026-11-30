import 'package:material_ui/material_ui.dart';

import '../theme/lotus_theme.dart';

class LotusNavBar extends StatelessWidget {
  const LotusNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
    required this.onQuickAdd,
    required this.onOpenProfile,
  });

  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onQuickAdd;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return SizedBox(
      height: 86 + bottomInset,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: <Widget>[
          Container(
            height: 66 + bottomInset,
            padding: EdgeInsets.only(bottom: bottomInset, left: 12, right: 12),
            decoration: const BoxDecoration(
              color: LotusColors.secondaryBackground,
              border: Border(
                top: BorderSide(color: LotusColors.border),
              ),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _NavItem(
                    icon: Icons.home_rounded,
                    label: 'Início',
                    active: currentIndex == 0,
                    onTap: () => onSelectTab(0),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.receipt_long_rounded,
                    label: 'Extrato',
                    active: currentIndex == 1,
                    onTap: () => onSelectTab(1),
                  ),
                ),
                const SizedBox(width: 68),
                Expanded(
                  child: _NavItem(
                    icon: Icons.pie_chart_rounded,
                    label: 'Limites',
                    active: currentIndex == 2,
                    onTap: () => onSelectTab(2),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.tune_rounded,
                    label: 'Ajustes',
                    active: false,
                    onTap: onOpenProfile,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            child: GestureDetector(
              onTap: onQuickAdd,
              child: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: LotusColors.primary,
                  border: Border.all(
                    color: LotusColors.primaryBackground,
                    width: 4,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: LotusColors.primary.withValues(alpha: 0.45),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: LotusColors.primaryText,
                  size: 30,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? LotusColors.primary : LotusColors.secondaryText;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
