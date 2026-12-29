import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'biometric_lock.dart';
import 'workspace_protection.dart';

/// Que las apps recientes no enseñen los saldos.
///
/// Lo hace el sistema y no Flutter: cuando la app pasa atrás ya no se pinta
/// ningún cuadro, así que una pantalla puesta entonces llega tarde y la miniatura
/// se queda con lo último que se vio. Se le dice antes si debe taparse
/// (`MainActivity.kt` en Android, `AppDelegate.swift` en iPhone).
///
/// Se tapa siempre con la app bloqueada o con un espacio protegido a la vista; sin
/// ninguno de los dos, si la persona lo eligió en Seguridad. Se guarda en este
/// teléfono.
class RecentsCover extends ChangeNotifier {
  RecentsCover({this.lock, this.protection, MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('pisto/recents') {
    lock?.addListener(_sync);
    protection?.addListener(_sync);
  }
  final BiometricLock? lock;
  final WorkspaceProtection? protection;
  final MethodChannel _channel;
  late final _preferences = SharedPreferencesAsync();
  static const _key = 'pisto.recentsCover';

  bool _chosen = false, _disposed = false, _blocksScreenshots = false;
  bool? _sent;

  /// Elegido a mano en Seguridad.
  bool get chosen => _chosen;

  /// Va con el bloqueo: no se puede quitar mientras esté puesto.
  bool get required =>
      lock != null && lock!.user != null && (lock!.enabled || !lock!.ready);

  bool get covered =>
      _chosen || required || (protection?.showingProtected ?? false);

  /// Antes de Android 13 taparla impide también hacer capturas de pantalla.
  bool get blocksScreenshots => _blocksScreenshots;

  Future<void> load() async {
    try {
      _chosen = await _preferences.getBool(_key) ?? false;
    } catch (_) {
      /* Sin guardar nada, solo se tapa con el bloqueo. */
    }
    await _sync();
  }

  Future<void> choose(bool value) async {
    if (value == _chosen) return;
    _chosen = value;
    notifyListeners();
    await _sync();
    try {
      await _preferences.setBool(_key, value);
    } catch (_) {
      /* Vale hasta cerrar la app. */
    }
  }

  Future<void> _sync() async {
    final value = covered;
    if (_disposed || value == _sent) return;
    _sent = value;
    try {
      final blocks = await _channel.invokeMethod<bool>('cover', value) ?? false;
      if (_disposed || blocks == _blocksScreenshots) return;
      _blocksScreenshots = blocks;
      notifyListeners();
    } on MissingPluginException {
      /* Sin el lado nativo (pruebas, otra plataforma) no hay qué tapar. */
    } on PlatformException {
      _sent = null; // Se reintenta en el próximo cambio.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    lock?.removeListener(_sync);
    protection?.removeListener(_sync);
    super.dispose();
  }
}

class RecentsScope extends InheritedNotifier<RecentsCover> {
  const RecentsScope({
    super.key,
    required RecentsCover controller,
    required super.child,
  }) : super(notifier: controller);
  static RecentsCover? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RecentsScope>()?.notifier;
}
