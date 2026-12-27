import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AppConfig {
  static String supabaseUrl = const String.fromEnvironment('SUPABASE_URL');
  static String supabaseKey = const String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static String apiUrl = const String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000/api/v1',
  );

  /// Enlace profundo al que vuelve el correo de restablecimiento de contraseña.
  /// Debe estar en la lista de URL de redirección de Supabase.
  static const authRedirectUrl = String.fromEnvironment(
    'AUTH_REDIRECT_URL',
    defaultValue: 'pisto://auth-callback',
  );
  static bool get configured =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  // Default IDE launches may omit dart-defines. Only debug builds may fall
  // back to this generated public allowlist; never bundle the full .env.
  static Future<void> load() async {
    if (!kDebugMode) return;
    if (!configured) await _loadGenerated();
    apiUrl = _reachableFromDevice(apiUrl);
  }

  /// `10.0.2.2` es el equipo de desarrollo solo dentro del emulador Android. El
  /// simulador de iOS comparte la red del Mac y lo alcanza por `127.0.0.1`: así
  /// el mismo `.env` sirve para los dos.
  static String _reachableFromDevice(String url) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return url;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host != '10.0.2.2') return url;
    return uri.replace(host: '127.0.0.1').toString();
  }

  static Future<void> _loadGenerated() async {
    try {
      final values = jsonDecode(
        await rootBundle.loadString('dart-defines.local.json'),
      ) as Map<String, dynamic>;
      if (supabaseUrl.isEmpty) {
        supabaseUrl = values['SUPABASE_URL'] as String? ?? '';
      }
      if (supabaseKey.isEmpty) {
        supabaseKey = values['SUPABASE_PUBLISHABLE_KEY'] as String? ?? '';
      }
      if (!const bool.hasEnvironment('API_BASE_URL')) {
        apiUrl = values['API_BASE_URL'] as String? ?? apiUrl;
      }
    } catch (_) {
      // Keep startup errors generic: never expose configuration values.
    }
  }
}
