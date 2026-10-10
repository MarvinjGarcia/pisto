import 'package:flutter/material.dart';

import 'motion.dart';

/// Muestra un importe que «cuenta» desde cero hasta [value] al aparecer.
///
/// La animación es solo visual: en cada cuadro se enseña una fracción exacta
/// del importe (aritmética `BigInt`, nada de `double`) y en el último cuadro es
/// **exactamente** [value]. Los lectores de pantalla no ven los números
/// intermedios: el [builder] debe llevar su propia etiqueta accesible con el
/// valor final. Con [enabled] falso o con «reducir animaciones» muestra [value] ya.
///
/// Cambiar la [Key] (por ejemplo, al cambiar de moneda) repite la cuenta; cambiar
/// solo [value] actualiza el número sin animar.
class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    required this.builder,
    this.enabled = true,
    this.duration = const Duration(milliseconds: 800),
  });
  final BigInt value;
  final Widget Function(BuildContext context, BigInt shown) builder;
  final bool enabled;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final animate = enabled && !reduceMotion(context) && value != BigInt.zero;
    if (!animate) return builder(context, value);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, t, _) =>
          builder(context, fraction(value, t)),
    );
  }

  /// La fracción [t] (0–1) de [value], exacta en los extremos.
  static BigInt fraction(BigInt value, double t) {
    if (t >= 1) return value;
    if (t <= 0) return BigInt.zero;
    return value * BigInt.from((t * 1000).round()) ~/ BigInt.from(1000);
  }
}
