import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Dónde se guarda la copia. En el teléfono, cifrada (Keystore / Keychain).
abstract class SnapshotStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureSnapshotStorage implements SnapshotStorage {
  const SecureSnapshotStorage();
  static const _storage = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MemorySnapshotStorage implements SnapshotStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// No hay copia de esa lectura: hay que esperar al servidor.
class SnapshotMiss implements Exception {
  const SnapshotMiss();
}

/// Lo último que se vio al abrir la app: la lista de espacios y lo que pinta el
/// inicio (saldos, categorías, resumen del mes y últimos movimientos).
///
/// Así, si el servidor está dormido, la app abre con eso en vez de una pantalla
/// de espera, y lo actualiza cuando el servidor contesta. Es solo para leer:
/// nada se guarda ni se edita contra la copia. Es de una sola persona y se borra
/// al cerrar sesión o cambiar de cuenta.
class ResponseSnapshot {
  ResponseSnapshot([this._storage = const SecureSnapshotStorage()]);
  final SnapshotStorage _storage;

  /// La de la app, para [fromSnapshot]. Sin ella (las pruebas) no hay copia.
  static ResponseSnapshot? active;

  static const _prefix = 'money-manager.snapshot.';
  static final _kept = [
    RegExp(r'^/me$'),
    RegExp(r'^/workspaces/[^/]+/accounts(\?.*)?$'),
    RegExp(r'^/workspaces/[^/]+/categories\?status=all$'),
    RegExp(r'^/workspaces/[^/]+/transactions\?limit=3&offset=0&'),
    _monthOfAccount,
  ];

  /// Lo que entró y salió en el mes por una cuenta (la tarjeta de delante).
  static final _monthOfAccount = RegExp(
    r'^/workspaces/[^/]+/transactions\?limit=1&offset=0&.*accountId=.*from=',
  );

  /// Solo lo que pinta el arranque; el resto de la app siempre va al servidor.
  static bool keeps(String path) =>
      _kept.any((rule) => rule.hasMatch(path)) || _isHomeMonth(path);

  /// El resumen del mes que pinta Billetera: del día 1 a hoy, por mes y sin
  /// filtros. Los de la pestaña Estadísticas (otros periodos, día a día, una
  /// cuenta) no se guardan: como solo se queda uno, lo borrarían.
  static bool _isHomeMonth(String path) {
    if (!_isStatistics(path)) return false;
    final query = Uri.parse(path).queryParameters;
    final from = query['from'] ?? '', to = query['to'] ?? '';
    return query.length == 3 &&
        query['granularity'] == 'month' &&
        from.length == 10 &&
        from.endsWith('-01') &&
        to.startsWith(from.substring(0, 7));
  }

  String? _user;
  Map<String, Object?> _bodies = {};
  Timer? _save;
  Future<void>? _loading;

  bool get isEmpty => _bodies.isEmpty;

  /// Cambia de persona. Al cerrar sesión o entrar con otra cuenta se borra la
  /// copia de la anterior.
  Future<void> bind(String? user) {
    if (user == _user) return _loading ?? Future.value();
    final previous = _user;
    _user = user;
    _bodies = {};
    _save?.cancel();
    return _loading = () async {
      try {
        if (previous != null) await _storage.delete('$_prefix$previous');
        if (user == null) return;
        final raw = await _storage.read('$_prefix$user');
        if (raw == null || _user != user) return;
        final data = jsonDecode(raw);
        if (data is Map<String, dynamic>) _bodies = {...data, ..._bodies};
      } catch (_) {
        /* Sin copia: se espera al servidor como siempre. */
      }
    }();
  }

  /// La última respuesta guardada para [path]. Del resumen del mes vale la de
  /// otro día del mismo mes: es lo último que se vio, y la app lo dice.
  Object? peek(String path) {
    final exact = _bodies[path];
    if (exact != null || !_isStatistics(path)) return exact;
    final wanted = Uri.parse(path);
    for (final MapEntry(:key, :value) in _bodies.entries) {
      final stored = Uri.parse(key);
      if (stored.path != wanted.path) continue;
      final a = {...stored.queryParameters}..remove('to');
      final b = {...wanted.queryParameters}..remove('to');
      if (a.length == b.length && a.entries.every((e) => b[e.key] == e.value)) {
        return value;
      }
    }
    return null;
  }

  void keep(String path, Object? body) {
    if (_user == null || body == null || !keeps(path)) return;
    if (_isStatistics(path)) {
      // Un solo resumen por espacio: los de otros días se reemplazan.
      final base = path.split('?').first;
      _bodies.removeWhere((key, _) => key.startsWith('$base?'));
    }
    if (_monthOfAccount.hasMatch(path)) {
      // Uno por cuenta: el del mes pasado ya no se enseña.
      final base = path.split('from=').first;
      _bodies.removeWhere((key, _) => key.startsWith('${base}from='));
    }
    _bodies[path] = body;
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 600), _persist);
  }

  static bool _isStatistics(String path) =>
      path.split('?').first.endsWith('/statistics');

  Future<void> _persist() async {
    final user = _user;
    if (user == null) return;
    try {
      await _storage.write('$_prefix$user', jsonEncode(_bodies));
    } catch (_) {
      /* La copia es una ayuda; si no se guarda, se espera al servidor. */
    }
  }
}

/// Para saber si alguna lectura se contestó con la copia.
class _SnapshotRun {
  int served = 0;
}

/// Corre [read] contestando sus lecturas con lo último guardado, sin red.
/// Devuelve null si no hay copia (o si [read] no pasó por la API, como con los
/// repositorios de prueba): entonces hay que esperar al servidor.
Future<T?> fromSnapshot<T>(Future<T> Function() read) async {
  final snapshot = ResponseSnapshot.active;
  if (snapshot == null || snapshot.isEmpty) return null;
  final run = _SnapshotRun();
  try {
    final value = await runZoned(read, zoneValues: {_SnapshotRun: run});
    return run.served > 0 ? value : null;
  } on SnapshotMiss {
    return null;
  }
}

/// Para [ApiClient]: la lectura de [path] dentro de [fromSnapshot], o null si
/// no se está leyendo de la copia.
Object? snapshotRead(ResponseSnapshot? snapshot, String path) {
  final run = Zone.current[_SnapshotRun];
  if (run is! _SnapshotRun) return null;
  final body = snapshot?.peek(path);
  if (body == null) throw const SnapshotMiss();
  run.served++;
  return body;
}
