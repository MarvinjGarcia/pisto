import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/session_controller.dart';
import 'response_snapshot.dart';
import 'server_warmup.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.auth,
    http.Client? transport,
    this.snapshot,
  }) : _transport = transport ?? http.Client();
  final String baseUrl;
  final AuthGateway auth;

  /// Copia de las lecturas del arranque, para abrir sin esperar al servidor.
  final ResponseSnapshot? snapshot;
  final http.Client _transport;
  // Home loads six resources. Bound reads across screens (and their retries)
  // so a small API instance keeps capacity for health checks and writes.
  int _activeReads = 0;
  final _waitingReads = <Completer<void>>[];
  bool _disposed = false;

  Future<void> _acquireRead() async {
    if (_activeReads < 2) {
      _activeReads++;
      return;
    }
    final waiting = Completer<void>();
    _waitingReads.add(waiting);
    await waiting.future;
  }

  void _releaseRead() {
    if (_waitingReads.isNotEmpty) {
      _waitingReads.removeAt(0).complete();
    } else {
      _activeReads--;
    }
  }

  Future<http.Response> _send(
    String method,
    String path,
    String token,
    Map<String, Object?>? body,
  ) async {
    final read = method.toUpperCase() == 'GET';
    for (var attempt = 0; ; attempt++) {
      final abort = Completer<void>();
      final request = http.AbortableRequest(
        method,
        Uri.parse('${baseUrl.replaceFirst(RegExp(r'/$'), '')}$path'),
        abortTrigger: abort.future,
      );
      request.headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      });
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      try {
        final response = await (() async => http.Response.fromStream(
          await _transport.send(request),
        ))().timeout(Duration(seconds: read ? 45 : 20));
        if (read &&
            attempt == 0 &&
            [502, 503, 504].contains(response.statusCode)) {
          continue;
        }
        return response;
      } on TimeoutException {
        if (!abort.isCompleted) abort.complete();
        if (!read || attempt != 0) rethrow;
      } on http.ClientException {
        if (!read || attempt != 0) rethrow;
      }
    }
  }

  Future<Object?> get(String path) => request('GET', path);
  Future<Object?> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool showValidationMessage = false,
  }) async {
    final read = method.toUpperCase() == 'GET';
    // Dentro de fromSnapshot: lo último guardado, sin tocar la red.
    if (read) {
      final cached = snapshotRead(snapshot, path);
      if (cached != null) return cached;
    }
    if (read) await _acquireRead();
    try {
      if (_disposed) throw const ApiException('La conexión se cerró.');
      final token = await auth.accessToken();
      final response = await _send(method, path, token, body);
      // Contestó: el servidor ya despertó, sea cual sea la respuesta.
      ServerWarmup.instance.markAwake();
      if (showValidationMessage &&
          [400, 409, 413, 503].contains(response.statusCode)) {
        Object? data;
        try {
          data = jsonDecode(response.body);
        } catch (_) {
          /* Do not expose server details. */
        }
        final message = data is Map ? data['message'] : null;
        throw ApiException(
          message is String && message.length <= 400
              ? message
              : 'No pudimos procesar el respaldo. Revisa su formato y tamaño.',
          status: response.statusCode,
        );
      }
      if (response.statusCode == 401) {
        throw const ApiException(
          'Tu sesión no es válida. Cierra sesión y vuelve a ingresar.',
          status: 401,
        );
      }
      if (response.statusCode == 403) {
        throw const ApiException(
          'No tienes permiso para esta operación.',
          status: 403,
        );
      }
      if (response.statusCode == 404) {
        throw const ApiException(
          'No encontramos el registro o espacio solicitado.',
          status: 404,
        );
      }
      if (response.statusCode == 400) {
        throw const ApiException(
          'Revisa los datos y el formato de los campos.',
          status: 400,
        );
      }
      if (response.statusCode == 409) {
        throw const ApiException(
          'El registro cambió o el intento entra en conflicto. Actualiza la lista antes de continuar.',
          status: 409,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          'No pudimos completar la operación. Intenta nuevamente.',
          status: response.statusCode,
        );
      }
      final data = jsonDecode(response.body);
      if (read) snapshot?.keep(path, data);
      return data;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        method.toUpperCase() == 'GET'
            ? 'No pudimos conectar con el servidor. Revisa tu conexión e inténtalo nuevamente.'
            : 'No pudimos confirmar la operación. Revisa la lista antes de intentar guardar nuevamente.',
      );
    } catch (_) {
      throw ApiException(
        method.toUpperCase() == 'GET'
            ? 'No pudimos conectar con el servidor. Revisa tu conexión e inténtalo nuevamente.'
            : 'No pudimos confirmar la operación. Revisa la lista antes de intentar guardar nuevamente.',
      );
    } finally {
      if (read) _releaseRead();
    }
  }

  void dispose() {
    _disposed = true;
    _transport.close();
  }
}
