import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.g.dart';
import 'pressable.dart';

/// Aviso tocable en lo alto de una lista que propone una tarea de orden
/// (por ejemplo, clasificar las cuentas que siguen como «Otra»). Con [onDismiss] se
/// puede quitar, para quien prefiere dejarlo así.
class HintBanner extends StatelessWidget {
  const HintBanner({
    super.key,
    required this.title,
    required this.message,
    required this.onTap,
    this.icon = LucideIcons.lightbulb,
    this.onDismiss,
    this.dismissLabel = 'Quitar aviso',
  });
  final String title, message;
  final IconData icon;
  final VoidCallback? onTap, onDismiss;

  /// Lo que hace la equis, para quien la oye o la mantiene pulsada.
  final String dismissLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSecondaryContainer;
    return Sinks(
      child: Material(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
        child: InkWell(
          borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
          onTap: onTap,
          child: Padding(
            padding: onDismiss == null
                ? const EdgeInsets.all(14)
                : const EdgeInsets.fromLTRB(14, 6, 2, 6),
            child: Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      Text(message, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                if (onDismiss == null)
                  Icon(LucideIcons.chevronRight, color: color)
                else
                  IconButton(
                    tooltip: dismissLabel,
                    onPressed: onDismiss,
                    icon: Icon(LucideIcons.x, size: 18, color: color),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
