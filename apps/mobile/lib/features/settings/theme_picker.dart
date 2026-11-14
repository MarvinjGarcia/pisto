import 'package:flutter/material.dart';

import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/theme/theme_controller.dart';

/// El tema como tres miniaturas de la app (Sistema, Claro, Oscuro): se elige
/// viendo cómo queda, no leyendo una lista. La elegida lleva un borde de tinta
/// y una palomita, y se asienta con un pequeño resorte.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key, required this.theme});
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: theme,
    builder: (context, _) => Row(
      children: [
        for (final (index, (mode, label)) in const [
          (ThemeMode.system, 'Sistema'),
          (ThemeMode.light, 'Claro'),
          (ThemeMode.dark, 'Oscuro'),
        ].indexed) ...[
          if (index > 0) const SizedBox(width: 10),
          Expanded(
            child: _Option(
              mode: mode,
              label: label,
              selected: theme.mode == mode,
              onTap: () {
                if (theme.mode == mode) return;
                Haptics.selection();
                theme.setMode(mode);
              },
            ),
          ),
        ],
      ],
    ),
  );
}

class _Option extends StatelessWidget {
  const _Option({
    required this.mode,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final ThemeMode mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Tema $label',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            AnimatedScale(
              scale: selected ? 1 : .96,
              duration: motionDuration(context, PistoMotion.springDuration),
              curve: PistoMotion.spring,
              child: AnimatedContainer(
                duration: motionDuration(context, PistoMotion.standard),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected ? scheme.onSurface : scheme.outlineVariant,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: .78,
                    child: switch (mode) {
                      ThemeMode.light => const _Mock(dark: false),
                      ThemeMode.dark => const _Mock(dark: true),
                      // Mitad y mitad: sigue al teléfono.
                      ThemeMode.system => const Row(
                        children: [
                          Expanded(child: _Mock(dark: false, clipRight: true)),
                          Expanded(child: _Mock(dark: true, clipLeft: true)),
                        ],
                      ),
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedSwitcher(
                  duration: motionDuration(context, PistoMotion.fast),
                  child: selected
                      ? Padding(
                          key: const ValueKey('on'),
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.check_circle,
                            size: 16,
                            color: scheme.onSurface,
                          ),
                        )
                      : const SizedBox(key: ValueKey('off')),
                ),
                // Con letra grande o pantalla estrecha se encoge, no se sale.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Una pantalla de Pisto en miniatura: barra, saldo, una tarjeta y dos filas,
/// con los colores reales de cada tema.
class _Mock extends StatelessWidget {
  const _Mock({
    required this.dark,
    this.clipLeft = false,
    this.clipRight = false,
  });
  final bool dark;

  /// En la mitad de «Sistema» cada lado enseña solo su mitad de la pantalla.
  final bool clipLeft, clipRight;

  @override
  Widget build(BuildContext context) {
    final p = dark ? PistoTokens.dark : PistoTokens.light;
    Widget bar(double width, Color color, {double height = 5}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height),
      ),
    );
    final screen = ColoredBox(
      color: p.bg,
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bar(22, p.textMuted, height: 4),
            const SizedBox(height: 6),
            bar(44, p.text, height: 8),
            const SizedBox(height: 8),
            Container(
              height: 24,
              decoration: BoxDecoration(
                color: const Color(0xff1f7a52),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < 2; i++) ...[
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: p.surfaceMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(child: bar(double.infinity, p.line)),
                ],
              ),
              const SizedBox(height: 6),
            ],
            const Spacer(),
            Center(
              child: Container(
                width: 18,
                height: 10,
                decoration: BoxDecoration(
                  color: p.action,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!clipLeft && !clipRight) return screen;
    // Cada mitad dibuja la pantalla entera y enseña solo su lado.
    return LayoutBuilder(
      builder: (context, box) => ClipRect(
        child: OverflowBox(
          alignment: clipLeft ? Alignment.centerRight : Alignment.centerLeft,
          minWidth: box.maxWidth * 2,
          maxWidth: box.maxWidth * 2,
          child: screen,
        ),
      ),
    );
  }
}
