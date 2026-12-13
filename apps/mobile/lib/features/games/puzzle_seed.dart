import 'dart:math' as math;

import '../../core/mascot/achievements.dart';

/// Un número estable para [text] (FNV-1a de 32 bits): el mismo en todos los
/// teléfonos y versiones, a diferencia de `String.hashCode`.
int stableHash(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash;
}

/// El azar de la partida del día de [game]: el mismo durante todo el día y
/// distinto mañana.
math.Random dailyRandom(String game, DateTime day) =>
    math.Random(stableHash('$game|${Achievements.dayKey(day)}'));
