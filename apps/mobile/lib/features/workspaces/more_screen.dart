import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/widgets/screen_title.dart';

class MoreEntry {
  const MoreEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.group,
    this.preview,
  });
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;

  /// Bajo qué título se agrupa («Tu dinero», «La app»…). Las entradas seguidas
  /// con el mismo grupo van juntas; sin grupo, la lista no lleva títulos.
  final String? group;

  /// Un vistazo a lo que hay dentro (las tarjetas de tus cuentas, los iconos de
  /// tus categorías). Con él la entrada se dibuja como ficha en lugar de fila.
  final Widget? preview;
}

/// Quién eres, arriba del todo de «Más»: tocarlo abre tu perfil.
class MoreProfile {
  const MoreProfile({
    required this.name,
    required this.detail,
    required this.initial,
    required this.onTap,
  });
  final String name, detail, initial;
  final VoidCallback onTap;
}

/// Pestaña «Más»: agrupa los módulos que no se usan a diario.
///
/// - Arriba, si se da [profile], una tarjeta con tu nombre y espacio.
/// - Las entradas con vista previa son fichas, de dos en dos: así Cuentas y
///   Categorías enseñan lo que tienen dentro (tus tarjetas, tus iconos).
/// - El resto son filas planas separadas por una línea fina, con el icono en un
///   cuadro tonal. El título de cada grupo es una frase corta y discreta (nada de
///   etiquetas en mayúsculas), y la línea fina solo separa filas del mismo
///   grupo: entre un grupo y otro basta el aire.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key, required this.entries, this.profile});
  final List<MoreEntry> entries;
  final MoreProfile? profile;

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
    final person = profile;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
      children: [
        const ScreenTitle('Más'),
        if (person != null) ...[
          const SizedBox(height: 8),
          _ProfileCard(profile: person),
        ],
        const SizedBox(height: 8),
        for (final (index, (group, items)) in _groups.indexed) ...[
          if (group != null)
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 8 : 24, bottom: 6),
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
          ..._block(items),
        ],
      ],
    );
  }

  /// Las fichas de un grupo, de dos en dos, y luego sus filas.
  List<Widget> _block(List<MoreEntry> items) {
    final tiles = items.where((e) => e.preview != null).toList();
    final rows = items.where((e) => e.preview == null).toList();
    return [
      for (var i = 0; i < tiles.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _Tile(entry: tiles[i])),
                const SizedBox(width: 10),
                Expanded(
                  child: i + 1 < tiles.length
                      ? _Tile(entry: tiles[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      for (final (position, entry) in rows.indexed) ...[
        if (position > 0) const Divider(height: 1),
        _Row(entry: entry),
      ],
    ];
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile});
  final MoreProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      label: 'Mi cuenta: ${profile.name}, ${profile.detail}',
      excludeSemantics: true,
      child: _Pressable(
        onTap: profile.onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: Text(
                  profile.initial,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      profile.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Una entrada con vista previa: ficha con lo que hay dentro, el nombre y una
/// línea de detalle.
class _Tile extends StatelessWidget {
  const _Tile({required this.entry});
  final MoreEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: _Pressable(
          onTap: entry.onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: entry.preview!),
                const Spacer(),
                const SizedBox(height: 12),
                Text(entry.title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  entry.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry});
  final MoreEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 12,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(entry.icon, size: 20, color: scheme.onSurface),
      ),
      title: Text(entry.title, style: theme.textTheme.bodyLarge),
      subtitle: Text(
        entry.subtitle,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: Icon(LucideIcons.chevronRight, color: scheme.onSurfaceVariant),
      onTap: entry.onTap,
    );
  }
}

/// Se hunde un poco al tocarlo y vuelve con un resorte: el gesto de algo que
/// se puede apretar.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => setState(() => _down = true),
    onTapCancel: () => setState(() => _down = false),
    onTapUp: (_) => setState(() => _down = false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: _down ? .97 : 1,
      duration: motionDuration(
        context,
        _down ? PistoMotion.fast : PistoMotion.springDuration,
      ),
      curve: _down ? PistoMotion.curve : PistoMotion.spring,
      child: widget.child,
    ),
  );
}
