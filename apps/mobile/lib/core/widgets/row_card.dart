import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'pressable.dart';

/// El color de una tarjeta blanca sobre el fondo de la app.
Color cardColor(BuildContext context) {
  final theme = Theme.of(context);
  return theme.brightness == Brightness.dark
      ? theme.colorScheme.surfaceContainerHigh
      : theme.colorScheme.surfaceContainerLowest;
}

/// Lo que ya pide hacer algo sin ser un error (avisos por confirmar, un respaldo
/// viejo): ámbar, oscuro sobre claro y claro sobre oscuro.
Color attentionColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFAC775)
    : const Color(0xFF633806);

/// Letra tan grande que un nombre y su dato ya no caben en la misma línea.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.2;

/// Varias opciones en una sola tarjeta, separadas por una línea fina: una lista
/// corta en vez de una caja por opción.
class RowCard extends StatelessWidget {
  const RowCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    // Material, no caja: las filas pintan su tinta encima.
    color: cardColor(context),
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          child,
        ],
      ],
    ),
  );
}

/// Una opción de [RowCard]: su icono, su nombre y, a la derecha, cómo está
/// ahora («Papel · Navidad»). Con letra grande el dato baja bajo el nombre, para
/// que ninguno de los dos se corte.
class CardRow extends StatelessWidget {
  const CardRow({
    super.key,
    required this.title,
    required this.onTap,
    this.icon,
    this.value,
    this.strong = false,
    this.overdue = false,
    this.chevron = false,
  });
  final String title;
  final IconData? icon;

  /// Cómo está ahora; nulo o vacío, solo el nombre.
  final String? value;

  /// El dato es lo que se viene a ver (tu nombre), no un detalle.
  final bool strong;

  /// El dato ya pide hacer algo: va en [attentionColor].
  final bool overdue;
  final bool chevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final large = largeText(context);
    final text = value ?? '';
    final name = Text(
      title,
      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
    );
    final detail = text.isEmpty
        ? null
        : Text(
            text,
            maxLines: large ? 3 : 1,
            overflow: TextOverflow.ellipsis,
            textAlign: large ? TextAlign.start : TextAlign.end,
            style: strong
                ? theme.textTheme.bodyMedium
                : theme.textTheme.bodySmall?.copyWith(
                    color: overdue
                        ? attentionColor(context)
                        : scheme.onSurfaceVariant,
                    fontWeight: overdue ? FontWeight.w800 : FontWeight.w600,
                  ),
          );
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: Sinks(
          scale: .97,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 20, color: scheme.onSurface),
                      const SizedBox(width: 14),
                    ],
                    if (large || detail == null)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [name, ?detail],
                        ),
                      )
                    else ...[
                      name,
                      const SizedBox(width: 16),
                      Expanded(child: detail),
                    ],
                    if (chevron) ...[
                      const SizedBox(width: 6),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
