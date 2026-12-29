import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import 'biometric_lock.dart';
import 'phone_unlock.dart';

/// Uses the system prompt, including the device PIN/pattern as a fallback.
/// This is a local privacy lock; workspace membership remains enforced by the API.
class WorkspaceDeviceAuthentication implements BiometricGateway {
  final _auth = LocalAuthentication();
  @override
  Future<bool> available() => _auth.isDeviceSupported();
  @override
  Future<bool> authenticate() => _auth.authenticate(
    localizedReason: 'Confirma tu identidad para acceder al espacio protegido',
    biometricOnly: false,
  );
}

abstract interface class WorkspaceProtectionPreferences {
  Future<bool> read(String user, String workspace);
  Future<void> write(String user, String workspace, bool protected);
}

class SecureWorkspaceProtectionPreferences
    implements WorkspaceProtectionPreferences {
  const SecureWorkspaceProtectionPreferences();
  static const _storage = FlutterSecureStorage();
  String _key(String user, String workspace) =>
      'pisto.workspaceProtection.${jsonEncode([user, workspace])}';
  @override
  Future<bool> read(String user, String workspace) async {
    final value = await _storage.read(key: _key(user, workspace));
    if (value != null && value != 'true' && value != 'false') {
      throw StateError('Invalid workspace protection preference');
    }
    return value == 'true';
  }

  @override
  Future<void> write(String user, String workspace, bool protected) =>
      _storage.write(key: _key(user, workspace), value: '$protected');
}

class WorkspaceProtection extends ChangeNotifier {
  WorkspaceProtection({
    required this.gateway,
    required this.preferences,
    this.biometricLock,
    this.backgroundGracePeriod = backgroundUnlockGracePeriod,
    this.now = DateTime.now,
  }) {
    biometricLock?.addListener(_reuseAppUnlock);
  }
  final BiometricGateway gateway;

  /// How long a trip to another app keeps the space open. With the app lock on,
  /// the time chosen for it rules here too.
  final Duration backgroundGracePeriod;
  Duration get _grace => (biometricLock?.enabled ?? false)
      ? biometricLock!.grace
      : backgroundGracePeriod;
  final DateTime Function() now;
  DateTime? _backgroundedAt;
  int? _restorableEpoch;
  final WorkspaceProtectionPreferences preferences;
  final BiometricLock? biometricLock;

  void _reuseAppUnlock() {
    if (_disposed ||
        !ready ||
        busy ||
        !_foreground ||
        active == null ||
        _unlocked ||
        !isProtected(active!)) {
      return;
    }
    if (biometricLock?.consumeWorkspaceUnlock(user) ?? false) {
      _unlocked = true;
      message = null;
      _notify();
    }
  }

  String? user, active, message;
  Map<String, String> spaces = {};
  final Map<String, bool> _protected = {};
  bool ready = false, busy = false, _unlocked = false, _disposed = false;
  bool transitioning = false;
  int _epoch = 0;
  bool _foreground = true;

  // The shell owns switching (including privacy preferences and tab reset).
  Future<void> Function(String)? onSelect;
  bool Function()? canSelect;
  bool isProtected(String workspace) => _protected[workspace] ?? true;
  bool get blocked =>
      transitioning || (active != null && (!ready || !_unlocked));
  bool allows(String workspace) => ready && active == workspace && _unlocked;

  /// A protected space is what is on screen (or it is not known yet).
  bool get showingProtected => active != null && isProtected(active!);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Forget what went wrong last time (a screen that shows it is opening).
  void forgetMessage() => message = null;

  void coverTransition(bool value) {
    transitioning = value;
    _notify();
  }

  void bind(String? id) {
    if (user == id) return;
    _epoch++;
    user = id;
    active = null;
    transitioning = false;
    spaces = {};
    _protected.clear();
    ready = false;
    _unlocked = false;
    message = null;
    _notify();
  }

  Future<void> load(Map<String, String> catalog) async {
    final epoch = _epoch, id = user;
    if (id == null) throw StateError('No signed-in user');
    // Do not discard an existing active grant during a harmless refresh.
    final values = <String, bool>{};
    for (final workspace in catalog.keys) {
      values[workspace] = await preferences.read(id, workspace);
    }
    if (_disposed || epoch != _epoch) return;
    _protected
      ..clear()
      ..addAll(values);
    spaces = Map.of(catalog);
    ready = true;
    _notify();
  }

  /// Only a new app biometric unlock can grant access to a protected restore.
  void restore(String workspace) {
    _epoch++;
    active = workspace;
    _unlocked = ready && !isProtected(workspace);
    if (ready && !_unlocked && _foreground) {
      _unlocked = biometricLock?.consumeWorkspaceUnlock(user) ?? false;
    }
    message = null;
    _notify();
  }

  void lock() {
    biometricLock?.discardWorkspaceUnlock();
    final firstBackground = _foreground;
    // Android reports hidden and then paused: the second call has nothing new
    // to revoke and must not invalidate the grace captured by the first.
    if (!firstBackground && !_unlocked) return;
    _foreground = false;
    if (firstBackground) {
      _backgroundedAt = now();
      _restorableEpoch = null;
    }
    // A device-credential prompt can itself background the activity. During
    // that prompt there is no new grant to revoke; local_auth handles cancel.
    if (active == null || !isProtected(active!)) return;
    final wasOpen = _unlocked && !busy && !transitioning;
    if (!busy) _epoch++;
    _unlocked = false;
    // Only an open space restores, and only if nothing changed meanwhile
    // (account, selection or protection settings all bump the epoch).
    if (firstBackground && wasOpen) _restorableEpoch = _epoch;
    _notify();
  }

  void resume() {
    if (_foreground) return;
    _foreground = true;
    final since = _backgroundedAt, epoch = _restorableEpoch;
    _backgroundedAt = null;
    _restorableEpoch = null;
    if (since == null || epoch == null || epoch != _epoch) return;
    final elapsed = now().difference(since);
    if (elapsed < Duration.zero || elapsed >= _grace) return;
    if (_disposed || busy || active == null || !ready) return;
    _unlocked = true;
    message = null;
    _notify();
  }

  Future<bool> _verify(int epoch) async {
    if (!await gateway.available()) {
      if (epoch == _epoch) {
        message =
            'Este teléfono no tiene ${PhoneUnlock.neither}. Actívalo en sus '
            'ajustes y vuelve aquí.';
      }
      return false;
    }
    if (_disposed || epoch != _epoch || !_foreground) return false;
    final accepted = await gateway.authenticate();
    if (_disposed || epoch != _epoch || !_foreground) return false;
    if (!accepted) message = 'No se confirmó tu identidad. Puedes reintentar.';
    return accepted;
  }

  Future<bool> enter(String workspace) async {
    if (!ready ||
        busy ||
        !_foreground ||
        user == null ||
        !spaces.containsKey(workspace)) {
      return false;
    }
    if (allows(workspace)) return true;
    busy = true;
    message = null;
    final epoch = _epoch;
    _notify();
    try {
      if (isProtected(workspace) &&
          !(biometricLock?.consumeWorkspaceUnlock(user) ?? false) &&
          !await _verify(epoch)) {
        return false;
      }
      if (_disposed || epoch != _epoch || !_foreground) return false;
      active = workspace;
      _unlocked = true;
      _notify();
      return true;
    } catch (_) {
      if (epoch == _epoch) {
        message =
            'No pudimos verificar tu identidad. El espacio sigue bloqueado.';
      }
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> setProtected(String workspace, bool value) async {
    if (!ready ||
        busy ||
        !_foreground ||
        user == null ||
        !spaces.containsKey(workspace)) {
      return;
    }
    if (isProtected(workspace) == value) return;
    busy = true;
    message = null;
    final epoch = _epoch, id = user!;
    _notify();
    try {
      // Both enabling and disabling require a fresh system authentication.
      if (!await _verify(epoch)) return;
      await preferences.write(id, workspace, value);
      if (_disposed || epoch != _epoch) return;
      _epoch++;
      _protected[workspace] = value;
      if (active == workspace) _unlocked = !value || _foreground;
    } catch (_) {
      if (epoch == _epoch) {
        message = 'No pudimos guardar la protección. Inténtalo nuevamente.';
      }
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    biometricLock?.removeListener(_reuseAppUnlock);
    _disposed = true;
    _epoch++;
    super.dispose();
  }
}
