import 'package:flutter/services.dart';

import 'money_format.dart';

final _thousandsComma = RegExp(r'^\d{1,3}(,\d{3})+$');
final _thousandsDot = RegExp(r'^\d{1,3}(\.\d{3}){2,}$');

/// Deja en [raw] solo un importe válido para escribir con el teclado del
/// dispositivo: dígitos y, como mucho, un separador decimal con dos decimales y
/// nueve cifras enteras. Devuelve `null` si el cambio no cabe (se rechaza y el
/// campo se queda como estaba): un importe nunca se recorta en silencio.
///
/// - Se aceptan `.` y `,` como separador decimal (según el idioma del teclado);
///   se guarda siempre con punto.
/// - Al **teclear**, el primer separador manda y los demás se ignoran.
/// - Al **pegar** («1,250.50», «1.250,50», «1,250,000»), el último separador es
///   el decimal y los anteriores son de miles. Lo ambiguo («12.345») se rechaza.
/// - Los ceros a la izquierda se quitan («05» → «5») y «.» pasa a «0.».
String? sanitizeAmount(
  String raw, {
  String previous = '',
  int maxIntegerDigits = 9,
  int maxDecimals = 2,
}) {
  final cleaned = raw.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (cleaned.isEmpty) return '';
  final typing = (raw.length - previous.length).abs() <= 1;
  final separators = RegExp(r'[.,]').allMatches(cleaned).toList();

  String integer;
  var decimals = '';
  var hasPoint = false;
  if (separators.isEmpty) {
    integer = cleaned;
  } else if (typing) {
    final first = separators.first.start;
    integer = cleaned.substring(0, first);
    decimals = cleaned.substring(first + 1).replaceAll(RegExp(r'[.,]'), '');
    hasPoint = true;
  } else {
    // Pegado: el último separador es el decimal si le siguen 0, 1 o 2 cifras. Si le
    // siguen tres, solo se acepta como separador de miles en un número bien formado
    // («1,250», «1,250,000», «1.250.000»); «12.345» es ambiguo (¿tres decimales o
    // doce mil?) y se rechaza antes que equivocarse por mil.
    final last = separators.last.start;
    final head = cleaned.substring(0, last).replaceAll(RegExp(r'[.,]'), '');
    final tail = cleaned.substring(last + 1);
    if (tail.length <= 2) {
      integer = head;
      decimals = tail;
      hasPoint = true;
    } else if (_thousandsComma.hasMatch(cleaned) ||
        _thousandsDot.hasMatch(cleaned)) {
      integer = cleaned.replaceAll(RegExp(r'[.,]'), '');
    } else {
      return null;
    }
  }

  integer = integer.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (integer.isEmpty && hasPoint) integer = '0';
  if (integer.length > maxIntegerDigits || decimals.length > maxDecimals) {
    return null;
  }
  return hasPoint ? '$integer.$decimals' : integer;
}

/// Aplica [sanitizeAmount] mientras se escribe en un campo numérico.
class AmountInputFormatter extends TextInputFormatter {
  const AmountInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final result = sanitizeAmount(newValue.text, previous: oldValue.text);
    if (result == null) return oldValue;
    if (result == newValue.text) return newValue;
    return TextEditingValue(
      text: result,
      selection: TextSelection.collapsed(offset: result.length),
    );
  }
}

/// El importe sin las comas de miles con que se enseña: «1,250.5» → «1250.5».
String ungroupAmount(String shown) => shown.replaceAll(',', '');

/// Como se enseña en grande lo que se está escribiendo: «1250.5» → «1,250.5».
String groupAmount(String raw) => raw.isEmpty ? '' : formatTypedAmount(raw);

/// [AmountInputFormatter] que además separa los miles mientras se escribe
/// («1250» se lee «1,250»). Las comas son solo de adorno: [ungroupAmount]
/// devuelve lo que se tecleó, y borrar una borra la cifra que tiene delante.
class GroupedAmountFormatter extends TextInputFormatter {
  const GroupedAmountFormatter({this.maxIntegerDigits = 9});
  final int maxIntegerDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final before = oldValue.text, after = newValue.text;
    // Qué cambió: lo que hay entre el principio y el final que siguen iguales.
    var start = 0;
    while (start < before.length &&
        start < after.length &&
        before[start] == after[start]) {
      start++;
    }
    var end = 0;
    while (end < before.length - start &&
        end < after.length - start &&
        before[before.length - 1 - end] == after[after.length - 1 - end]) {
      end++;
    }
    final typed = after.substring(start, after.length - end);
    final gone = before.substring(start, before.length - end);
    final raw = ungroupAmount(before);
    final String candidate;
    var tail = 0;
    if (typed.length > 1 && typed.contains(',')) {
      // Pegado con separadores: los entiende [sanitizeAmount].
      candidate = after;
    } else {
      var from = ungroupAmount(before.substring(0, start)).length;
      final to = from + ungroupAmount(gone).length;
      if (typed.isEmpty && gone == ',' && from > 0) from--;
      candidate = raw.replaceRange(from, to, typed);
      tail = raw.length - to;
    }
    final clean = sanitizeAmount(
      candidate,
      previous: raw,
      maxIntegerDigits: maxIntegerDigits,
    );
    if (clean == null) return oldValue;
    final shown = groupAmount(clean);
    // El cursor se queda tras la misma cifra, contando sin las comas.
    var left = (clean.length - tail).clamp(0, clean.length);
    var caret = 0;
    while (caret < shown.length && left > 0) {
      if (shown[caret] != ',') left--;
      caret++;
    }
    return TextEditingValue(
      text: shown,
      selection: TextSelection.collapsed(offset: caret),
    );
  }
}
