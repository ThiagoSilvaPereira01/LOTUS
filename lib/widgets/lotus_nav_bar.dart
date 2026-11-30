import 'package:material_ui/material_ui.dart';

import '../theme/lotus_theme.dart';
import 'lotus_logo.dart';

/// Ultra-clean Apple-style flat bottom tab bar (zero blur/glow clutter)
/// with razor-thin 0.5px top divider and crisp crimson active indicator dot.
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

    return Container(
      height: 62 + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset, left: 10, right: 10),
      decoration: const BoxDecoration(
        color: LotusColors.primaryBackground,
        border: Border(
          top: BorderSide(color: LotusColors.border, width: 0.8),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _TabButton(
              icon: Icons.home_outlined,
              activeIcon: Icons.home_rounded,
              label: 'Início',
              active: currentIndex == 0,
              onTap: () => onSelectTab(0),
            ),
          ),
          Expanded(
            child: _TabButton(
              icon: Icons.receipt_long_outlined,
              activeIcon: Icons.receipt_long_rounded,
              label: 'Extrato',
              active: currentIndex == 1,
              onTap: () => onSelectTab(1),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: GestureDetector(
              onTap: onQuickAdd,
              child: Container(
                width: 44,
                height: 36,
                decoration: BoxDecoration(
                  color: LotusColors.primary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: LotusColors.primaryText,
                  size: 22,
                ),
              ),
            ),
          ),
          Expanded(
            child: _TabButton(
              icon: Icons.donut_large_outlined,
              activeIcon: Icons.donut_large_rounded,
              label: 'Limites',
              active: currentIndex == 2,
              onTap: () => onSelectTab(2),
            ),
          ),
          Expanded(
            child: _TabButton(
              icon: Icons.person_outline_rounded,
              activeIcon: Icons.person_rounded,
              label: 'Ajustes',
              active: false,
              onTap: onOpenProfile,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color =
        active ? LotusColors.primaryText : LotusColors.mutedText;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(active ? activeIcon : icon, color: color, size: 21),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          const SizedBox(height: 3),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: active ? 4 : 0,
            height: 4,
            decoration: const BoxDecoration(
              color: LotusColors.primary,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

/// Stripe / Linear-inspired minimalist Top Bar for wide desktop / web viewports.
class LotusTopBar extends StatelessWidget {
  const LotusTopBar({
    super.key,
    required this.currentIndex,
    required this.userName,
    required this.onSelectTab,
    required this.onQuickAdd,
    required this.onOpenProfile,
  });

  final int currentIndex;
  final String userName;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onQuickAdd;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 62,
      decoration: const BoxDecoration(
        color: LotusColors.primaryBackground,
        border: Border(
          bottom: BorderSide(color: LotusColors.border, width: 0.8),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: <Widget>[
                // Brand
                const LotusLogo(size: 24),
                const SizedBox(width: 9),
                const Text(
                  'Lotus',
                  style: TextStyle(
                    color: LotusColors.primaryText,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 36),

                // Inline minimal navigation links
                _TopNavLink(
                  label: 'Início',
                  active: currentIndex == 0,
                  onTap: () => onSelectTab(0),
                ),
                const SizedBox(width: 22),
                _TopNavLink(
                  label: 'Extrato',
                  active: currentIndex == 1,
                  onTap: () => onSelectTab(1),
                ),
                const SizedBox(width: 22),
                _TopNavLink(
                  label: 'Limites',
                  active: currentIndex == 2,
                  onTap: () => onSelectTab(2),
                ),

                const Spacer(),

                // Compact matte crimson "+ Lançar" pill
                SizedBox(
                  height: 36,
                  child: FilledButton.icon(
                    onPressed: onQuickAdd,
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text(
                      'Lançar',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: LotusColors.primary,
                      foregroundColor: LotusColors.primaryText,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Clean user monogram button
                InkWell(
                  onTap: onOpenProfile,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: LotusColors.secondaryBackground,
                      shape: BoxShape.circle,
                      border: Border.all(color: LotusColors.border),
                    ),
                    child: Text(
                      userName.isNotEmpty
                          ? userName.characters.first.toUpperCase()
                          : 'L',
                      style: const TextStyle(
                        color: LotusColors.primaryText,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopNavLink extends StatelessWidget {
  const _TopNavLink({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 62,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                style: TextStyle(
                  color: active
                      ? LotusColors.primaryText
                      : LotusColors.secondaryText,
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (active)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 2,
                  color: LotusColors.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
