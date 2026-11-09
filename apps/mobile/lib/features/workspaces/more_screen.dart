import 'package:flutter/material.dart';

class MoreEntry {
  const MoreEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
}

/// Pestaña «Más»: agrupa los módulos que no se usan a diario. Sin título (la
/// barra de abajo ya dice dónde estás, como en las demás pestañas): una lista
/// de filas planas separadas por una línea fina.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key, required this.entries});
  final List<MoreEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
      children: [
        for (final (index, entry) in entries.indexed) ...[
          if (index > 0) const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minVerticalPadding: 14,
            leading: Icon(entry.icon, color: theme.colorScheme.onSurface),
            title: Text(entry.title, style: theme.textTheme.bodyLarge),
            subtitle: Text(
              entry.subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            trailing: Icon(
              Icons.chevron_right,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onTap: entry.onTap,
          ),
        ],
      ],
    );
  }
}
