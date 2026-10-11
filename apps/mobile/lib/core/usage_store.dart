import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias de uso locales (no son datos financieros): recuerdan la última
/// cuenta usada por espacio para proponerla al registrar un movimiento y qué
/// importes prefiere ocultar la persona (ver `core/privacy.dart`).
abstract interface class UsageStore {
  Future<String?> lastAccount(String workspaceId);
  Future<void> saveLastAccount(String workspaceId, String accountId);

  /// Ocultar saldos y totales.
  Future<bool> hideBalances();
  Future<void> saveHideBalances(bool hidden);

  /// Ocultar los importes de cada movimiento.
  Future<bool> hideAmounts();
  Future<void> saveHideAmounts(bool hidden);
}

class MemoryUsageStore implements UsageStore {
  final _accounts = <String, String>{};
  bool _hidden = false, _hiddenAmounts = false;
  @override
  Future<bool> hideBalances() async => _hidden;
  @override
  Future<void> saveHideBalances(bool hidden) async => _hidden = hidden;
  @override
  Future<bool> hideAmounts() async => _hiddenAmounts;
  @override
  Future<void> saveHideAmounts(bool hidden) async => _hiddenAmounts = hidden;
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

  static const _hiddenKey = 'pisto.hideBalances';
  @override
  Future<bool> hideBalances() async {
    try {
      return await _preferences.getBool(_hiddenKey) ?? false;
    } catch (_) {
      return false; // Sin preferencia, los importes se muestran.
    }
  }

  @override
  Future<void> saveHideBalances(bool hidden) async {
    try {
      await _preferences.setBool(_hiddenKey, hidden);
    } catch (_) {
      /* Es una comodidad: nunca bloquea nada. */
    }
  }

  static const _amountsKey = 'pisto.hideAmounts';
  @override
  Future<bool> hideAmounts() async {
    try {
      return await _preferences.getBool(_amountsKey) ?? false;
    } catch (_) {
      return false; // Sin preferencia, los importes se muestran.
    }
  }

  @override
  Future<void> saveHideAmounts(bool hidden) async {
    try {
      await _preferences.setBool(_amountsKey, hidden);
    } catch (_) {
      /* Es una comodidad: nunca bloquea nada. */
    }
  }
}
