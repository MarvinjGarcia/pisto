import 'dart:math' as math;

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

  /// Resorte con un leve rebote: para lo que se «suelta» y se asienta (la
  /// píldora de la barra, una tarjeta que vuelve a su sitio, un título que
  /// llega). Úsalo con [springDuration].
  static const spring = SpringCurve();

  /// Lo que tarda [spring] en asentarse.
  static const springDuration = Duration(milliseconds: 520);
}

/// Curva de un resorte subamortiguado: arranca rápido, se pasa un poco
/// (≈ 4 %) y se asienta. Es una curva y no una simulación para que sirva en
/// cualquier animación implícita (`AnimatedContainer`, `AnimatedPositioned`…).
/// Termina exactamente en 1.
class SpringCurve extends Curve {
  const SpringCurve({this.damping = .72, this.cycles = 1.6});

  /// Amortiguación (0–1): más baja, más rebote.
  final double damping;

  /// Oscilaciones dentro de la duración: más, más «nervioso».
  final double cycles;

  @override
  double transformInternal(double t) {
    final omega = cycles * 2 * math.pi;
    final decay = math.exp(-damping * omega * t);
    final damped = omega * math.sqrt(1 - damping * damping);
    return 1 -
        decay *
            (math.cos(damped * t) +
                damping * omega / damped * math.sin(damped * t));
  }
}
