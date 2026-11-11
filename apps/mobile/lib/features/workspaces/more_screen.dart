import 'package:flutter/material.dart';

import '../../core/widgets/screen_title.dart';

class MoreEntry {
  const MoreEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.group,
  });
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;

  /// Bajo qué título se agrupa («Tu dinero», «La app»…). Las entradas seguidas
  /// con el mismo grupo van juntas; sin grupo, la lista no lleva títulos.
  final String? group;
}

/// Pestaña «Más»: agrupa los módulos que no se usan a diario. Un título y, por
/// grupos, filas planas separadas por una línea fina. El título de cada grupo es
/// una frase corta y discreta (nada de etiquetas en mayúsculas), y la línea fina
/// solo separa filas del mismo grupo: entre un grupo y otro basta el aire.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key, required this.entries});
  final List<MoreEntry> entries;

  /// Las entradas en bloques de grupo consecutivo, en el orden dado.
  List<(String?, List<MoreEntry>)> get _groups {
    final groups = <(String?, List<MoreEntry>)>[];
    for (final entry in entries) {
      if (groups.isNotEmpty && groups.last.$1 == entry.group) {
        groups.last.$2.add(entry);
      } else {
        groups.add((entry.group, [entry]));
      }
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
      children: [
        const ScreenTitle('Más'),
        const SizedBox(height: 8),
        for (final (index, (group, rows)) in _groups.indexed) ...[
          if (group != null)
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 8 : 24, bottom: 2),
              child: Semantics(
                header: true,
                child: Text(
                  group,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else if (index > 0)
            const SizedBox(height: 24),
          for (final (position, entry) in rows.indexed) ...[
            if (position > 0) const Divider(height: 1),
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
      ],
    );
  }
}
