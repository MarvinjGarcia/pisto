/// Símbolo con el que se muestra una moneda («L», «$», «€»); otras, por código.
String currencySymbol(String code) => switch (code) {
  'HNL' => 'L',
  'USD' => r'$',
  'EUR' => '€',
  _ => code,
};

/// Importe legible: «L 1,250.00», «$12.00». Con [signed], los positivos llevan
/// «+»; los negativos siempre llevan el signo menos tipográfico («−»).
///
/// Solo para mostrar: la aritmética monetaria sigue en unidades menores.
String formatAmount(BigInt minor, String currency, {bool signed = false}) {
  final absolute = minor.abs();
  final units = (absolute ~/ BigInt.from(100)).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final cents = (absolute % BigInt.from(100)).toString().padLeft(2, '0');
  final sign = minor.isNegative
      ? '−'
      : (signed && minor > BigInt.zero ? '+' : '');
  final symbol = currencySymbol(currency);
  final gap = symbol == r'$' || symbol == '€' ? '' : ' ';
  return '$sign$symbol$gap$units.$cents';
}

/// Texto de un importe que se está escribiendo con el teclado numérico
/// (`1250.5` → `1,250.5`), sin forzar los decimales.
String formatTypedAmount(String typed) {
  if (typed.isEmpty) return '0';
  final parts = typed.split('.');
  final units = parts.first.isEmpty ? '0' : parts.first;
  final grouped = units.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return typed.contains('.') ? '$grouped.${parts.length > 1 ? parts[1] : ''}' : grouped;
}
