import 'dart:math' as math;

import '../statistics/statistics_repository.dart';

/// El mes en curso frente al anterior «a esta altura»: lo que llevas gastado
/// hasta hoy y lo que llevabas gastado el mes pasado el mismo día.
///
/// Se calcula con el gasto de cada día de los dos meses (granularidad `day`), así
/// que la comparación es de días iguales (1–10 de este mes contra 1–10 del
/// anterior) y no contra «un tramo de igual duración» cualquiera.
class MonthPace {
  MonthPace._({
    required this.currency,
    required this.monthStart,
    required this.previousStart,
    required this.days,
    required this.income,
    required this.expense,
    required this.net,
    required this.current,
    required this.previous,
    required this.previousToDate,
  });

  /// [today] es el día civil de hoy; [month] cubre del día 1 a hoy y
  /// [previousMonth] el mes anterior completo (puede faltar si no se pudo cargar).
  factory MonthPace.from({
    required DateTime today,
    required String currency,
    required Statistics month,
    Statistics? previousMonth,
  }) {
    final monthStart = DateTime(today.year, today.month);
    final previousStart = DateTime(today.year, today.month - 1);
    final days = _daysIn(monthStart);
    final previousDays = _daysIn(previousStart);
    final totals = month.totalsFor(currency);
    final current = _cumulative(month, currency, monthStart, today.day);

    List<BigInt>? previous;
    BigInt? previousToDate;
    if (previousMonth != null) {
      final full = _cumulative(
        previousMonth,
        currency,
        previousStart,
        previousDays,
      );
      // Sin ningún gasto el mes pasado no hay nada con qué comparar: no se dibuja
      // una línea plana en cero ni se escribe «L 0 menos».
      if (full.last > BigInt.zero) {
        previous = full;
        previousToDate = full[math.min(today.day, previousDays) - 1];
      }
    }
    return MonthPace._(
      currency: currency,
      monthStart: monthStart,
      previousStart: previousStart,
      days: days,
      income: totals?.income ?? BigInt.zero,
      expense: totals?.expense ?? BigInt.zero,
      net: totals?.net ?? BigInt.zero,
      current: current,
      previous: previous,
      previousToDate: previousToDate,
    );
  }

  final String currency;

  /// Primer día del mes en curso y del anterior.
  final DateTime monthStart, previousStart;

  /// Duración del mes en curso: el eje de la gráfica va de 1 a [days].
  final int days;

  /// Totales del mes hasta hoy.
  final BigInt income, expense, net;

  /// Gasto acumulado del día 1 a hoy (el elemento `i` es hasta el día `i + 1`).
  final List<BigInt> current;

  /// Gasto acumulado de todo el mes anterior, o `null` si no hubo gasto.
  final List<BigInt>? previous;

  /// Lo que llevaba gastado el mes anterior el día de hoy, o `null` si no hay
  /// con qué comparar.
  final BigInt? previousToDate;

  /// Gastado en lo que va del mes según la serie diaria.
  BigInt get spent => current.last;

  /// Lo gastado de más (positivo) o de menos (negativo) que el mes anterior a
  /// esta altura; `null` si no hay mes anterior con gasto.
  BigInt? get difference =>
      previousToDate == null ? null : spent - previousToDate!;

  /// Hay algo que dibujar: gasto este mes o el mes pasado.
  bool get hasSpending => spent > BigInt.zero || previous != null;

  static int _daysIn(DateTime monthStart) =>
      DateTime(monthStart.year, monthStart.month + 1, 0).day;

  /// Acumulado diario del gasto de [currency] en el mes que empieza en [start],
  /// de su día 1 a [length]. Los días sin gasto suman cero: sirve tanto si la API
  /// los envía como si no.
  static List<BigInt> _cumulative(
    Statistics stats,
    String currency,
    DateTime start,
    int length,
  ) {
    final perDay = List<BigInt>.filled(length, BigInt.zero);
    for (final point in stats.seriesFor(currency)) {
      final day = point.period;
      if (day.year != start.year || day.month != start.month) continue;
      if (day.day < 1 || day.day > length) continue;
      perDay[day.day - 1] += point.expense;
    }
    final result = <BigInt>[];
    var running = BigInt.zero;
    for (final amount in perDay) {
      running += amount;
      result.add(running);
    }
    return result;
  }
}
