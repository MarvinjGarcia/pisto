import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/session_controller.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({required this.baseUrl, required this.auth, http.Client? transport})
    : _transport = transport ?? http.Client();
  final String baseUrl;
  final AuthGateway auth;
  final http.Client _transport;
  Future<Object?> get(String path) => request('GET', path);
  Future<Object?> request(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    try {
      final token = await auth.accessToken();
      final request = http.Request(
        method,
        Uri.parse('${baseUrl.replaceFirst(RegExp(r'/$'), '')}$path'),
      );
      request.headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      });
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await (() async => http.Response.fromStream(
        await _transport.send(request),
      ))().timeout(const Duration(seconds: 20));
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
      return jsonDecode(response.body);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('La API tardó demasiado en responder.');
    } catch (_) {
      throw const ApiException(
        'No pudimos conectar. Revisa tu conexión y que el backend esté encendido.',
      );
    }
  }

  void dispose() => _transport.close();
}
