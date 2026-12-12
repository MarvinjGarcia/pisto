import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// How long a trip to another app keeps Pisto (and an open protected space)
/// unlocked. Content is still covered at once in the recent-apps view.
const backgroundUnlockGracePeriod = Duration(minutes: 5);

abstract interface class BiometricGateway {
  Future<bool> available();
  Future<bool> authenticate();
}

class DeviceBiometrics implements BiometricGateway {
  final _auth = LocalAuthentication();
  @override
  Future<bool> available() async =>
      await _auth.canCheckBiometrics &&
      (await _auth.getAvailableBiometrics()).isNotEmpty;
  @override
  Future<bool> authenticate() => _auth.authenticate(
    localizedReason: 'Confirma tu identidad para desbloquear Pisto',
    biometricOnly: true,
  );
}

abstract interface class BiometricPreferences {
  Future<bool> read(String user);
  Future<void> write(String user, bool value);
}

class SecureBiometricPreferences implements BiometricPreferences {
  const SecureBiometricPreferences();
  static const _storage = FlutterSecureStorage();
  String _key(String user) => 'pisto.biometric.$user';
  @override
  Future<bool> read(String user) async =>
      await _storage.read(key: _key(user)) == 'true';
  @override
  Future<void> write(String user, bool value) =>
      _storage.write(key: _key(user), value: '$value');
}

/// Local UI lock, not a replacement for Supabase authentication. Tokens remain
/// in the existing secure session storage, never in biometric preferences.
class BiometricLock extends ChangeNotifier {
  BiometricLock({
    required this.gateway,
    required this.preferences,
    this.now = DateTime.now,
  });
  final BiometricGateway gateway;
  final BiometricPreferences preferences;
  final DateTime Function() now;
  DateTime? _workspaceUnlockAt;

  /// One protected entry may reuse the app unlock, never a settings check.
  bool consumeWorkspaceUnlock(String? id) {
    final verifiedAt = _workspaceUnlockAt;
    if (id == null || id != user || !unlocked || busy || verifiedAt == null) {
      return false;
    }
    _workspaceUnlockAt = null;
    final age = now().difference(verifiedAt);
    return age >= Duration.zero && age < const Duration(seconds: 30);
  }

  void discardWorkspaceUnlock() => _workspaceUnlockAt = null;
  String? user;
  bool ready = false, enabled = false, unlocked = false, busy = false;
  String? message;
  int _epoch = 0;
  bool _disposed = false;
  bool _wasUnlockedBeforeBackground = false;
  bool get blocked => user != null && (!ready || (enabled && !unlocked));
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> bind(String? id, {bool authenticated = false}) async {
    final epoch = ++_epoch;
    discardWorkspaceUnlock();
    _wasUnlockedBeforeBackground = false;
    user = id;
    ready = id == null;
    enabled = false;
    // Only a completed credential login may bypass the restored-session gate.
    unlocked = authenticated;
    message = null;
    _notify();
    if (id == null) return;
    try {
      final value = await preferences.read(id);
      if (_disposed || epoch != _epoch) return;
      enabled = value;
      ready = true;
    } catch (_) {
      // Fail closed when the saved security preference cannot be read.
      message = 'No pudimos leer la configuración de seguridad. Vuelve a iniciar sesión.';
    }
    _notify();
  }

  void lock({bool rememberBackgroundSession = false}) {
    discardWorkspaceUnlock();
    if (rememberBackgroundSession) {
      _wasUnlockedBeforeBackground =
          user != null && ready && enabled && unlocked && !busy;
    } else {
      _wasUnlockedBeforeBackground = false;
    }
    if (user != null && !ready) {
      // Do not discard the pending preference read, but revoke fresh-login
      // access if the app backgrounds before that read completes.
      unlocked = false;
      return;
    }
    if (!enabled && !busy) return;
    _epoch++;
    unlocked = false;
    _notify();
  }

  /// Keeps financial data hidden in Android's recent-apps view, but restores
  /// the already verified in-memory session when the user returns promptly.
  /// A cold start can never reach this path because this flag is not persisted.
  void resumeAfterBackground(Duration elapsed, Duration gracePeriod) {
    final canRestore =
        _wasUnlockedBeforeBackground &&
        elapsed >= Duration.zero &&
        elapsed < gracePeriod &&
        user != null &&
        ready &&
        enabled &&
        !busy;
    _wasUnlockedBeforeBackground = false;
    if (!canRestore) return;
    unlocked = true;
    message = null;
    _notify();
  }

  Future<void> unlock() => _authenticate(null);

  /// Call only after successful sign-out: no retained session can be exposed.
  Future<void> resetAfterSignOut(String id) => preferences.write(id, false);
  Future<void> setEnabled(bool value) => _authenticate(value);
  Future<void> _authenticate(bool? value) async {
    if (busy || !ready || user == null) return;
    busy = true;
    message = null;
    final epoch = _epoch;
    final id = user!;
    _notify();
    try {
      if (!await gateway.available()) {
        message = 'Configura una huella o biometría en tu teléfono. También puedes volver a iniciar sesión.';
        return;
      }
      final accepted = await gateway.authenticate();
      if (_disposed || epoch != _epoch) return;
      if (!accepted) {
        message = 'No se confirmó tu identidad. Puedes reintentar o volver a iniciar sesión.';
        return;
      }
      if (value != null) {
        await preferences.write(id, value);
        if (_disposed || user != id) return;
        enabled = value;
        if (epoch != _epoch) {
          unlocked = false;
          return;
        }
      }
      unlocked = true;
      if (value == null) _workspaceUnlockAt = now();
    } catch (_) {
      if (epoch == _epoch) message = 'No pudimos verificar la biometría. Reintenta o vuelve a iniciar sesión.';
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    super.dispose();
  }
}

class BiometricScope extends InheritedNotifier<BiometricLock> {
  const BiometricScope({
    super.key,
    required BiometricLock controller,
    required super.child,
  }) : super(notifier: controller);
  static BiometricLock? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BiometricScope>()?.notifier;
}
