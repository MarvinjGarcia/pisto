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
}

class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this.client);
  final SupabaseClient client;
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
}

class SessionController extends ChangeNotifier {
  SessionController(this.gateway) : userId = gateway.userId {
    _subscription = gateway.changes.listen((id) {
      if (id != userId) {
        userId = id;
        notifyListeners();
      }
    });
  }
  final AuthGateway gateway;
  String? userId;
  late final StreamSubscription<String?> _subscription;
  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
