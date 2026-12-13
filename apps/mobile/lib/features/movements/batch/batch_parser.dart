import '../../../core/text.dart';

/// Una línea del registro en lote ya interpretada.
class BatchLine {
  const BatchLine({
    required this.source,
    required this.line,
    this.amountMinor,
    this.income = false,
    required this.day,
    this.note = '',
    this.dated = false,
  });

  /// Lo que se escribió, tal cual.
  final String source;

  /// En qué renglón del texto está (desde 0).
  final int line;

  /// Centavos; `null` si la línea no tiene importe (no se entendió).
  final BigInt? amountMinor;

  /// Con «+» delante: un ingreso.
  final bool income;

  /// El día (sin hora).
  final DateTime day;

  /// Lo que queda al quitar el importe y la fecha: «almuerzo».
  final String note;

  /// La línea dijo su propia fecha (no la heredó).
  final bool dated;

  bool get understood => amountMinor != null && amountMinor! > BigInt.zero;
}

/// Lo que salió de interpretar el texto.
class BatchParse {
  const BatchParse(this.lines);
  final List<BatchLine> lines;

  List<BatchLine> get understood => [
    for (final line in lines)
      if (line.understood) line,
  ];
  List<BatchLine> get unclear => [
    for (final line in lines)
      if (!line.understood) line,
  ];
}

const _weekdays = {
  'lunes': DateTime.monday,
  'martes': DateTime.tuesday,
  'miercoles': DateTime.wednesday,
  'jueves': DateTime.thursday,
  'viernes': DateTime.friday,
  'sabado': DateTime.saturday,
  'domingo': DateTime.sunday,
  'lun': DateTime.monday,
  'mar': DateTime.tuesday,
  'mie': DateTime.wednesday,
  'jue': DateTime.thursday,
  'vie': DateTime.friday,
  'sab': DateTime.saturday,
  'dom': DateTime.sunday,
};

const _months = {
  'enero': 1, 'ene': 1, //
  'febrero': 2, 'feb': 2,
  'marzo': 3, //
  'abril': 4, 'abr': 4,
  'mayo': 5, 'may': 5,
  'junio': 6, 'jun': 6,
  'julio': 7, 'jul': 7,
  'agosto': 8, 'ago': 8,
  'septiembre': 9, 'setiembre': 9, 'sep': 9, 'sept': 9, 'set': 9,
  'octubre': 10, 'oct': 10,
  'noviembre': 11, 'nov': 11,
  'diciembre': 12, 'dic': 12,
};

/// Interpreta varias líneas como movimientos, una por renglón:
///
/// ```
/// 150 almuerzo
/// 800 gasolina ayer
/// lunes
/// 300 súper
/// +12000 sueldo 15/12
/// ```
///
/// - El **importe** es el primer número («150», «1,250.50», «L 80», «2 mil»,
///   «1.5k»). Con «+» delante es un ingreso; si no, un gasto.
/// - La **fecha** puede ir en cualquier parte de la línea: «hoy», «ayer»,
///   «antier», un día de la semana («lunes»: el último lunes, o hoy si es
///   lunes), «15/12», «15/12/2026», «15 dic», «15 de diciembre». Sin año, la
///   fecha más reciente que no esté en el futuro.
/// - Una línea con **solo una fecha** cambia el día de las siguientes: así se
///   anota una semana entera, día por día.
/// - Lo demás es la **nota**.
BatchParse parseBatch(String text, {required DateTime now}) {
  final today = DateTime(now.year, now.month, now.day);
  var current = today;
  final lines = <BatchLine>[];
  final rows = text.split(RegExp(r'\r?\n'));
  for (var index = 0; index < rows.length; index++) {
    final source = rows[index].trim();
    if (source.isEmpty) continue;
    var rest = ' $source ';
    final (day, withoutDate) = _takeDate(rest, today);
    rest = withoutDate;
    final (amount, income, withoutAmount) = _takeAmount(rest);
    rest = withoutAmount;
    final note = _cleanNote(rest);
    if (amount == null && day != null && note.isEmpty) {
      // Solo una fecha: encabeza los renglones que siguen.
      current = day;
      continue;
    }
    lines.add(
      BatchLine(
        source: source,
        line: index,
        amountMinor: amount,
        income: income,
        day: day ?? current,
        note: note,
        dated: day != null,
      ),
    );
  }
  return BatchParse(lines);
}

/// La fecha de la línea (y la línea sin ella), o `null`.
(DateTime?, String) _takeDate(String text, DateTime today) {
  final plain = normalizeText(text);
  // dd/mm, dd-mm, dd/mm/aa, dd/mm/aaaa
  final numeric = RegExp(
    r'(?<=[\s,(])(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2}|\d{4}))?(?=[\s,).]|$)',
  ).firstMatch(plain);
  if (numeric != null) {
    final day = int.parse(numeric.group(1)!);
    final month = int.parse(numeric.group(2)!);
    final yearText = numeric.group(3);
    final year = yearText == null
        ? null
        : yearText.length == 2
        ? 2000 + int.parse(yearText)
        : int.parse(yearText);
    final date = _date(day, month, year, today);
    if (date != null) return (date, _cut(text, numeric.start, numeric.end));
  }
  // 15 dic, 15 de diciembre (de 2026)
  final named = RegExp(
    r'(?<=[\s,(])(\d{1,2})\s+(?:de\s+)?([a-z]+)\.?(?:\s+(?:de\s+)?(\d{4}))?(?=[\s,).]|$)',
  );
  for (final match in named.allMatches(plain)) {
    final month = _months[match.group(2)!];
    if (month == null) continue;
    final year = match.group(3) == null ? null : int.parse(match.group(3)!);
    final date = _date(int.parse(match.group(1)!), month, year, today);
    if (date != null) return (date, _cut(text, match.start, match.end));
  }
  // hoy, ayer, antier, anteayer, días de la semana («el lunes»)
  final word = RegExp(r'(?<=[\s,(])(?:el\s+)?([a-z]+)(?=[\s,).]|$)');
  for (final match in word.allMatches(plain)) {
    final token = match.group(1)!;
    DateTime? date;
    if (token == 'hoy') {
      date = today;
    } else if (token == 'ayer') {
      date = DateTime(today.year, today.month, today.day - 1);
    } else if (token == 'antier' || token == 'anteayer') {
      date = DateTime(today.year, today.month, today.day - 2);
    } else if (_weekdays[token] case final weekday?) {
      // «mar» también es el mar; solo cuenta como día si va solo o con «el».
      final short = token.length <= 3;
      final alone = plain.trim() == token || match.group(0)!.startsWith('el');
      if (short && !alone) continue;
      final back = (today.weekday - weekday) % 7;
      date = DateTime(today.year, today.month, today.day - back);
    }
    if (date != null) return (date, _cut(text, match.start, match.end));
  }
  return (null, text);
}

/// Una fecha válida, del año dado o del más reciente sin pasarse de hoy.
DateTime? _date(int day, int month, int? year, DateTime today) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final y = year ?? today.year;
  var date = DateTime(y, month, day);
  if (date.month != month) return null; // 31/02
  if (year == null && date.isAfter(today)) date = DateTime(y - 1, month, day);
  return date;
}

final _amount = RegExp(
  r'(?<=^|[\s(])([+-])?\s*(?:(?:l|lps?|hnl|\$|usd)\.?\s*)?'
  r'(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:[.,]\d{1,2})?)'
  r'\s*(k|mil|lps?|lempiras?)?(?=[\s,).;:]|$)',
);

/// El primer importe de la línea, si es ingreso (con «+»), y la línea sin él.
(BigInt?, bool, String) _takeAmount(String text) {
  final plain = normalizeText(text);
  final match = _amount.firstMatch(plain);
  if (match == null) return (null, false, text);
  var digits = match.group(2)!;
  // «1,250.50»: la coma separa miles. «12,5»: la coma es el decimal.
  digits = RegExp(r',\d{3}').hasMatch(digits)
      ? digits.replaceAll(',', '')
      : digits.replaceAll(',', '.');
  final dot = digits.indexOf('.');
  final whole = BigInt.parse(dot < 0 ? digits : digits.substring(0, dot));
  final cents = dot < 0 ? '' : digits.substring(dot + 1);
  var minor = whole * BigInt.from(100) + BigInt.parse(cents.padRight(2, '0'));
  final unit = match.group(3);
  if (unit == 'k' || unit == 'mil') minor *= BigInt.from(1000);
  return (minor, match.group(1) == '+', _cut(text, match.start, match.end));
}

String _cut(String text, int start, int end) =>
    '${text.substring(0, start)} ${text.substring(end)}';

/// La nota sin espacios de más ni separadores sueltos al principio o al final.
String _cleanNote(String text) {
  final note = text
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'^[\s,.;:\-–—]+|[\s,.;:\-–—]+$'), '')
      .trim();
  if (note.isEmpty) return note;
  return note[0].toUpperCase() + note.substring(1);
}
