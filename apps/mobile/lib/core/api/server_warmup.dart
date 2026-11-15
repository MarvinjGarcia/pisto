import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Despierta la API apenas abre la app y mide cuánto tarda.
///
/// El servidor gratuito se duerme cuando nadie lo usa. Este aviso sale antes de
/// la biometría y del login (sin sesión: `/health` no la pide), así el servidor
/// va despertando mientras la persona se identifica. Los arranques en frío que
/// tardaron se guardan para decir, la próxima vez, cuánto suele tardar.
class ServerWarmup extends ChangeNotifier {
  ServerWarmup({
    this.transport,
    Future<SharedPreferences> Function()? prefs,
  }) : _prefs = prefs ?? SharedPreferences.getInstance;

  /// El de la app. Las pruebas que no lo arrancan ven un servidor sin datos.
  static ServerWarmup instance = ServerWarmup();

  static const _key = 'money-manager.server-wake-ms';

  /// Menos que esto no fue un arranque en frío: no cuenta para la estimación.
  static const coldStart = Duration(seconds: 4);

  /// Para pruebas; si falta, se usa un cliente propio que se cierra al terminar.
  final http.Client? transport;
  final Future<SharedPreferences> Function() _prefs;
  final _clock = Stopwatch();
  bool _started = false;

  /// El servidor ya contestó.
  bool awake = false;

  /// Lo que tardaron los últimos arranques en frío, en promedio; null si nunca
  /// se midió uno.
  Duration? estimate;

  bool get started => _started;

  /// Tiempo desde que abrió la app (no desde que se pintó una pantalla).
  Duration get elapsed => _clock.elapsed;

  void start(String apiUrl) {
    if (_started) return;
    _started = true;
    _clock.start();
    unawaited(_wake(apiUrl));
  }

  Future<void> _wake(String apiUrl) async {
    List<int> past = const [];
    try {
      final prefs = await _prefs();
      past = [
        for (final value in prefs.getStringList(_key) ?? const <String>[])
          ?int.tryParse(value),
      ];
      if (past.isNotEmpty) {
        estimate = Duration(
          milliseconds: past.reduce((a, b) => a + b) ~/ past.length,
        );
        notifyListeners();
      }
    } catch (_) {
      /* Sin estimación: la pantalla usa el aviso general. */
    }
    final client = transport ?? http.Client();
    final url = Uri.parse('${apiUrl.replaceFirst(RegExp(r'/$'), '')}/health');
    // Una sola petición larga: el servidor contesta cuando termina de arrancar.
    for (var attempt = 0; attempt < 3 && !awake; attempt++) {
      try {
        final response = await client
            .get(url)
            .timeout(const Duration(seconds: 100));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          markAwake();
        }
      } catch (_) {
        /* Sin red o el servidor aún no responde: se reintenta. */
      }
    }
    if (transport == null) client.close();
    final took = _clock.elapsed;
    if (awake && took >= coldStart) {
      try {
        final prefs = await _prefs();
        // Los cinco más recientes, el último al final.
        final all = [...past, took.inMilliseconds];
        await prefs.setStringList(_key, [
          for (final value in all.skip(all.length > 5 ? all.length - 5 : 0))
            '$value',
        ]);
      } catch (_) {
        /* La medición es solo una ayuda. */
      }
    }
  }

  /// Cualquier respuesta real del servidor también cuenta como despierto.
  void markAwake() {
    if (awake) return;
    awake = true;
    notifyListeners();
  }
}
