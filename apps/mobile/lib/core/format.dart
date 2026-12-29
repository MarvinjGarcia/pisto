import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// Formatos de fecha en español para toda la app.
const appLocale = 'es';

bool _ready = false;

/// Carga los datos de fechas en español. Es síncrono (los datos van
/// incluidos), así que los formateadores funcionan también fuera de
/// `MaterialApp` y en las pruebas unitarias.
void _ensure() {
  if (_ready) return;
  initializeDateFormatting(appLocale);
  _ready = true;
}

/// «1,324»: cuántos hay de algo, con los miles separados como en los importes.
String formatCount(int count) =>
    '$count'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

/// «9 oct 2026»; sin el año cuando es el año en curso («9 oct»).
String formatDay(DateTime date, {DateTime? now}) {
  _ensure();
  final current = now ?? DateTime.now();
  return DateFormat(
    date.year == current.year ? 'd MMM' : 'd MMM y',
    appLocale,
  ).format(date);
}

/// «vie 9 oct»; con el año si no es el actual («lun 5 oct 2025»).
String formatWeekday(DateTime date, {DateTime? now}) {
  _ensure();
  final current = now ?? DateTime.now();
  return DateFormat(
    date.year == current.year ? 'EEE d MMM' : 'EEE d MMM y',
    appLocale,
  ).format(date);
}

/// «5:00 p. m.».
String formatTime(DateTime date) {
  _ensure();
  return DateFormat('h:mm a', appLocale).format(date);
}

/// «9 oct 2026, 5:00 p. m.».
String formatDateTime(DateTime date) {
  _ensure();
  return DateFormat('d MMM y, h:mm a', appLocale).format(date);
}

/// «oct» (mes abreviado, sin año).
String formatMonthShort(DateTime date) {
  _ensure();
  return DateFormat('MMM', appLocale).format(date);
}

/// «oct 2026»; el año solo cuando no es el actual.
String formatMonthYear(DateTime date, {DateTime? now}) {
  _ensure();
  final current = now ?? DateTime.now();
  return DateFormat(
    date.year == current.year ? 'MMMM' : 'MMMM y',
    appLocale,
  ).format(date);
}
