import 'package:flutter/material.dart';

import '../motion/motion.dart';

class NavItem {
  const NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
  final String label;
  final IconData icon, selectedIcon;
}

/// Barra inferior de la app. Con [gap] deja un hueco central para el botón
/// flotante «+», que se acopla sobre el borde superior de la barra.
class PistoNavBar extends StatelessWidget {
  const PistoNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.gap = false,
  });
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;
  final bool gap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final half = (items.length + 1) ~/ 2;
    Widget slot(int i) => Expanded(
      child: _NavButton(
        item: items[i],
        selected: i == index,
        onTap: () => onSelected(i),
      ),
    );
    return Material(
      color: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (gap && i == half) const SizedBox(width: 76),
                  slot(i),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.onSurface : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            AnimatedContainer(
              duration: motionDuration(context, const Duration(milliseconds: 160)),
              width: selected ? 26 : 0,
              height: 3,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(3),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    selected ? item.selectedIcon : item.icon,
                    color: color,
                    size: 24,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
