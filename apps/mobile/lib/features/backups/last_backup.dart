/// Días del calendario entre [at] y [now]. En UTC: un cambio de hora no hace un día
/// más corto ni más largo.
int _days(DateTime at, DateTime now) => DateTime.utc(
  now.year,
  now.month,
  now.day,
).difference(DateTime.utc(at.year, at.month, at.day)).inDays;

/// Hace cuánto se guardó el último respaldo, contando días del calendario.
/// Sin ninguno, [none].
String lastBackupText(
  DateTime? at,
  DateTime now, {
  String none = 'Aún ninguno',
}) {
  if (at == null) return none;
  final days = _days(at, now);
  if (days <= 0) return 'Hoy';
  if (days == 1) return 'Ayer';
  if (days < 60) return 'Hace $days días';
  if (days < 365) return 'Hace ${days ~/ 30} meses';
  return 'Hace más de un año';
}

/// ¿Ya toca otro? Pasados treinta días del último. Quien nunca ha guardado ninguno
/// no recibe avisos: puede que no lo necesite.
bool backupIsOld(DateTime? at, DateTime now) =>
    at != null && _days(at, now) > 30;

/// El nombre del archivo, con la fecha y la hora de este teléfono: el de las
/// 11 de la noche es de hoy, no de mañana.
String backupFileName(DateTime at) => 'pisto-${_stamp(at)}.pisto.json';

/// El de la hoja de cálculo con los movimientos.
String sheetFileName(DateTime at) => 'pisto-movimientos-${_stamp(at)}.csv';

String _stamp(DateTime at) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${at.year}-${two(at.month)}-${two(at.day)}'
      '-${two(at.hour)}${two(at.minute)}';
}
