String parseAmountMinor(String value) {
  final match = RegExp(r'^(-?)(\d+)(?:[.,](\d{1,2}))?$')
      .firstMatch(value.trim());
  if (match == null) {
    throw const FormatException(
      'Usa un importe sin separadores de miles y con máximo dos decimales.',
    );
  }
  final amount =
      BigInt.parse(match.group(2)!) * BigInt.from(100) +
      BigInt.parse((match.group(3) ?? '').padRight(2, '0'));
  if (amount > BigInt.parse('9007199254740991')) {
    throw const FormatException('El importe supera el límite permitido.');
  }
  return (match.group(1) == '-' ? -amount : amount).toString();
}
