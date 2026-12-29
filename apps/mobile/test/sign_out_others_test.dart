import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Un permiso de mentira que caduca en [expires].
String _token(String name, DateTime expires) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final seconds = expires.millisecondsSinceEpoch ~/ 1000;
  return '${part({'alg': 'HS256'})}.${part({'exp': seconds, 'n': name})}.x';
}

Map<String, Object?> _session(String name, DateTime expires) => {
  'access_token': _token(name, expires),
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': expires.millisecondsSinceEpoch ~/ 1000,
  'refresh_token': 'refresh-$name',
  'user': {
    'id': 'user',
    'aud': 'authenticated',
    'app_metadata': <String, Object?>{},
    'user_metadata': <String, Object?>{},
    'created_at': '2026-01-01T00:00:00Z',
  },
};

void main() {
  final later = DateTime.now().add(const Duration(hours: 1));
  for (final (name, expires) in [
    ('a live permission', later),
    ('an expired one', DateTime.now().subtract(const Duration(hours: 1))),
  ]) {
    test('the others are closed and this one stays, with $name', () async {
      final calls = <http.Request>[];
      final client = SupabaseClient(
        'https://pisto.example.invalid',
        'key',
        authOptions: const AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: AuthFlowType.implicit,
        ),
        httpClient: MockClient((request) async {
          calls.add(request);
          return request.url.path.endsWith('/token')
              ? http.Response(
                  jsonEncode(_session('new', later)),
                  200,
                  headers: {'content-type': 'application/json'},
                )
              : http.Response('', 204);
        }),
      );
      addTearDown(client.dispose);
      await client.auth.setInitialSession(jsonEncode(_session('old', expires)));
      final gateway = SupabaseAuthGateway(client);
      await gateway.signOutOthers();
      final logout = calls.singleWhere((c) => c.url.path.endsWith('/logout'));
      expect(logout.url.queryParameters['scope'], 'others');
      // Siempre con un permiso vigente: con uno caducado no se cierra nada.
      expect(
        logout.headers['Authorization'],
        'Bearer ${_token(expires == later ? 'old' : 'new', later)}',
      );
      expect(gateway.userId, 'user');
    });
  }
}
