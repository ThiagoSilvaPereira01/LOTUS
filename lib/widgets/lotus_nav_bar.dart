import 'package:material_ui/material_ui.dart';

import '../theme/lotus_theme.dart';
import 'lotus_logo.dart';

/// Modern fintech 4-tab bottom navigation bar with central quick-add action
/// adapting cleanly to Light and Dark themes.
class LotusNavBar extends StatelessWidget {
  const LotusNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
    required this.onQuickAdd,
  });

  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onQuickAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      height: 66 + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset, left: 8, right: 8),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(
          top: BorderSide(color: p.border, width: 0.8),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: p.shadowColor,
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _TabButton(
              icon: Icons.space_dashboard_outlined,
              activeIcon: Icons.space_dashboard_rounded,
              label: 'Início',
              active: currentIndex == 0,
              onTap: () => onSelectTab(0),
            ),
          ),
          Expanded(
            child: _TabButton(
              icon: Icons.account_balance_wallet_outlined,
              activeIcon: Icons.account_balance_wallet_rounded,
              label: 'Carteira',
              active: currentIndex == 1,
              onTap: () => onSelectTab(1),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Tooltip(
              message: 'Novo lançamento',
              child: GestureDetector(
                onTap: onQuickAdd,
                child: Container(
                  width: 50,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[p.primaryBright, p.primaryDeep],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: p.primary.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _TabButton(
              icon: Icons.receipt_long_outlined,
              activeIcon: Icons.receipt_long_rounded,
              label: 'Extrato',
              active: currentIndex == 2,
              onTap: () => onSelectTab(2),
            ),
          ),
          Expanded(
            child: _TabButton(
              icon: Icons.donut_large_outlined,
              activeIcon: Icons.donut_large_rounded,
              label: 'Limites',
              active: currentIndex == 3,
              onTap: () => onSelectTab(3),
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
    final p = context.lotus;
    final color = active ? p.primary : p.textMuted;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(active ? activeIcon : icon, color: color, size: 22),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active ? p.textPrimary : p.textMuted,
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: active ? 16 : 0,
            height: 2.5,
            decoration: BoxDecoration(
              color: p.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}

/// Minimalist Top Bar for wide desktop / web viewports.
class LotusTopBar extends StatelessWidget {
  const LotusTopBar({
    super.key,
    required this.currentIndex,
    required this.userName,
    required this.onSelectTab,
    required this.onQuickAdd,
    required this.onToggleTheme,
    required this.onOpenProfile,
  });

  final int currentIndex;
  final String userName;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onQuickAdd;
  final VoidCallback onToggleTheme;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(
          bottom: BorderSide(color: p.border, width: 0.8),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: <Widget>[
                const LotusLogo(size: 24),
                const SizedBox(width: 9),
                Text(
                  'Lotus',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(width: 32),
                _TopNavLink(
                  label: 'Início',
                  active: currentIndex == 0,
                  onTap: () => onSelectTab(0),
                ),
                const SizedBox(width: 20),
                _TopNavLink(
                  label: 'Carteira',
                  active: currentIndex == 1,
                  onTap: () => onSelectTab(1),
                ),
                const SizedBox(width: 20),
                _TopNavLink(
                  label: 'Extrato',
                  active: currentIndex == 2,
                  onTap: () => onSelectTab(2),
                ),
                const SizedBox(width: 20),
                _TopNavLink(
                  label: 'Limites',
                  active: currentIndex == 3,
                  onTap: () => onSelectTab(3),
                ),
                const Spacer(),
                IconButton(
                  onPressed: onToggleTheme,
                  icon: Icon(
                    p.isDark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    size: 20,
                    color: p.textSecondary,
                  ),
                  tooltip: p.isDark ? 'Modo claro' : 'Modo escuro',
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 38,
                  child: FilledButton.icon(
                    onPressed: onQuickAdd,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text(
                      'Lançar',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                InkWell(
                  onTap: onOpenProfile,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.border),
                    ),
                    child: Text(
                      userName.isNotEmpty
                          ? userName.characters.first.toUpperCase()
                          : 'L',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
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
    final p = context.lotus;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 64,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                style: TextStyle(
                  color: active ? p.textPrimary : p.textSecondary,
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (active)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: p.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
