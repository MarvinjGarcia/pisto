import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'season_calendar.dart';
import 'tokens.g.dart';

/// La apariencia elegida en este dispositivo: el modo (sistema, claro u
/// oscuro), el tema de color (Papel, Grafito, Bosque…) y la temporada
/// (Septiembre patrio, Navidad…): la que toca por calendario, una elegida a
/// mano o ninguna. Se guarda en el teléfono.
class ThemeController extends ChangeNotifier {
  ThemeController({
    ThemeMode initial = ThemeMode.system,
    String palette = PistoTokens.defaultTheme,
    String season = seasonAuto,
    this.persist = true,
    DateTime Function()? clock,
  }) : mode = initial,
       palette = _known(palette),
       seasonSetting = _knownSeason(season),
       _clock = clock ?? DateTime.now;
  final bool persist;
  ThemeMode mode;

  /// El id del tema de color.
  String palette;

  /// [seasonAuto] (la del calendario), [seasonNone] o el id de una temporada
  /// elegida a mano, que se queda puesta sea la fecha que sea.
  String seasonSetting;
  final DateTime Function() _clock;
  late final _preferences = SharedPreferencesAsync();

  static const seasonAuto = 'auto', seasonNone = 'none';
  static const _modeKey = 'money-manager.theme';
  static const _paletteKey = 'money-manager.palette';
  static const _seasonKey = 'money-manager.season';

  static String _known(String? id) =>
      PistoTokens.themes.any((theme) => theme.id == id)
      ? id!
      : PistoTokens.defaultTheme;

  static String _knownSeason(String? id) =>
      id == seasonNone || PistoTokens.seasons.any((s) => s.id == id)
      ? id!
      : seasonAuto;

  /// El tema de color elegido.
  PistoThemeTokens get theme =>
      PistoTokens.themes.firstWhere((theme) => theme.id == palette);

  /// ¿La temporada sigue al calendario?
  bool get seasonFollowsCalendar => seasonSetting == seasonAuto;

  /// El día de hoy, según el reloj de la app.
  DateTime get today => _clock();

  /// La temporada que toca hoy por fecha, se esté usando o no.
  PistoSeasonTokens? get seasonToday => activeSeason(_clock());

  /// La temporada que se ve: la del calendario o la elegida (o ninguna).
  PistoSeasonTokens? get season => seasonFollowsCalendar
      ? seasonToday
      : PistoTokens.seasons.where((s) => s.id == seasonSetting).firstOrNull;

  /// Los colores con que se pinta la app en [brightness]: los del tema y, si
  /// toca, el acento de la temporada encima.
  PistoPalette paletteFor(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final base = dark ? theme.dark : theme.light;
    final layer = season;
    return layer == null ? base : (dark ? layer.dark : layer.light).apply(base);
  }

  /// Los del modo contrario, para lo que se pinta «al revés» (una ficha de
  /// tinta con texto claro).
  PistoPalette inverseFor(Brightness brightness) => paletteFor(
    brightness == Brightness.dark ? Brightness.light : Brightness.dark,
  );

  Future<void> load() async {
    try {
      final saved = await _preferences.getString(_modeKey);
      mode = ThemeMode.values.firstWhere(
        (value) => value.name == saved,
        orElse: () => ThemeMode.system,
      );
      palette = _known(await _preferences.getString(_paletteKey));
      seasonSetting = _knownSeason(await _preferences.getString(_seasonKey));
    } catch (_) {
      /* Theme remains available when preferences storage fails. */
    }
  }

  Future<void> setMode(ThemeMode value) async {
    mode = value;
    notifyListeners();
    await _save(() => _preferences.setString(_modeKey, value.name));
  }

  Future<void> setPalette(String id) async {
    palette = _known(id);
    notifyListeners();
    await _save(() => _preferences.setString(_paletteKey, palette));
  }

  /// Elige a mano una temporada (`null` = ninguna). Deja de seguir al
  /// calendario: se queda puesta hasta que se cambie.
  Future<void> setSeason(String? id) =>
      _setSeasonSetting(id == null ? seasonNone : _knownSeason(id));

  /// Que la temporada siga al calendario o no. Al apagarlo se queda la que
  /// se está viendo, para que nada cambie de golpe.
  Future<void> setSeasonFollowsCalendar(bool value) =>
      _setSeasonSetting(value ? seasonAuto : (season?.id ?? seasonNone));

  Future<void> _setSeasonSetting(String value) async {
    seasonSetting = value;
    notifyListeners();
    await _save(() => _preferences.setString(_seasonKey, value));
  }

  Future<void> _save(Future<void> Function() write) async {
    if (!persist) return;
    try {
      await write();
    } catch (_) {}
  }
}
