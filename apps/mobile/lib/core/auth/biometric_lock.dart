import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// How long a trip to another app keeps Pisto (and an open protected space)
/// unlocked, unless the person chose another time in Seguridad. What the
/// recent-apps view shows is covered apart, by the system (`RecentsCover`).
const backgroundUnlockGracePeriod = Duration(minutes: 5);

/// The times offered in Seguridad, in minutes. 0: as soon as you leave.
const unlockGraceMinutes = [0, 1, 5, 15];

/// Why the last verification did not go through. Each screen says it in its own
/// words: the lock screen can offer to sign in again; Seguridad cannot.
enum LockIssue {
  /// The phone has no fingerprint, face or screen lock.
  unavailable,

  /// The system said it is not you.
  rejected,

  /// Too many failed attempts: the system asks to wait.
  tooMany,

  /// Anything else that failed.
  failed,

  /// The saved setting could not be read.
  unreadable,
}

abstract interface class BiometricGateway {
  Future<bool> available();
  Future<bool> authenticate();
}

/// The system prompt: fingerprint or face, or else the phone's own PIN, pattern
/// or password. Same as protected spaces.
class DeviceBiometrics implements BiometricGateway {
  final _auth = LocalAuthentication();
  @override
  Future<bool> available() => _auth.isDeviceSupported();
  @override
  Future<bool> authenticate() => _auth.authenticate(
    localizedReason: 'Confirma tu identidad para desbloquear Pisto',
    biometricOnly: false,
  );
}

abstract interface class BiometricPreferences {
  Future<bool> read(String user);
  Future<void> write(String user, bool value);

  /// Minutes away before asking again; null if it was never chosen.
  Future<int?> readGrace(String user);
  Future<void> writeGrace(String user, int minutes);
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

  String _graceKey(String user) => 'pisto.biometric.grace.$user';
  @override
  Future<int?> readGrace(String user) async =>
      int.tryParse(await _storage.read(key: _graceKey(user)) ?? '');
  @override
  Future<void> writeGrace(String user, int minutes) =>
      _storage.write(key: _graceKey(user), value: '$minutes');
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
  LockIssue? issue;

  /// How long you can be away before it asks again.
  Duration grace = backgroundUnlockGracePeriod;

  /// The prompt is due: it opens by itself once per lock, never again after a
  /// «no» (then there is the button).
  bool _promptDue = false;

  /// The app left the foreground and has not come back yet.
  bool _away = false;

  /// Verified while away: on Android 10 and earlier the PIN is another screen,
  /// so the answer arrives before the app is back in front.
  DateTime? _grantedAwayAt;
  int _epoch = 0;
  bool _disposed = false;
  bool _wasUnlockedBeforeBackground = false;
  bool get blocked => user != null && (!ready || (enabled && !unlocked));

  /// Whether to open the system prompt now without a tap. Answers yes once.
  bool takePrompt() {
    if (!_promptDue || !blocked || !ready || busy || _away) return false;
    _promptDue = false;
    return true;
  }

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
    issue = null;
    grace = backgroundUnlockGracePeriod;
    _promptDue = !authenticated;
    _grantedAwayAt = null;
    _notify();
    if (id == null) return;
    try {
      final value = await preferences.read(id);
      final minutes = await _readGrace(id);
      if (_disposed || epoch != _epoch) return;
      enabled = value;
      grace = minutes;
      ready = true;
    } catch (_) {
      if (_disposed || epoch != _epoch) return;
      // Fail closed when the saved security preference cannot be read.
      issue = LockIssue.unreadable;
    }
    _notify();
  }

  /// The time chosen, if it is one of those offered.
  Future<Duration> _readGrace(String id) async {
    try {
      final minutes = await preferences.readGrace(id);
      if (unlockGraceMinutes.contains(minutes)) {
        return Duration(minutes: minutes!);
      }
    } catch (_) {
      /* The lock works the same with the usual time. */
    }
    return backgroundUnlockGracePeriod;
  }

  Future<void> setGrace(Duration value) async {
    final id = user;
    if (id == null || !ready || value == grace) return;
    final before = grace;
    grace = value;
    _notify();
    try {
      await preferences.writeGrace(id, value.inMinutes);
    } catch (_) {
      if (_disposed || user != id) return;
      grace = before;
      issue = LockIssue.failed;
      _notify();
    }
  }

  /// Forget what went wrong last time (a screen that shows it is opening).
  /// Silent on purpose: it can be called while building.
  void forgetIssue() {
    if (issue != LockIssue.unreadable) issue = null;
  }

  void lock({bool rememberBackgroundSession = false}) {
    discardWorkspaceUnlock();
    if (rememberBackgroundSession) {
      _away = true;
      _grantedAwayAt = null;
      if (busy && ready) {
        // The system prompt may be what sent the app back (the PIN screen). It
        // decides: accepted opens on return, anything else stays locked.
        _wasUnlockedBeforeBackground = false;
        if (enabled && unlocked) {
          unlocked = false;
          _promptDue = true;
          _notify();
        }
        return;
      }
    }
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
    // Coming back is opening Pisto again: the prompt opens by itself again.
    _promptDue = true;
    unlocked = false;
    _notify();
  }

  /// Restores the already verified in-memory session when the user returns
  /// promptly. A cold start can never reach this path because this flag is not
  /// persisted.
  void resumeAfterBackground(Duration elapsed, Duration gracePeriod) {
    _away = false;
    final granted = _grantedAwayAt;
    _grantedAwayAt = null;
    if (granted != null && user != null && ready && enabled && !unlocked) {
      final age = now().difference(granted);
      if (age >= Duration.zero && age < const Duration(seconds: 30)) {
        unlocked = true;
        issue = null;
        _notify();
        return;
      }
    }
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
    _promptDue = false;
    unlocked = true;
    issue = null;
    _notify();
  }

  Future<void> unlock() => _authenticate(null);

  /// Call only after successful sign-out: no retained session can be exposed.
  Future<void> resetAfterSignOut(String id) => preferences.write(id, false);
  Future<void> setEnabled(bool value) => _authenticate(value);
  Future<void> _authenticate(bool? value) async {
    if (busy || !ready || user == null) return;
    busy = true;
    issue = null;
    _promptDue = false;
    final epoch = _epoch;
    final id = user!;
    _notify();
    try {
      if (!await gateway.available()) {
        if (epoch == _epoch) issue = LockIssue.unavailable;
        return;
      }
      final accepted = await gateway.authenticate();
      if (_disposed || epoch != _epoch) return;
      if (!accepted) {
        issue = LockIssue.rejected;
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
      if (_away && enabled) {
        _grantedAwayAt = now();
        return;
      }
      unlocked = true;
      if (value == null) _workspaceUnlockAt = now();
    } on LocalAuthException catch (error) {
      if (epoch != _epoch) return;
      switch (error.code) {
        // Closing the prompt is an answer, not a failure: nothing to explain.
        case LocalAuthExceptionCode.userCanceled ||
            LocalAuthExceptionCode.timeout:
          break;
        // A call or the power button closed it: it is asked again on return.
        // Only on return: here it could close and open without end.
        case LocalAuthExceptionCode.systemCanceled:
          _promptDue = _away && value == null;
        case LocalAuthExceptionCode.temporaryLockout ||
            LocalAuthExceptionCode.biometricLockout:
          issue = LockIssue.tooMany;
        case LocalAuthExceptionCode.noCredentialsSet ||
            LocalAuthExceptionCode.noBiometricsEnrolled ||
            LocalAuthExceptionCode.noBiometricHardware:
          issue = LockIssue.unavailable;
        default:
          issue = LockIssue.failed;
      }
    } catch (_) {
      if (epoch == _epoch) issue = LockIssue.failed;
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
