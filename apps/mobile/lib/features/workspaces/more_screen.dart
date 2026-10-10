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

/// Pestaña «Más»: agrupa los módulos que no se usan a diario.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key, required this.entries});
  final List<MoreEntry> entries;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
    children: [
      Text('Más', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 12),
      for (final entry in entries)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(entry.icon),
          title: Text(entry.title),
          subtitle: Text(entry.subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: entry.onTap,
        ),
    ],
  );
}
