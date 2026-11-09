import 'package:flutter/material.dart';

/// Una «ⓘ» que explica algo a un toque, para que la aclaración no ocupe una
/// línea fija de la pantalla. Se lee igual con lector de pantalla.
class InfoTip extends StatelessWidget {
  const InfoTip({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: message,
    triggerMode: TooltipTriggerMode.tap,
    showDuration: const Duration(seconds: 6),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Icon(
        Icons.info_outline,
        size: 18,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
