import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// La regla de movimiento de la app: ninguna animación propia ignora «reducir
/// animaciones». Esta prueba vigila que un archivo nuevo con animaciones use las
/// ayudas de `core/motion` (`motionDuration` o `reduceMotion`).
void main() {
  test('every file that animates honours reduced motion', () {
    final animates = RegExp(
      r'AnimationController\(|TweenAnimationBuilder|Hero\(|'
      r'Animated(Container|Opacity|Align|Padding|Positioned|Scale|Size|Switcher|'
      r'CrossFade|Slide|Rotation|DefaultTextStyle|PhysicalModel)\(',
    );
    final offenders = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final text = file.readAsStringSync();
      if (!animates.hasMatch(text)) continue;
      if (!text.contains('motionDuration(') &&
          !text.contains('reduceMotion(')) {
        offenders.add(file.path);
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Estos archivos animan sin consultar «reducir animaciones»: use '
          'motionDuration() o reduceMotion() de core/motion/motion.dart.',
    );
  });

  /// Los archivos de la app, con su texto.
  Iterable<(String, String)> sources() =>
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .map((file) => (file.path, file.readAsStringSync()));

  /// ¿Sigue abierto en [at] el paréntesis que se abre en [open]? Salta cadenas
  /// y comentarios, que pueden traer paréntesis sueltos.
  bool encloses(String text, int open, int at) {
    var depth = 0;
    for (var i = open; i < at; i++) {
      final char = text[i];
      if (char == "'" || char == '"') {
        final triple = text.startsWith(char * 3, i);
        final quote = triple ? char * 3 : char;
        i += quote.length;
        while (i < at && !text.startsWith(quote, i)) {
          if (text[i] == r'\') i++;
          i++;
        }
        i += quote.length - 1;
      } else if (text.startsWith('//', i)) {
        i = text.indexOf('\n', i);
        if (i < 0) return false;
      } else if (char == '(') {
        depth++;
      } else if (char == ')') {
        depth--;
        if (depth == 0) return false;
      }
    }
    return depth > 0;
  }

  // El toque es de toda la app: una fila, tarjeta o botón propio que responde
  // con la tinta de Material también se hunde un poco al apretarlo (`Sinks` o
  // `Pressable`, de core/widgets/pressable.dart). Quedan fuera la barra del
  // pie y el selector de píldoras, que ya tienen su propio movimiento.
  test('everything tappable sinks a little when pressed', () {
    const own = {
      'lib/core/widgets/pisto_nav_bar.dart',
      'lib/core/widgets/pill_segments.dart',
    };
    final tappable = RegExp(r'\bInk(Well|Response)\(');
    final offenders = <String>[];
    var seen = 0;
    for (final (path, text) in sources()) {
      if (own.contains(path)) continue;
      for (final match in tappable.allMatches(text)) {
        seen++;
        final wrapped = RegExp(r'\bSinks\(')
            .allMatches(text.substring(0, match.start))
            .any((sinks) => encloses(text, sinks.end - 1, match.start));
        if (!wrapped) {
          final line = '\n'.allMatches(text.substring(0, match.start)).length;
          offenders.add('$path:${line + 1}');
        }
      }
    }
    expect(seen, greaterThan(40), reason: 'la regla no está viendo los toques');
    expect(
      offenders,
      isEmpty,
      reason:
          'Estos toques no se hunden: envuélvalos en Sinks(child: …) de '
          'core/widgets/pressable.dart.',
    );
  });

  test('the check for an open parenthesis is not fooled by text', () {
    const code = "Sinks(child: Text('a ) b'), // )\n more: InkWell()) InkWell(";
    final first = code.indexOf('InkWell(');
    final second = code.lastIndexOf('InkWell(');
    expect(encloses(code, code.indexOf('('), first), isTrue);
    expect(encloses(code, code.indexOf('('), second), isFalse);
  });

  test('the rule is able to see the animations it protects', () {
    // Si la lista de archivos que animan quedara vacía, la prueba de arriba no
    // vigilaría nada.
    final animating = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where(
          (file) => file.readAsStringSync().contains('AnimationController('),
        );
    expect(animating.length, greaterThanOrEqualTo(4));
  });
}
