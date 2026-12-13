import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/screen_title.dart';

/// Las fichas de «Más», en el orden del tablero. Cada una trae su nombre, una
/// línea corta de detalle, su icono y su color: un fondo suave y un trazo fuerte
/// del mismo tono, como el de una categoría.
enum MoreTile {
  accounts(
    'Cuentas',
    'Saldos y tarjetas',
    LucideIcons.creditCard,
    Color(0xFFDCE6FF),
    Color(0xFF2F5FE0),
  ),
  categories(
    'Categorías',
    'Ingresos y gastos',
    LucideIcons.shapes,
    Color(0xFFFDE8CF),
    Color(0xFFC26A12),
  ),
  spaces(
    'Espacios',
    'Crear y cambiar',
    LucideIcons.users,
    Color(0xFFD6F0EE),
    Color(0xFF0F7A73),
  ),
  backups(
    'Respaldos',
    'Exportar o importar',
    LucideIcons.download,
    Color(0xFFECE8E1),
    Color(0xFF45413B),
  ),
  appearance(
    'Apariencia',
    'Tema y temporadas',
    LucideIcons.sun,
    Color(0xFFFFF1D6),
    Color(0xFFB87A0A),
  ),
  security(
    'Seguridad',
    'Huella y privacidad',
    LucideIcons.fingerprint,
    Color(0xFFDDF3E4),
    Color(0xFF1F8A4C),
  ),
  game(
    'Junta pisto',
    'El juego de la espera',
    LucideIcons.play,
    Color(0xFFFFE7B3),
    Color(0xFFB87A0A),
  ),
  about(
    'Acerca de',
    'Versión y novedades',
    LucideIcons.info,
    Color(0xFFECE3FB),
    Color(0xFF6A3FC4),
  );

  const MoreTile(this.title, this.detail, this.icon, this.soft, this.strong);
  final String title, detail;
  final IconData icon;

  /// Fondo del cuadro del icono y trazo del icono, en claro.
  final Color soft, strong;
}

class MoreEntry {
  const MoreEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.group,
    this.preview,
    this.tile,
  });
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;

  /// Ya no se dibuja: la cuadrícula de «Más» no lleva títulos de grupo. Se
  /// conserva para no romper a quien todavía lo pasa.
  final String? group;

  /// Una línea viva que sustituye a [subtitle] en la ficha («4 tarjetas»,
  /// «47 con ícono»). La ficha le da el estilo discreto del detalle.
  final Widget? preview;

  /// En qué ficha va. Varias entradas con la misma ficha se juntan en una sola,
  /// que al tocarla ofrece las opciones en una hoja (Respaldos: exportar o
  /// importar). Con [tile] la ficha usa el [title] y el [subtitle] de la
  /// entrada; sin él se deduce del [icon] y lleva el nombre y el detalle del
  /// tablero.
  final MoreTile? tile;

  MoreTile? get _kind => tile ?? _tileByIcon[icon];
}

/// La ficha de las entradas que no la dicen, según su icono (los que usaba la
/// lista de antes y los del tablero).
final _tileByIcon = <IconData, MoreTile>{
  LucideIcons.wallet: MoreTile.accounts,
  LucideIcons.creditCard: MoreTile.accounts,
  LucideIcons.tag: MoreTile.categories,
  LucideIcons.shapes: MoreTile.categories,
  LucideIcons.layers: MoreTile.spaces,
  LucideIcons.users: MoreTile.spaces,
  LucideIcons.upload: MoreTile.backups,
  LucideIcons.download: MoreTile.backups,
  LucideIcons.settings: MoreTile.appearance,
  LucideIcons.palette: MoreTile.appearance,
  LucideIcons.sun: MoreTile.appearance,
  LucideIcons.fingerprint: MoreTile.security,
  LucideIcons.shieldCheck: MoreTile.security,
  LucideIcons.piggyBank: MoreTile.game,
  LucideIcons.play: MoreTile.game,
  LucideIcons.info: MoreTile.about,
};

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
/// - Arriba, si se da [profile], una tarjeta blanca con tu inicial en un
///   círculo de tinta, tu nombre, tu espacio y un botón «Perfil».
/// - Debajo, una cuadrícula de fichas de dos en dos: cada una con su icono en un
///   cuadro de color suave, el nombre y una línea de detalle. Las entradas de
///   la misma [MoreTile] comparten ficha y se eligen en una hoja.
/// - Al final, si se da [onSignOut], «Cerrar sesión» en rojo, centrado y sin
///   caja.
class MoreScreen extends StatelessWidget {
  const MoreScreen({
    super.key,
    required this.entries,
    this.profile,
    this.onSignOut,
  });
  final List<MoreEntry> entries;
  final MoreProfile? profile;

  /// Cierra la sesión. Sin él no se ofrece al final de la pantalla (sigue en la
  /// hoja del perfil).
  final VoidCallback? onSignOut;

  /// Las fichas en el orden de su primera entrada.
  List<_TileData> get _tiles {
    final tiles = <_TileData>[];
    final byKind = <MoreTile, _TileData>{};
    for (final entry in entries) {
      final kind = entry._kind;
      final shared = kind == null ? null : byKind[kind];
      if (shared != null) {
        shared.entries.add(entry);
        continue;
      }
      final tile = _TileData(kind, [entry]);
      tiles.add(tile);
      if (kind != null) byKind[kind] = tile;
    }
    return tiles;
  }

  @override
  Widget build(BuildContext context) {
    final person = profile;
    final tiles = _tiles;
    final signOut = onSignOut;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
      children: [
        const ScreenTitle('Más'),
        if (person != null) ...[
          const SizedBox(height: 6),
          _ProfileCard(profile: person),
        ],
        const SizedBox(height: 14),
        for (var i = 0; i < tiles.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _Tile(tile: tiles[i])),
                  const SizedBox(width: 10),
                  Expanded(
                    child: i + 1 < tiles.length
                        ? _Tile(tile: tiles[i + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        if (signOut != null)
          Center(
            child: TextButton(
              onPressed: signOut,
              style: TextButton.styleFrom(
                foregroundColor: PistoColors.of(context).negative,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                textStyle: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              child: const Text('Cerrar sesión'),
            ),
          ),
      ],
    );
  }
}

/// Una ficha de la cuadrícula: una entrada, o varias de la misma [MoreTile].
class _TileData {
  _TileData(this.kind, this.entries);
  final MoreTile? kind;
  final List<MoreEntry> entries;

  MoreEntry get _first => entries.first;

  /// ¿Usa el nombre y el detalle del tablero en lugar de los de la entrada?
  bool get _fromBoard =>
      kind != null && (entries.length > 1 || _first.tile == null);

  String get title => _fromBoard ? kind!.title : _first.title;
  IconData get icon => _fromBoard ? kind!.icon : _first.icon;

  String get detail {
    if (!_fromBoard) return _first.subtitle;
    // Si de varias acciones solo queda una (quien solo ve un espacio puede
    // exportar pero no importar), el detalle dice cuál.
    if (kind == MoreTile.backups && entries.length == 1) return _first.title;
    return kind!.detail;
  }

  /// La línea viva de una ficha de una sola entrada, si la tiene.
  Widget? get preview => entries.length == 1 ? _first.preview : null;
}

/// Los dos tonos del cuadro del icono. En oscuro el fondo pastel deslumbraría:
/// el trazo se aclara y el fondo es ese mismo trazo muy diluido sobre la ficha.
(Color, Color) _tone(BuildContext context, MoreTile? kind) {
  final scheme = Theme.of(context).colorScheme;
  if (kind == null) {
    return (scheme.surfaceContainerHighest, scheme.onSurface);
  }
  if (Theme.of(context).brightness == Brightness.light) {
    return (kind.soft, kind.strong);
  }
  final strong = Color.lerp(kind.strong, Colors.white, .4)!;
  return (
    Color.alphaBlend(
      strong.withValues(alpha: .2),
      scheme.surfaceContainerLowest,
    ),
    strong,
  );
}

class _IconSquare extends StatelessWidget {
  const _IconSquare({required this.kind, required this.icon});
  final MoreTile? kind;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final (soft, strong) = _tone(context, kind);
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: strong),
    );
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
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: scheme.onSurface,
                foregroundColor: scheme.surface,
                child: Text(
                  profile.initial,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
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
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      profile.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Solo dibujo: toda la tarjeta abre el perfil.
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Perfil',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Una ficha: el icono en su cuadro de color, el nombre y una línea de detalle.
/// Con una sola entrada la abre; con varias, ofrece elegir en una hoja.
class _Tile extends StatelessWidget {
  const _Tile({required this.tile});
  final _TileData tile;

  Future<void> _open(BuildContext context) async {
    if (tile.entries.length == 1) {
      tile.entries.first.onTap();
      return;
    }
    final chosen = await showModalBottomSheet<MoreEntry>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => _ChoicesSheet(tile: tile),
    );
    chosen?.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final detail = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
    );
    final preview = tile.preview;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: _Pressable(
          onTap: () => _open(context),
          child: Container(
            constraints: const BoxConstraints(minHeight: 84),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _IconSquare(kind: tile.kind, icon: tile.icon),
                const Spacer(),
                const SizedBox(height: 10),
                Text(
                  tile.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                if (preview != null)
                  DefaultTextStyle.merge(
                    style: detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: preview,
                  )
                else
                  Text(
                    tile.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: detail,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Las opciones de una ficha que junta varias entradas: devuelve la elegida.
class _ChoicesSheet extends StatelessWidget {
  const _ChoicesSheet({required this.tile});
  final _TileData tile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                tile.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final entry in tile.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _IconSquare(kind: tile.kind, icon: entry.icon),
                title: Text(
                  entry.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  entry.subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                trailing: Icon(
                  LucideIcons.chevronRight,
                  color: scheme.onSurfaceVariant,
                ),
                onTap: () => Navigator.pop(context, entry),
              ),
          ],
        ),
      ),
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
