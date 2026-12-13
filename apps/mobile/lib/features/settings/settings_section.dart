import 'package:flutter/material.dart';

/// Un apartado de Configuración en su tarjeta blanca, como los días de
/// Movimientos o los módulos de Más: icono en un cuadro tonal, título, una línea
/// que explica para qué sirve y, debajo, sus controles. Entre tarjetas, aire.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.subtitle,
    this.first = false,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget child;

  /// El primero lleva menos aire encima.
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hint = subtitle;
    final dark = theme.brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(top: first ? 16 : 12),
      child: Material(
        // Material, no caja: las filas tocables pintan su tinta encima.
        color: dark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 19, color: scheme.onSurface),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (hint != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            hint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
