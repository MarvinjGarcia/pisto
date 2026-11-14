import 'package:flutter/services.dart';

/// Respuesta háptica breve en los momentos que lo merecen. Nunca bloquea ni
/// falla: si el dispositivo no vibra (o la persona lo desactivó en el sistema),
/// simplemente no ocurre nada.
abstract final class Haptics {
  /// Un movimiento se guardó.
  static Future<void> saved() => _run(HapticFeedback.mediumImpact);

  /// Un movimiento se anuló (acción más seria que guardar).
  static Future<void> cancelled() => _run(HapticFeedback.heavyImpact);

  /// Cambio de una selección (por ejemplo, de moneda o de tipo).
  static Future<void> selection() => _run(HapticFeedback.selectionClick);

  /// Algo físico encaja en su sitio (una tarjeta que pasa a ser la de delante).
  static Future<void> snap() => _run(HapticFeedback.lightImpact);

  static Future<void> _run(Future<void> Function() feedback) async {
    try {
      await feedback();
    } catch (_) {
      /* La háptica es opcional. */
    }
  }
}
