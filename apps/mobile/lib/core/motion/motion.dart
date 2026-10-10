import 'package:flutter/material.dart';

import '../theme/tokens.g.dart';

/// ¿La persona pidió reducir las animaciones? En Android es «Quitar animaciones»
/// (escala de animación en 0); Flutter lo expone en `MediaQuery`.
///
/// **Regla de la app**: ninguna animación propia se salta este ajuste. Todas
/// calculan su duración con [motionDuration] o comprueban [reduceMotion].
bool reduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);

/// [normal], o cero si hay que reducir el movimiento.
Duration motionDuration(BuildContext context, Duration normal) =>
    reduceMotion(context) ? Duration.zero : normal;

/// Duraciones y curva de `design/tokens.json`.
abstract final class PistoMotion {
  static const fast = PistoTokens.motionFast;
  static const standard = PistoTokens.motionStandard;
  static const slow = PistoTokens.motionSlow;
  static const curve = PistoTokens.motionEase;
}
