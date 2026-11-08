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

/// Tamaño del botón «+» y espacio central que evita tapar las pestañas.
const double newMovementButtonSize = 64;
const double _fabGap = newMovementButtonSize + 16;

/// Ubicación del botón «+»: queda casi alineado con el borde superior de la isla.
class LoweredCenterDocked extends FloatingActionButtonLocation {
  const LoweredCenterDocked({this.drop = 45});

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

/// Isla de navegación separada de los bordes de la pantalla. Los nombres de
/// las pestañas siguen disponibles para accesibilidad y pulsación prolongada.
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
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 88,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: scheme.outlineVariant),
              boxShadow: [
                BoxShadow(
                  color: scheme.shadow.withValues(alpha: .16),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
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
    return Tooltip(
      message: item.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: AnimatedContainer(
              duration: motionDuration(
                context,
                const Duration(milliseconds: 160),
              ),
              width: 44,
              height: 40,
              decoration: BoxDecoration(
                color: selected ? scheme.primaryContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(
                selected ? item.selectedIcon : item.icon,
                color: color,
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
