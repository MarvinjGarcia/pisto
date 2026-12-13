import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Las mascotas que se pueden elegir en Apariencia.
enum MascotKind {
  bony('Bony', 'Schnauzer leal y curiosa'),
  barrito('Barrito', 'Alcancía de barro lenca'),
  guara('Guara', 'Guara roja conversadora');

  const MascotKind(this.label, this.description);
  final String label, description;
}

/// La mascota elegida (o ninguna). Se guarda en este teléfono; sin elegir,
/// acompaña Bony.
class MascotStore extends ChangeNotifier {
  MascotStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  /// La de la app: los estados vacíos, los errores y las celebraciones la
  /// escuchan.
  static final instance = MascotStore();

  static const _key = 'pisto.mascot';
  static const _none = 'none';
  final Future<SharedPreferences> Function() _prefs;

  MascotKind? _kind = MascotKind.bony;
  bool _loaded = false;

  /// `null`: la persona prefirió no tener mascota.
  MascotKind? get kind => _kind;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final saved = (await _prefs()).getString(_key);
      if (saved == null) return;
      _kind = saved == _none
          ? null
          : MascotKind.values.where((k) => k.name == saved).firstOrNull ??
                MascotKind.bony;
      notifyListeners();
    } catch (_) {
      // Sin almacenamiento: Bony.
    }
  }

  Future<void> choose(MascotKind? kind) async {
    _kind = kind;
    notifyListeners();
    try {
      await (await _prefs()).setString(_key, kind?.name ?? _none);
    } catch (_) {
      // Si no se pudo guardar, se ve igual hasta cerrar la app.
    }
  }

  /// Solo para pruebas: vuelve al estado de una instalación nueva.
  @visibleForTesting
  void reset() {
    _kind = MascotKind.bony;
    _loaded = false;
  }
}
