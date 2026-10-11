import 'dart:math' as math;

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

/// Tamaño del botón «+» (más grande que el estándar de 56) y hueco que se le deja
/// en el centro de la barra: el botón más un margen a cada lado.
const double newMovementButtonSize = 64;
const double _fabGap = newMovementButtonSize + 28;

/// Ubicación del botón «+»: centrado y acoplado a la barra, pero **más hundido**
/// que el acoplado estándar (que lo deja con la mitad por encima del borde). Así
/// sobresale menos y queda al alcance del pulgar.
class LoweredCenterDocked extends FloatingActionButtonLocation {
  const LoweredCenterDocked({this.drop = 12});

  /// Cuánto baja respecto de la ubicación acoplada estándar.
  final double drop;

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) {
    final docked = FloatingActionButtonLocation.centerDocked.getOffset(
      geometry,
    );
    final safe = math.max(
      geometry.minViewPadding.bottom,
      geometry.minInsets.bottom,
    );
    final lowest =
        geometry.scaffoldSize.height -
        geometry.floatingActionButtonSize.height -
        safe;
    return Offset(docked.dx, math.min(docked.dy + drop, lowest));
  }

  @override
  String toString() => 'LoweredCenterDocked($drop)';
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
                  if (gap && i == half) const SizedBox(width: _fabGap),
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
              duration: motionDuration(
                context,
                const Duration(milliseconds: 160),
              ),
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
