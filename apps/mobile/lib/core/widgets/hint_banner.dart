import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.g.dart';

/// Aviso tocable en lo alto de una lista que propone una tarea de orden
/// (por ejemplo, clasificar las cuentas que siguen como «Otra»).
class HintBanner extends StatelessWidget {
  const HintBanner({
    super.key,
    required this.title,
    required this.message,
    required this.onTap,
    this.icon = LucideIcons.sparkles,
  });
  final String title, message;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSecondaryContainer;
    return Material(
      color: theme.colorScheme.secondaryContainer.withValues(alpha: .6),
      borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
      child: InkWell(
        borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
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
              Icon(LucideIcons.chevronRight, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
