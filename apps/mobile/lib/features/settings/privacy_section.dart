import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import 'settings_section.dart';

/// «Privacidad»: qué importes se ocultan para mirar la app sin enseñar el dinero.
/// Son preferencias por usuario y espacio en este dispositivo. Sin controlador (una
/// pantalla suelta en una prueba) no se muestra.
///
/// Cada opción se explica en una frase corta y con un ejemplo en vivo debajo: el
/// importe de muestra se vuelve «••••» en cuanto se activa, así se ve qué cambia
/// sin tener que leer un párrafo.
class PrivacySection extends StatelessWidget {
  const PrivacySection({super.key});

  @override
  Widget build(BuildContext context) {
    final privacy = PrivacyScope.of(context);
    if (!privacy.enabled) return const SizedBox.shrink();
    return SettingsSection(
      icon: LucideIcons.eyeOff,
      title: 'Privacidad',
      subtitle: 'Para mirar la app sin enseñar tu dinero. Solo en este teléfono, para este espacio.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const _Title('Ocultar saldos y totales'),
            subtitle: _Explained(
              text: 'Saldos, totales del mes y Estadísticas. El ojo de Inicio hace lo mismo.',
              preview: _Sample(
                hidden: privacy.hideTotals,
                leading: LucideIcons.wallet,
                label: 'Saldo total',
                amount: 'L 12,450.00',
              ),
            ),
            value: privacy.hideTotals,
            onChanged: privacy.setHideTotals,
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const _Title('Ocultar importes de movimientos'),
            subtitle: _Explained(
              text: 'Cada movimiento en las listas y el detalle, y el neto del día.',
              preview: _Sample(
                hidden: privacy.hideAmounts,
                leading: LucideIcons.shoppingCart,
                label: 'Supermercado',
                amount: '−L 450.00',
              ),
            ),
            value: privacy.hideAmounts,
            onChanged: privacy.setHideAmounts,
          ),
        ],
      ),
    );
  }
}

/// El nombre de una opción, algo más marcado que su explicación.
class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontWeight: FontWeight.w600),
  );
}

/// La frase corta de una opción y, debajo, su ejemplo.
class _Explained extends StatelessWidget {
  const _Explained({required this.text, required this.preview});
  final String text;
  final Widget preview;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        preview,
      ],
    ),
  );
}

/// Una fila de muestra («Saldo total · L 12,450.00») cuyo importe se cruza con
/// «••••» cuando la opción está activa.
class _Sample extends StatelessWidget {
  const _Sample({
    required this.hidden,
    required this.leading,
    required this.label,
    required this.amount,
  });
  final bool hidden;
  final IconData leading;
  final String label, amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: .6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(leading, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 8),
            AnimatedSwitcher(
              duration: motionDuration(context, PistoMotion.standard),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SizeTransition(
                  sizeFactor: animation,
                  axis: Axis.horizontal,
                  alignment: AlignmentDirectional.centerEnd,
                  child: child,
                ),
              ),
              child: Text(
                hidden ? maskedAmount : amount,
                key: ValueKey(hidden),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
