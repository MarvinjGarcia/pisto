import 'package:flutter/material.dart';

import '../../core/privacy.dart';

/// «Privacidad»: qué importes se ocultan para mirar la app sin enseñar el dinero.
/// Son preferencias por usuario y espacio en este dispositivo. Sin controlador (una
/// pantalla suelta en una prueba) no se muestra.
class PrivacySection extends StatelessWidget {
  const PrivacySection({super.key});

  @override
  Widget build(BuildContext context) {
    final privacy = PrivacyScope.of(context);
    if (!privacy.enabled) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 24),
        Text('Privacidad', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Para mirar la app sin enseñar tu dinero. Se guarda solo para este espacio y tu usuario en este dispositivo.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ocultar saldos y totales'),
          subtitle: const Text(
            'El saldo total y el de cada cuenta, los ingresos y gastos del mes y las cifras de Estadísticas se ven como ••••. También lo cambia el ojo de Inicio.',
          ),
          value: privacy.hideTotals,
          onChanged: privacy.setHideTotals,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ocultar importes de movimientos'),
          subtitle: const Text(
            'El importe de cada movimiento en las listas y el detalle, y el neto de cada día.',
          ),
          value: privacy.hideAmounts,
          onChanged: privacy.setHideAmounts,
        ),
      ],
    );
  }
}
