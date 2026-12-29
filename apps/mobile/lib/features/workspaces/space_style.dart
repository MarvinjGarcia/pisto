import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/text.dart';
import '../../core/usage_store.dart';
import '../accounts/account_style.dart' show cardPalette;
import '../categories/category.dart' show categoryColor;
import '../categories/category_icons.dart';
import 'finance_repository.dart';

/// Cómo se ve un espacio: su color y su icono. Un icono nulo es el de «espacio».
typedef SpaceLook = ({String? icon, String color});

/// En qué orden se reparten los colores a los espacios sin uno elegido: los
/// primeros, bien distintos entre sí.
const _order = [0, 2, 4, 1, 5, 6, 7, 3];

const _words = {
  'plane': ['viaj', 'vacacion', 'tour'],
  'briefcase-business': [
    'negocio',
    'trabajo',
    'empresa',
    'oficina',
    'emprend',
    'freelance',
    'tienda',
  ],
  'house': ['casa', 'hogar', 'apart', 'alquiler'],
  'users': ['familia', 'pareja', 'compartid', 'amig', 'nosotros'],
  'graduation-cap': ['estudi', 'universidad', 'colegio', 'escuela'],
  'party-popper': ['boda', 'fiesta', 'evento', 'cumple'],
  'piggy-bank': ['ahorro'],
  'church': ['iglesia'],
  'wallet': ['personal', 'mio', 'mis '],
};

/// El icono que sugiere el nombre de un espacio, o nulo si no se reconoce.
String? suggestSpaceIcon(String name) {
  final text = normalizeText(name.trim());
  for (final MapEntry(:key, value: words) in _words.entries) {
    if (hasWord(text, words)) return key;
  }
  return null;
}

/// El color y el icono de cada espacio, para reconocerlo de un vistazo. Lo elegido
/// se guarda en este teléfono; lo demás sale del nombre y del orden.
class SpaceStyles extends ChangeNotifier {
  SpaceStyles(this._store);
  final UsageStore _store;
  final _chosen = <String, SpaceStyle>{};
  List<String> _ids = const [];
  bool _disposed = false;

  Future<void> load(List<Workspace> spaces) async {
    final ids = [for (final space in spaces) space.id];
    for (final id in ids) {
      if (!_chosen.containsKey(id)) _chosen[id] = await _store.spaceStyle(id);
    }
    if (_disposed) return;
    _ids = ids;
    notifyListeners();
  }

  /// Lo elegido a mano para [id]; nulo en cada cosa que no se eligió.
  SpaceStyle chosen(String? id) => _chosen[id] ?? (icon: null, color: null);

  /// El color que le toca a un espacio sin uno elegido; el de uno nuevo es el
  /// siguiente.
  String defaultColor(String? id) {
    final at = id == null ? -1 : _ids.indexOf(id);
    return cardPalette[_order[(at < 0 ? _ids.length : at) % _order.length]].hex;
  }

  SpaceLook look(String id, String name) {
    final style = chosen(id);
    return (
      icon: style.icon ?? suggestSpaceIcon(name),
      color: style.color ?? defaultColor(id),
    );
  }

  Future<void> save(String id, SpaceStyle style) async {
    if (style == chosen(id)) return;
    _chosen[id] = style;
    notifyListeners();
    await _store.saveSpaceStyle(id, style);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// El cuadro de color de un espacio, con su icono.
class SpaceTile extends StatelessWidget {
  const SpaceTile(this.look, {super.key, this.size = 40});
  final SpaceLook look;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: categoryColor(look.color),
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: Icon(
      look.icon == null ? LucideIcons.layers : categoryIconFor(look.icon).icon,
      size: size * .52,
      color: Colors.white,
    ),
  );
}
