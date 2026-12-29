// Cálculos y textos de las gráficas. Los importes siguen en `BigInt`; solo las
// coordenadas de dibujo pasan a `double`.

/// Importe en unidades mayores para dibujar (nunca para mostrar ni sumar).
double drawValue(BigInt minor) => minor.toDouble() / 100;

/// Porcentaje con un decimal exacto («12.3 %») con aritmética entera.
String formatPercent(BigInt part, BigInt whole) {
  if (whole <= BigInt.zero) return '0.0 %';
  final tenths = (part * BigInt.from(2000) + whole) ~/ (whole * BigInt.two);
  final value = tenths.toInt();
  return '${value ~/ 10}.${value % 10} %';
}

/// Porcentajes enteros de cada importe que juntos suman 100: lo que falta por
/// redondear va a los de mayor resto.
List<int> wholePercents(List<BigInt> amounts) {
  final total = amounts.fold(BigInt.zero, (sum, a) => sum + a);
  if (total <= BigInt.zero) return List.filled(amounts.length, 0);
  final hundred = BigInt.from(100);
  final shares = [for (final a in amounts) (a * hundred ~/ total).toInt()];
  final rests = [for (final a in amounts) a * hundred % total];
  final order = [for (var i = 0; i < amounts.length; i++) i]
    ..sort((a, b) {
      final byRest = rests[b].compareTo(rests[a]);
      return byRest != 0 ? byRest : a.compareTo(b);
    });
  final missing = 100 - shares.fold<int>(0, (a, b) => a + b);
  for (final index in order.take(missing)) {
    shares[index]++;
  }
  return shares;
}

/// «39 %»; «<1 %» si hay algo pero no llega.
String formatShare(int percent, BigInt amount) =>
    percent == 0 && amount > BigInt.zero ? '<1 %' : '$percent %';
