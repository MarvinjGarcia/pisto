import '../../core/format.dart';
import 'movement_repository.dart';

/// Movimientos de un mismo día (en la zona del dispositivo), en el orden
/// recibido: la API los entrega del más reciente al más antiguo.
class DayGroup {
  DayGroup(this.day, this.items);
  final DateTime day;
  final List<Movement> items;

  /// Cuántos ingresos y gastos activos tiene el día (los que suman en [net]).
  int get countedMovements => items
      .where(
        (movement) =>
            !movement.cancelled &&
            (movement.kind == 'income' || movement.kind == 'expense'),
      )
      .length;

  /// Neto de ingresos y gastos **activos** del día, por moneda. Excluye
  /// transferencias, saldos iniciales y anulados, igual que los totales de la
  /// pantalla.
  Map<String, BigInt> get net {
    final totals = <String, BigInt>{};
    for (final movement in items) {
      if (movement.cancelled) continue;
      if (movement.kind != 'income' && movement.kind != 'expense') continue;
      for (final entry in movement.entries) {
        final currency = entry['currency'] as String;
        totals[currency] =
            (totals[currency] ?? BigInt.zero) +
            BigInt.parse(entry['amount_minor'].toString());
      }
    }
    return totals;
  }
}

DateTime _dayOf(DateTime date) => DateTime(date.year, date.month, date.day);

List<DayGroup> groupByDay(List<Movement> movements) {
  final groups = <DayGroup>[];
  for (final movement in movements) {
    final day = _dayOf(movement.occurred);
    if (groups.isNotEmpty && groups.last.day == day) {
      groups.last.items.add(movement);
    } else {
      groups.add(DayGroup(day, [movement]));
    }
  }
  return groups;
}

/// «Hoy · vie 9 oct», «Ayer · jue 8 oct» o «mié 7 oct».
String dayLabel(DateTime day, {DateTime? now}) {
  final today = _dayOf(now ?? DateTime.now());
  final base = formatWeekday(day, now: today);
  if (day == today) return 'Hoy · $base';
  if (day == DateTime(today.year, today.month, today.day - 1)) {
    return 'Ayer · $base';
  }
  return base;
}
