import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cómo se llama lo que pide este teléfono para confirmar quién eres. En Android,
/// la huella o el PIN; en iPhone, Face ID (o Touch ID, en los que tienen botón) o
/// el código.
abstract final class PhoneUnlock {
  static bool _touchId = false;

  /// Si este iPhone tiene Touch ID. Sin saberlo se dice Face ID, que es lo que
  /// llevan los modelos de ahora.
  static Future<void> load() async {
    if (!_apple) return;
    try {
      final found = await LocalAuthentication().getAvailableBiometrics();
      _touchId = found.contains(BiometricType.fingerprint);
    } catch (_) {
      /* Solo cambia una palabra. */
    }
  }

  @visibleForTesting
  static set touchId(bool value) => _touchId = value;

  static bool get _apple => defaultTargetPlatform == TargetPlatform.iOS;

  /// «tu huella», «Face ID».
  static String get biometric => !_apple
      ? 'tu huella'
      : _touchId
      ? 'Touch ID'
      : 'Face ID';

  static String get _code =>
      _apple ? 'el código del teléfono' : 'el PIN del teléfono';

  /// «tu huella o el PIN del teléfono».
  static String get either => '$biometric o $_code';

  /// Lo que hay que activar en los ajustes: «huella ni bloqueo de pantalla».
  static String get neither =>
      _apple ? '$biometric ni código' : 'huella ni bloqueo de pantalla';

  /// El botón: «Bloquear con huella o PIN», «Bloquear con Face ID».
  static String get lockAction =>
      _apple ? 'Bloquear con $biometric' : 'Bloquear con huella o PIN';

  static IconData get icon => _apple && !_touchId
      ? LucideIcons.scanFace
      : LucideIcons.fingerprintPattern;
}
