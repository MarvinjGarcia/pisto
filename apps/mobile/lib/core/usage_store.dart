import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias de uso locales (no son datos financieros): recuerdan la última
/// cuenta usada por espacio para proponerla al registrar un movimiento.
abstract interface class UsageStore {
  Future<String?> lastAccount(String workspaceId);
  Future<void> saveLastAccount(String workspaceId, String accountId);
}

class MemoryUsageStore implements UsageStore {
  final _accounts = <String, String>{};
  @override
  Future<String?> lastAccount(String workspaceId) async =>
      _accounts[workspaceId];
  @override
  Future<void> saveLastAccount(String workspaceId, String accountId) async {
    _accounts[workspaceId] = accountId;
  }
}

class PrefsUsageStore implements UsageStore {
  late final _preferences = SharedPreferencesAsync();
  String _key(String workspaceId) => 'pisto.lastAccount.$workspaceId';
  @override
  Future<String?> lastAccount(String workspaceId) async {
    try {
      return await _preferences.getString(_key(workspaceId));
    } catch (_) {
      return null; // Sin preferencia se propone la primera cuenta activa.
    }
  }

  @override
  Future<void> saveLastAccount(String workspaceId, String accountId) async {
    try {
      await _preferences.setString(_key(workspaceId), accountId);
    } catch (_) {
      /* Recordar la cuenta es una comodidad: nunca bloquea el guardado. */
    }
  }
}
