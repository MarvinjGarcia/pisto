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
  Map<String, BigInt> get net => _netOf(items);
}

Map<String, BigInt> _netOf(Iterable<Movement> movements) {
  final totals = <String, BigInt>{};
  for (final movement in movements) {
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

/// Un ajuste de saldo: lo crea el servidor al corregir el saldo de una cuenta,
/// como un ingreso o gasto sin categoría con esta nota. No hay otra marca que lo
/// distinga (ver `account_balance_adjustment.sql`).
bool isBalanceAdjustment(Movement movement) =>
    (movement.kind == 'income' || movement.kind == 'expense') &&
    movement.data['category_id'] == null &&
    movement.note.trim() == 'Ajuste de saldo';

/// Los ajustes de saldo de un mismo día, en una sola fila que se abre.
class AdjustmentGroup {
  AdjustmentGroup(this.day, this.items);
  final DateTime day;
  final List<Movement> items;

  /// Lo que suman, por moneda.
  Map<String, BigInt> get net => _netOf(items);

  /// «4 cuentas», o «3 ajustes» si alguna cuenta se ajustó más de una vez.
  String get caption {
    final accounts = {
      for (final movement in items)
        for (final entry in movement.entries) entry['account_id'],
    };
    return accounts.length == items.length
        ? '${items.length} cuentas'
        : '${items.length} ajustes';
  }
}

/// Lo que se dibuja de un día: sus movimientos en orden, con los ajustes de
/// saldo (si hay varios) juntos donde estaba el primero. Los anulados no se
/// juntan: van tachados y por su cuenta.
List<Object> dayEntries(DayGroup group) {
  bool joins(Movement m) => !m.cancelled && isBalanceAdjustment(m);
  final adjustments = group.items.where(joins).toList();
  if (adjustments.length < 2) return List.of(group.items);
  final joined = AdjustmentGroup(group.day, adjustments);
  return [
    for (final movement in group.items)
      if (!joins(movement))
        movement
      else if (movement == adjustments.first)
        joined,
  ];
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
