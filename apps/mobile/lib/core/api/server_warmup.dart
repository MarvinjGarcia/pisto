import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Despierta la API apenas abre la app y mide cuánto tarda.
///
/// El servidor gratuito se duerme cuando nadie lo usa. Este aviso sale antes de
/// la biometría y del login (sin sesión: `/health` no la pide), así el servidor
/// va despertando mientras la persona se identifica. Los arranques en frío que
/// tardaron se guardan para decir, la próxima vez, cuánto suele tardar.
///
/// [sleeping] es lo que mira la app para no dejar abrir módulos ni registrar
/// mientras el servidor no contesta. También vuelve a mirar al regresar a la
/// app después de un rato largo, porque el servidor se duerme a los 15 minutos.
class ServerWarmup extends ChangeNotifier {
  ServerWarmup({this.transport, Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  /// El de la app. Las pruebas que no lo arrancan ven un servidor sin datos.
  static ServerWarmup instance = ServerWarmup();

  static const _key = 'money-manager.server-wake-ms';

  /// Menos que esto no fue un arranque en frío: no cuenta para la estimación.
  static const coldStart = Duration(seconds: 4);

  /// Lo que se le da al servidor para contestar antes de tratarlo como
  /// dormido: así un servidor despierto no hace parpadear la app.
  static const grace = Duration(milliseconds: 1500);

  /// Sin respuestas durante este tiempo, el servidor gratuito ya se durmió
  /// (lo hace a los 15 minutos).
  static const nap = Duration(minutes: 14);

  /// Para pruebas; si falta, se usa un cliente propio que se cierra al terminar.
  final http.Client? transport;
  final Future<SharedPreferences> Function() _prefs;
  final _clock = Stopwatch();
  bool _started = false;

  /// El servidor ya contestó.
  bool awake = false;

  /// No contestó dentro de [grace]: la app espera antes de dejar abrir módulos
  /// o registrar movimientos.
  bool sleeping = false;

  String? _apiUrl;
  bool _waking = false;
  Timer? _graceTimer;
  DateTime? _lastAnswer;
  AppLifecycleListener? _lifecycle;

  /// Para pruebas: la hora actual.
  @visibleForTesting
  DateTime Function() now = DateTime.now;

  /// Lo que tardaron los últimos arranques en frío, en promedio; null si nunca
  /// se midió uno.
  Duration? estimate;

  bool get started => _started;

  /// Tiempo desde que abrió la app (no desde que se pintó una pantalla).
  Duration get elapsed => _clock.elapsed;

  void start(String apiUrl) {
    if (_started) return;
    _started = true;
    _apiUrl = apiUrl;
    _clock.start();
    _startGrace();
    _lifecycle = AppLifecycleListener(onResume: resumed);
    unawaited(_wake(apiUrl));
  }

  void _startGrace() {
    _graceTimer?.cancel();
    _graceTimer = Timer(grace, () {
      if (awake || sleeping) return;
      sleeping = true;
      notifyListeners();
    });
  }

  /// Al volver a la app: si el servidor lleva más de [nap] sin contestar, ya
  /// se durmió. Se le despierta de nuevo y la espera vuelve a contar.
  void resumed() {
    final url = _apiUrl, last = _lastAnswer;
    if (!_started || url == null || !awake || last == null) return;
    if (now().difference(last) < nap) return;
    awake = false;
    _clock
      ..reset()
      ..start();
    _startGrace();
    unawaited(_wake(url));
  }

  Future<void> _wake(String apiUrl) async {
    if (_waking) return;
    _waking = true;
    try {
      await _ping(apiUrl);
    } finally {
      _waking = false;
    }
  }

  Future<void> _ping(String apiUrl) async {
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
    _lastAnswer = now();
    if (awake) return;
    awake = true;
    sleeping = false;
    _graceTimer?.cancel();
    notifyListeners();
  }

  /// Para pruebas: el servidor dejó de contestar.
  @visibleForTesting
  void markSleeping() {
    awake = false;
    sleeping = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _graceTimer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}
