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

/// Si alguna palabra de [text] (ya normalizado) empieza por una de [words].
bool hasWord(String text, List<String> words) => words.any(
  (word) => RegExp('(^|[^a-z0-9])${RegExp.escape(word)}').hasMatch(text),
);
