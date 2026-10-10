/// Minúsculas sin tildes (la «ñ» queda «n»), para comparar nombres y búsquedas.
String normalizeText(String value) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñ';
  const to = 'aaaaeeeeiiiioooouuuun';
  final buffer = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    final at = from.indexOf(char);
    buffer.write(at == -1 ? char : to[at]);
  }
  return buffer.toString();
}
