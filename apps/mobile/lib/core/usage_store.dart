import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias de uso locales (no son datos financieros): recuerdan la última
/// cuenta usada por espacio para proponerla al registrar un movimiento y qué
/// importes prefiere ocultar la persona (ver `core/privacy.dart`).
abstract interface class UsageStore {
  Future<String?> lastAccount(String workspaceId);
  Future<void> saveLastAccount(String workspaceId, String accountId);

  /// La cuenta que va delante en la billetera al abrir la app: la última que se
  /// trajo al frente o con la que se registró algo, lo que haya pasado después.
  Future<String?> frontAccount(String workspaceId);
  Future<void> saveFrontAccount(String workspaceId, String accountId);

  /// Ocultar saldos y totales. [scope] identifica usuario y espacio; null solo
  /// se conserva para migrar la preferencia global de versiones anteriores.
  Future<bool> hideBalances({String? scope});
  Future<void> saveHideBalances(bool hidden, {String? scope});

  /// Ocultar los importes de cada movimiento.
  Future<bool> hideAmounts({String? scope});
  Future<void> saveHideAmounts(bool hidden, {String? scope});

  /// Cuántas veces se le mostró a la persona que las cuentas de Movimientos se
  /// deslizan. Es del dispositivo, no del espacio: el gesto es el mismo en todos.
  Future<int> walletHints();
  Future<void> saveWalletHints(int count);
}

class MemoryUsageStore implements UsageStore {
  final _accounts = <String, String>{}, _fronts = <String, String>{};
  bool _hidden = false, _hiddenAmounts = false;
  int _walletHints = 0;
  String? _legacyScope;
  final _totals = <String, bool>{}, _amounts = <String, bool>{};
  @override
  Future<bool> hideBalances({String? scope}) async => scope == null
      ? _hidden
      : _totals[scope] ?? ((_legacyScope ??= scope) == scope && _hidden);
  @override
  Future<void> saveHideBalances(bool hidden, {String? scope}) async {
    if (scope == null) {
      _hidden = hidden;
    } else {
      _legacyScope ??= scope;
      _totals[scope] = hidden;
    }
  }

  @override
  Future<bool> hideAmounts({String? scope}) async => scope == null
      ? _hiddenAmounts
      : _amounts[scope] ??
            ((_legacyScope ??= scope) == scope && _hiddenAmounts);
  @override
  Future<void> saveHideAmounts(bool hidden, {String? scope}) async {
    if (scope == null) {
      _hiddenAmounts = hidden;
    } else {
      _legacyScope ??= scope;
      _amounts[scope] = hidden;
    }
  }

  @override
  Future<int> walletHints() async => _walletHints;
  @override
  Future<void> saveWalletHints(int count) async => _walletHints = count;

  @override
  Future<String?> lastAccount(String workspaceId) async =>
      _accounts[workspaceId];
  @override
  Future<void> saveLastAccount(String workspaceId, String accountId) async {
    _accounts[workspaceId] = accountId;
    _fronts[workspaceId] = accountId;
  }

  @override
  Future<String?> frontAccount(String workspaceId) async =>
      _fronts[workspaceId];
  @override
  Future<void> saveFrontAccount(String workspaceId, String accountId) async {
    _fronts[workspaceId] = accountId;
  }
}

class PrefsUsageStore implements UsageStore {
  late final _preferences = SharedPreferencesAsync();
  String _key(String workspaceId) => 'pisto.lastAccount.$workspaceId';
  String _frontKey(String workspaceId) => 'pisto.frontAccount.$workspaceId';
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
    await saveFrontAccount(workspaceId, accountId);
  }

  @override
  Future<String?> frontAccount(String workspaceId) async {
    try {
      // Quien ya usaba la app no tiene esta todavía: vale la última con la que
      // registró.
      return await _preferences.getString(_frontKey(workspaceId)) ??
          await _preferences.getString(_key(workspaceId));
    } catch (_) {
      return null; // Va delante la de más saldo.
    }
  }

  @override
  Future<void> saveFrontAccount(String workspaceId, String accountId) async {
    try {
      await _preferences.setString(_frontKey(workspaceId), accountId);
    } catch (_) {
      /* Es una comodidad: la billetera funciona igual. */
    }
  }

  static const _hiddenKey = 'pisto.hideBalances';
  static const _legacyScopeKey = 'pisto.privacy.legacyScope';

  Future<bool> _readPrivacy(String key, String? scope) async {
    if (scope == null) return await _preferences.getBool(key) ?? false;
    final scoped = await _preferences.getBool('$key.$scope');
    if (scoped != null) return scoped;
    // Preserve the old global choice only for the first space opened after
    // upgrading. Other spaces start with independent, visible balances.
    var legacyScope = await _preferences.getString(_legacyScopeKey);
    if (legacyScope == null) {
      legacyScope = scope;
      await _preferences.setString(_legacyScopeKey, scope);
    }
    final value = legacyScope == scope
        ? await _preferences.getBool(key) ?? false
        : false;
    await _preferences.setBool('$key.$scope', value);
    return value;
  }

  Future<void> _writePrivacy(String key, bool hidden, String? scope) async {
    await _preferences.setBool(scope == null ? key : '$key.$scope', hidden);
  }

  @override
  Future<bool> hideBalances({String? scope}) async {
    try {
      return await _readPrivacy(_hiddenKey, scope);
    } catch (_) {
      return scope != null; // Ante un fallo de lectura, no revelar el espacio.
    }
  }

  @override
  Future<void> saveHideBalances(bool hidden, {String? scope}) async {
    try {
      await _writePrivacy(_hiddenKey, hidden, scope);
    } catch (_) {
      /* Es una comodidad: nunca bloquea nada. */
    }
  }

  static const _walletHintsKey = 'pisto.walletHints';
  @override
  Future<int> walletHints() async {
    try {
      return await _preferences.getInt(_walletHintsKey) ?? 0;
    } catch (_) {
      // Sin poder leerlo, mejor no insistir con la pista que repetirla siempre.
      return 1 << 30;
    }
  }

  @override
  Future<void> saveWalletHints(int count) async {
    try {
      await _preferences.setInt(_walletHintsKey, count);
    } catch (_) {
      /* Es una comodidad: nunca bloquea nada. */
    }
  }

  static const _amountsKey = 'pisto.hideAmounts';
  @override
  Future<bool> hideAmounts({String? scope}) async {
    try {
      return await _readPrivacy(_amountsKey, scope);
    } catch (_) {
      return scope != null; // Ante un fallo de lectura, no revelar el espacio.
    }
  }

  @override
  Future<void> saveHideAmounts(bool hidden, {String? scope}) async {
    try {
      await _writePrivacy(_amountsKey, hidden, scope);
    } catch (_) {
      /* Es una comodidad: nunca bloquea nada. */
    }
  }
}
