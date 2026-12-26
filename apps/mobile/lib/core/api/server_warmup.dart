import 'dart:async';
import 'dart:math' as math;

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
///
/// Un servidor dormido acepta la conexión y tarda; sin internet ni siquiera se
/// conecta ([offline]). En ese caso se sigue intentando cada pocos segundos,
/// mientras la app se vea, para que todo siga solo cuando vuelva la conexión.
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

  /// El último intento no llegó a conectar: no hay internet. Mientras tanto
  /// también [sleeping], pero lo que falta no es que el servidor despierte.
  bool offline = false;

  String? _apiUrl;
  bool _waking = false, _hidden = false, _disposed = false;
  Timer? _graceTimer, _pauseTimer;
  Completer<void>? _pausing;
  DateTime? _lastAnswer;
  AppLifecycleListener? _lifecycle;

  /// Para pruebas: la hora actual.
  @visibleForTesting
  DateTime Function() now = DateTime.now;

  /// Lo que tardaron los últimos arranques en frío, en promedio; null si nunca
  /// se midió uno.
  Duration? estimate;

  bool get started => _started;

  /// Tiempo desde que abrió la app (no desde que se pintó una pantalla). Lo que
  /// se pasó sin internet no cuenta.
  Duration get elapsed => _clock.elapsed;

  /// Lo que falta según [estimate]; nulo si nunca se midió.
  Duration? get remaining => remainingAt(elapsed, estimate);

  /// Cuánto va de la espera (0 a 1); nulo si nunca se midió.
  double? get progress => progressAt(elapsed, estimate);

  /// Ya tarda bastante más de lo que suele.
  bool get late => lateAt(elapsed, estimate);

  static Duration? remainingAt(Duration elapsed, Duration? usual) {
    if (usual == null) return null;
    final left = usual - elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  /// Sale de lo medido las veces anteriores: corre parejo hasta lo que suele
  /// tardar y de ahí casi no avanza. Nunca llega al final sin respuesta y, sin
  /// una medida, no se inventa.
  static double? progressAt(Duration elapsed, Duration? usual) {
    if (usual == null || usual <= Duration.zero) return null;
    final t = elapsed.inMilliseconds / usual.inMilliseconds;
    return t < 1 ? .9 * t : .9 + .07 * (1 - math.exp(1 - t));
  }

  static bool lateAt(Duration elapsed, Duration? usual) =>
      elapsed >
      (usual == null
          ? const Duration(seconds: 90)
          : usual * 1.5 + const Duration(seconds: 10));

  void start(String apiUrl) {
    if (_started) return;
    _started = true;
    _apiUrl = apiUrl;
    _clock.start();
    _startGrace();
    _lifecycle = AppLifecycleListener(
      onResume: resumed,
      onHide: () => _hidden = true,
    );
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
    _hidden = false;
    // Sin internet se había dejado de intentar: se prueba de una vez.
    _endPause();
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

  /// La persona pidió reintentar: no se espera al siguiente intento.
  void knock() {
    if (awake) return;
    if (offline) {
      offline = false;
      notifyListeners();
    }
    _endPause();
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
    for (var attempt = 0; !awake && !_disposed; attempt++) {
      var connected = true;
      try {
        final response = await client
            .get(url)
            .timeout(const Duration(seconds: 100));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          markAwake();
        }
      } on TimeoutException {
        // Conectó y aún no contesta: sigue arrancando.
      } catch (_) {
        connected = false;
      }
      if (awake || _disposed) break;
      if (!connected) _clock.reset();
      if (offline == connected) {
        offline = !connected;
        notifyListeners();
      }
      await _pause(Duration(seconds: math.min(2 + attempt * 2, 10)));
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

  /// Un respiro entre intentos. Con la app oculta no se intenta: sigue al
  /// volver ([resumed]).
  Future<void> _pause(Duration time) {
    final pausing = _pausing = Completer<void>();
    _pauseTimer = _hidden ? null : Timer(time, _endPause);
    return pausing.future;
  }

  void _endPause() {
    _pauseTimer?.cancel();
    _pauseTimer = null;
    final pausing = _pausing;
    _pausing = null;
    pausing?.complete();
  }

  /// Cualquier respuesta real del servidor también cuenta como despierto.
  void markAwake() {
    _lastAnswer = now();
    if (awake) return;
    awake = true;
    sleeping = false;
    offline = false;
    _graceTimer?.cancel();
    _endPause();
    notifyListeners();
  }

  /// Para pruebas y capturas: el servidor dejó de contestar.
  @visibleForTesting
  void markSleeping({bool offline = false}) {
    awake = false;
    sleeping = true;
    this.offline = offline;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _graceTimer?.cancel();
    _endPause();
    _lifecycle?.dispose();
    super.dispose();
  }
}
