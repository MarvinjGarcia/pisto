import 'package:flutter/material.dart';

import '../../core/widgets/pill_segments.dart';

const movementTypeSelectorKey = ValueKey<String>('movement-type-selector');

ValueKey<String> movementTypeOptionKey(String kind) =>
    ValueKey<String>('movement-type-$kind');

/// Selector principal del alta de movimientos: gasto, ingreso o transferencia,
/// en el mismo riel que filtra por tipo la lista de Movimientos.
class MovementTypeSelector extends StatelessWidget {
  const MovementTypeSelector({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final String selected;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) => PillSegments<String>(
    key: movementTypeSelectorKey,
    label: 'Tipo de movimiento',
    selected: selected,
    onSelected: onSelected,
    segments: [
      for (final (kind, label) in const [
        ('expense', 'Gasto'),
        ('income', 'Ingreso'),
        ('transfer', 'Transferencia'),
      ])
        PillSegment(kind, label, key: movementTypeOptionKey(kind)),
    ],
  );
}
