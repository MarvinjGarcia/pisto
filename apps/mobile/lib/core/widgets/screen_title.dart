import 'package:flutter/material.dart';

/// Título de un módulo: dice dónde estás. Inicio no lo lleva (ahí manda el
/// saldo); las demás pantallas lo ponen arriba, a la izquierda, con una
/// aclaración opcional debajo y, si hace falta, una acción redonda a la derecha
/// (por ejemplo el «+» de Cuentas).
///
/// Es un encabezado semántico: los lectores de pantalla pueden saltar de uno a
/// otro.
///
/// Tamaño: 24 px (`headlineSmall`). Con 28 px el título pesaba más que el
/// contenido de la pantalla; así dice dónde estás sin competir con las cifras.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.subtitle, this.trailing});

  final String title;

  /// Una línea corta bajo el título; sin ella el encabezado queda compacto.
  final String? subtitle;

  /// Acción alineada a la derecha del título.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = subtitle;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.headlineSmall),
              ),
              if (hint != null) ...[
                const SizedBox(height: 4),
                Text(
                  hint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}
