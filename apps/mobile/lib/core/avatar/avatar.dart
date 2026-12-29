import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../motion/haptics.dart';
import '../motion/motion.dart';
import '../theme/tokens.g.dart';
import '../motion/sheets.dart';
import '../widgets/pressable.dart';

/// Los dibujos que se pueden elegir para el avatar, además de la inicial: las
/// tres mascotas, fauna de Honduras, comida y gustos. Cada uno es un sticker
/// con fondo transparente en `assets/avatars/<id>.png`.
const avatarArt = <String, String>{
  'bony': 'Bony',
  'barrito': 'Barrito',
  'guara': 'Guara',
  'tucan': 'Tucán',
  'venado': 'Venado',
  'perezoso': 'Perezoso',
  'jaguar': 'Jaguar',
  'mono': 'Mono aullador',
  'colibri': 'Colibrí',
  'tortuga': 'Tortuga',
  'iguana': 'Iguana',
  'manati': 'Manatí',
  'pez-loro': 'Pez loro',
  'lechuza': 'Lechuza',
  'cafe': 'Café',
  'baleada': 'Baleada',
  'mango': 'Mango',
  'tajadas': 'Tajadas',
  'coco': 'Coco',
  'balon': 'Balón',
  'audifonos': 'Audífonos',
  'control': 'Control',
  'cactus': 'Cactus',
  'bicicleta': 'Bicicleta',
};

String avatarAsset(String id) => 'assets/avatars/$id.png';

/// Los fondos del avatar: la tinta de Pisto y los colores de las tarjetas.
const avatarColors = [
  PistoTokens.brandInk,
  Color(0xFF1F3FA0),
  Color(0xFF6A3FC4),
  Color(0xFF2E7D4F),
  Color(0xFFB5532E),
  Color(0xFF0F6E73),
  Color(0xFF8E2F5A),
  Color(0xFF8A6A12),
  Color(0xFFE8B931),
];

/// El avatar elegido: un dibujo (o la inicial, si [art] es nulo) sobre un
/// color. Se guarda solo en este teléfono.
class AvatarStore extends ChangeNotifier {
  AvatarStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  /// El de la app: el encabezado, Más y la hoja de cuenta lo escuchan.
  static final instance = AvatarStore();

  static const _key = 'pisto.avatar';
  final Future<SharedPreferences> Function() _prefs;

  String? _art;
  int _color = 0;
  bool _loaded = false;

  String? get art => _art;
  int get colorIndex => _color;
  Color get color => avatarColors[_color];

  /// Lee lo guardado una sola vez; si no se puede, queda la inicial en tinta.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final saved = (await _prefs()).getString(_key);
      if (saved == null) return;
      final [art, color] = saved.split('|');
      _art = avatarArt.containsKey(art) ? art : null;
      _color = (int.tryParse(color) ?? 0).clamp(0, avatarColors.length - 1);
      notifyListeners();
    } catch (_) {
      // Sin almacenamiento (o un valor raro): la inicial de siempre.
    }
  }

  Future<void> choose({String? art, int? color, bool initial = false}) async {
    if (initial) {
      _art = null;
    } else if (art != null && avatarArt.containsKey(art)) {
      _art = art;
    }
    if (color != null) _color = color.clamp(0, avatarColors.length - 1);
    notifyListeners();
    try {
      await (await _prefs()).setString(_key, '${_art ?? ''}|$_color');
    } catch (_) {
      // Si no se pudo guardar, se ve igual hasta cerrar la app.
    }
  }
}

/// El avatar de la persona: su dibujo o su inicial, sobre su color. Al
/// cambiarlo, el nuevo entra con un pequeño giro.
class PistoAvatar extends StatelessWidget {
  const PistoAvatar({
    super.key,
    required this.initial,
    this.size = 44,
    this.store,
    this.art,
    this.colorIndex,
    this.forceInitial = false,
  });

  final String initial;
  final double size;

  /// De dónde sale la elección; sin [art] ni [colorIndex] se usa la de la app.
  final AvatarStore? store;
  final String? art;
  final int? colorIndex;

  /// La inicial aunque haya un dibujo elegido (la muestra «Mi inicial»).
  final bool forceInitial;

  @override
  Widget build(BuildContext context) {
    final source = store ?? AvatarStore.instance;
    return ListenableBuilder(
      listenable: source,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final dark = scheme.brightness == Brightness.dark;
        final index = colorIndex ?? source.colorIndex;
        final picked = forceInitial ? null : art ?? source.art;
        // En oscuro la tinta se pierde: va el papel con la letra en tinta.
        final background = index == 0 && dark
            ? scheme.onSurface
            : avatarColors[index];
        final ink = background.computeLuminance() > .45
            ? PistoTokens.brandInk
            : Colors.white;
        final content = picked == null
            ? Text(
                initial,
                key: ValueKey('initial:$initial'),
                // Mide lo que su círculo: con letra grande se saldría de él.
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: PistoTokens.fontFamily,
                  fontSize: size * .4,
                  fontWeight: FontWeight.w800,
                  color: ink,
                  height: 1,
                ),
              )
            : Image.asset(
                avatarAsset(picked),
                key: ValueKey(picked),
                width: size * .9,
                height: size * .9,
                filterQuality: FilterQuality.medium,
                // Si faltara el archivo, la inicial.
                errorBuilder: (context, error, stack) => Text(
                  initial,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: size * .4,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              );
        return ExcludeSemantics(
          child: AnimatedContainer(
            duration: motionDuration(context, PistoMotion.standard),
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: background,
              shape: BoxShape.circle,
            ),
            child: AnimatedSwitcher(
              duration: motionDuration(
                context,
                const Duration(milliseconds: 320),
              ),
              switchInCurve: PistoMotion.spring,
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: animation,
                child: RotationTransition(
                  turns: Tween(begin: -.08, end: 0.0).animate(animation),
                  child: child,
                ),
              ),
              child: content,
            ),
          ),
        );
      },
    );
  }
}

ValueKey<String> avatarArtKey(String id) => ValueKey<String>('avatar-art-$id');
ValueKey<String> avatarColorKey(int index) =>
    ValueKey<String>('avatar-color-$index');

/// La hoja para elegir el avatar: arriba cómo queda, debajo los dibujos (la
/// inicial primero) y los colores. Cada toque se guarda en el acto.
Future<void> showAvatarPicker(
  BuildContext context, {
  required String initial,
  AvatarStore? store,
}) => showPistoSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => AvatarPicker(initial: initial, store: store),
);

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({super.key, required this.initial, this.store});
  final String initial;
  final AvatarStore? store;

  @override
  Widget build(BuildContext context) {
    final source = store ?? AvatarStore.instance;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: ListenableBuilder(
          listenable: source,
          builder: (context, _) {
            Widget choice({
              required Key key,
              required String label,
              required bool selected,
              required VoidCallback onTap,
              required Widget child,
            }) => Semantics(
              button: true,
              selected: selected,
              label: label,
              excludeSemantics: true,
              child: Sinks(
                child: InkWell(
                  key: key,
                  onTap: () {
                    Haptics.selection();
                    onTap();
                  },
                  customBorder: const CircleBorder(),
                  child: AnimatedContainer(
                    duration: motionDuration(context, PistoMotion.fast),
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? scheme.onSurface : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: child,
                  ),
                ),
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tu avatar',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Se guarda en este teléfono.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: PistoAvatar(initial: initial, size: 96, store: source),
                ),
                const SizedBox(height: 22),
                Text('Personaje', style: theme.textTheme.labelLarge),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    choice(
                      key: const ValueKey('avatar-initial'),
                      label: 'Mi inicial',
                      selected: source.art == null,
                      onTap: () => source.choose(initial: true),
                      child: PistoAvatar(
                        initial: initial,
                        size: 52,
                        colorIndex: source.colorIndex,
                        forceInitial: true,
                      ),
                    ),
                    for (final MapEntry(key: id, value: name)
                        in avatarArt.entries)
                      choice(
                        key: avatarArtKey(id),
                        label: name,
                        selected: source.art == id,
                        onTap: () => source.choose(art: id),
                        child: PistoAvatar(
                          initial: initial,
                          size: 52,
                          art: id,
                          colorIndex: source.colorIndex,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('Color', style: theme.textTheme.labelLarge),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < avatarColors.length; i++)
                      choice(
                        key: avatarColorKey(i),
                        label: 'Color ${i + 1}',
                        selected: source.colorIndex == i,
                        onTap: () => source.choose(color: i),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color:
                                i == 0 && scheme.brightness == Brightness.dark
                                ? scheme.onSurface
                                : avatarColors[i],
                            shape: BoxShape.circle,
                          ),
                          child: source.colorIndex == i
                              ? Icon(
                                  LucideIcons.check,
                                  size: 18,
                                  color:
                                      avatarColors[i].computeLuminance() > .45
                                      ? PistoTokens.brandInk
                                      : Colors.white,
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
