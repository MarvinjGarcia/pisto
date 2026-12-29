import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class AuthGateway {
  String? get userId;
  String? get email;
  Stream<String?> get changes;
  Future<String> accessToken();
  Future<void> signIn(String email, String password);
  Future<bool> signUp(String email, String password);
  Future<void> signOut();

  /// Cierra la sesión en todos los demás teléfonos y navegadores; aquí sigue.
  Future<void> signOutOthers();

  /// Envía el correo con el enlace para crear una contraseña nueva. Por
  /// privacidad no revela si el correo existe: la respuesta es la misma.
  Future<void> sendPasswordReset(String email);

  /// Avisa cada vez que se abre un enlace de restablecimiento: la sesión ya
  /// está iniciada y solo falta que la persona elija su contraseña nueva.
  Stream<void> get recoveries;
  Future<void> updatePassword(String password);
}

/// Por qué no se pudo cambiar la contraseña con la sesión abierta.
String passwordFailure(Object error) =>
    switch (error is AuthException ? error.code : null) {
      'invalid_credentials' => 'La contraseña actual no es esa.',
      'same_password' => 'Elige una distinta de la actual.',
      'weak_password' => 'Esa contraseña es fácil de adivinar. Usa una más larga o con números y símbolos.',
      'over_request_rate_limit' =>
        'Demasiados intentos seguidos. Espera unos minutos.',
      _ => 'No pudimos cambiar la contraseña. Revisa tu conexión e inténtalo de nuevo.',
    };

class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this.client, {this.redirectTo});
  final SupabaseClient client;

  /// A dónde vuelve el enlace del correo (un enlace profundo de la app).
  final String? redirectTo;
  @override
  String? get userId => client.auth.currentUser?.id;
  @override
  String? get email => client.auth.currentUser?.email;
  @override
  Stream<String?> get changes =>
      client.auth.onAuthStateChange.map((event) => event.session?.user.id);
  @override
  Future<String> accessToken() async {
    var session = client.auth.currentSession;
    if (session == null) throw Exception('Inicia sesión para continuar.');
    if (session.isExpired) {
      session = (await client.auth.refreshSession()).session;
    }
    if (session == null) {
      throw Exception('Tu sesión caducó. Vuelve a ingresar.');
    }
    return session.accessToken;
  }

  @override
  Future<void> signIn(String email, String password) async {
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  @override
  Future<bool> signUp(String email, String password) async {
    final result = await client.auth.signUp(
      email: email.trim(),
      password: password,
    );
    return result.session != null;
  }

  @override
  Future<void> signOut() => client.auth.signOut(scope: SignOutScope.local);
  @override
  Future<void> signOutOthers() async {
    // Con el permiso de aquí caducado, Supabase no cierra nada y la librería se lo
    // calla: se renueva antes.
    await accessToken();
    await client.auth.signOut(scope: SignOutScope.others);
  }

  @override
  Future<void> sendPasswordReset(String email) =>
      client.auth.resetPasswordForEmail(email.trim(), redirectTo: redirectTo);
  @override
  Stream<void> get recoveries => client.auth.onAuthStateChange
      .where((event) => event.event == AuthChangeEvent.passwordRecovery)
      .map((_) {});
  @override
  Future<void> updatePassword(String password) async {
    await client.auth.updateUser(UserAttributes(password: password));
  }
}

class SessionController extends ChangeNotifier {
  SessionController(this.gateway) : userId = gateway.userId {
    _subscription = gateway.changes.listen((id) {
      if (id != userId) {
        userId = id;
        // Cerrar sesión cancela cualquier restablecimiento a medias.
        if (id == null) recovering = false;
        notifyListeners();
      }
    });
    _recoveries = gateway.recoveries.listen((_) {
      recovering = true;
      notifyListeners();
    });
  }
  final AuthGateway gateway;
  String? userId;

  /// Se abrió un enlace de restablecimiento y falta elegir la contraseña nueva.
  bool recovering = false;
  late final StreamSubscription<String?> _subscription;
  late final StreamSubscription<void> _recoveries;

  void finishRecovery() {
    if (!recovering) return;
    recovering = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    _recoveries.cancel();
    super.dispose();
  }
}
