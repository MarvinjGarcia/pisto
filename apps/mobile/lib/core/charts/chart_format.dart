// Cálculos y textos de las gráficas. Los importes siguen en `BigInt`; solo las
// coordenadas de dibujo pasan a `double`.

/// Importe en unidades mayores para dibujar (nunca para mostrar ni sumar).
double drawValue(BigInt minor) => minor.toDouble() / 100;

/// Texto corto para ejes: «950», «1.5 mil», «12 mil», «1.2 M».
String compactAmount(double units) {
  final sign = units < 0 ? '−' : '';
  final value = units.abs();
  String trim(double v) {
    final text = v.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  if (value >= 1e6) return '$sign${trim(value / 1e6)} M';
  if (value >= 1e4) return '$sign${(value / 1e3).round()} mil';
  if (value >= 1e3) return '$sign${trim(value / 1e3)} mil';
  return '$sign${value.round()}';
}

/// Porcentaje con un decimal exacto («12.3 %») con aritmética entera.
String formatPercent(BigInt part, BigInt whole) {
  if (whole <= BigInt.zero) return '0.0 %';
  final tenths = (part * BigInt.from(2000) + whole) ~/ (whole * BigInt.two);
  final value = tenths.toInt();
  return '${value ~/ 10}.${value % 10} %';
}

/// Variación porcentual entre dos importes no negativos, con un decimal.
/// Es `null` cuando no hay base de comparación (el periodo anterior fue cero).
double? variationPercent(BigInt current, BigInt previous) {
  if (previous <= BigInt.zero) return null;
  final diff = current - previous;
  final tenths =
      (diff * BigInt.from(2000) + (diff.isNegative ? -previous : previous)) ~/
      (previous * BigInt.two);
  return tenths.toInt() / 10;
}

/// «12.3 %» sin signo (el sentido lo dan la flecha y el texto).
String formatVariation(double percent) =>
    '${percent.abs().toStringAsFixed(1)} %';

/// Eje «agradable»: un paso redondo (1, 2 o 5 por una potencia de diez) y el
/// máximo que cubre `max`, para que los rótulos sean 0, 2 mil, 4 mil…
({double interval, double top}) niceAxis(double max, {int ticks = 3}) {
  if (max <= 0) return (interval: 1, top: 1);
  final raw = max / ticks;
  var magnitude = 1.0;
  while (magnitude * 10 <= raw) {
    magnitude *= 10;
  }
  while (magnitude > raw) {
    magnitude /= 10;
  }
  final scaled = raw / magnitude;
  final step = scaled <= 1
      ? 1
      : scaled <= 2
      ? 2
      : scaled <= 5
      ? 5
      : 10;
  final interval = step * magnitude;
  var top = (max / interval).ceil() * interval;
  if (top <= max) top += interval;
  return (interval: interval, top: top);
}
