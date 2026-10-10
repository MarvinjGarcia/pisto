import 'package:flutter/material.dart';

/// Barra inferior de los asistentes: «Ahora no» a un lado y la acción principal
/// al otro. Con fuente grande los botones pasan a dos líneas en vez de desbordar.
class ApplyBar extends StatelessWidget {
  const ApplyBar({
    super.key,
    required this.applyLabel,
    required this.onApply,
    required this.onDismiss,
    this.dismissLabel = 'Ahora no',
  });
  final String applyLabel, dismissLabel;

  /// Nulo desactiva la acción principal (nada que aplicar o guardando).
  final VoidCallback? onApply, onDismiss;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 8,
      children: [
        TextButton(onPressed: onDismiss, child: Text(dismissLabel)),
        FilledButton(onPressed: onApply, child: Text(applyLabel)),
      ],
    ),
  );
}
