import 'dart:convert';
import 'dart:typed_data';

import '../movements/movement_repository.dart' show movementNames;

/// Los movimientos de un respaldo como hoja de cálculo (CSV), hecha en el teléfono.
///
/// Una fila por cuenta que se mueve: un gasto o un ingreso es una fila, y una
/// transferencia son dos (sale de una y entra en la otra). Así la suma de la columna
/// «Importe» de una cuenta da su saldo. Los anulados no van: no cuentan.
///
/// Con comas y punto decimal, como se escriben los números en Honduras, y con la
/// marca de UTF-8 al principio: sin ella Excel rompe los acentos.
Uint8List movementsSheet(Uint8List backup) {
  final data = jsonDecode(utf8.decode(backup)) as Map<String, dynamic>;
  Map<String, Map<String, dynamic>> byId(String key) => {
    for (final item in (data[key] as List).cast<Map<String, dynamic>>())
      item['id'] as String: item,
  };
  final accounts = byId('accounts'), categories = byId('categories');
  final movements =
      [
        for (final m
            in (data['movements'] as List).cast<Map<String, dynamic>>())
          if (m['deletedAt'] == null)
            (at: DateTime.parse(m['occurredAt'] as String).toLocal(), data: m),
      ]..sort((a, b) {
        final date = a.at.compareTo(b.at);
        // A la misma hora, siempre en el mismo orden.
        return date != 0
            ? date
            : (a.data['id'] as String).compareTo(b.data['id'] as String);
      });
  final out = StringBuffer('\uFEFF');
  void row(List<String> cells) => out
    ..write(cells.join(','))
    ..write('\r\n');
  row([
    'Fecha',
    'Hora',
    'Tipo',
    'Cuenta',
    'Categoría',
    'Importe',
    'Moneda',
    'Otra cuenta',
    'Nota',
  ]);
  String name(Object? id) => accounts[id]?['name'] as String? ?? '';
  for (final (:at, data: m) in movements) {
    final entries = (m['entries'] as List).cast<Map<String, dynamic>>();
    // Primero de dónde sale.
    final ordered = [...entries]
      ..sort(
        (a, b) =>
            BigInt.parse(a['amountMinor'] as String)
                .compareTo(BigInt.parse(b['amountMinor'] as String)),
      );
    for (final entry in ordered) {
      final other = entries
          .where((e) => e['accountId'] != entry['accountId'])
          .firstOrNull;
      row([
        '${at.year}-${_two(at.month)}-${_two(at.day)}',
        '${_two(at.hour)}:${_two(at.minute)}',
        movementNames[m['kind']] ?? 'Movimiento',
        _text(name(entry['accountId'])),
        _text(categories[m['categoryId']]?['name'] as String? ?? ''),
        _amount(BigInt.parse(entry['amountMinor'] as String)),
        entry['currency'] as String,
        _text(other == null ? '' : name(other['accountId'])),
        _text(m['note'] as String? ?? ''),
      ]);
    }
  }
  return Uint8List.fromList(utf8.encode(out.toString()));
}

String _two(int value) => value.toString().padLeft(2, '0');

/// «-1250.50»: un número de verdad, sin símbolo ni separador de miles.
String _amount(BigInt minor) {
  final abs = minor.abs();
  final cents = (abs % BigInt.from(100)).toString().padLeft(2, '0');
  return '${minor.isNegative ? '-' : ''}${abs ~/ BigInt.from(100)}.$cents';
}

/// Un texto escrito por una persona. Excel ejecuta como fórmula lo que empieza por
/// «=», «+», «-» o «@»: con un apóstrofo delante lo deja como texto.
String _text(String value) {
  final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(value) ? "'$value" : value;
  return RegExp('[",\r\n]').hasMatch(safe)
      ? '"${safe.replaceAll('"', '""')}"'
      : safe;
}
