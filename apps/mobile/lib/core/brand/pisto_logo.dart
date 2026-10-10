import 'package:flutter/material.dart';

import 'brand_paths.g.dart';

/// Convierte datos de trazo SVG con comandos absolutos M, L, Q y Z (los que usa
/// el kit de marca) en un [Path]. Es deliberadamente estrecho: si el kit cambia a
/// otros comandos, `tools/brand/build.mjs` lo rechaza antes de llegar aquí.
Path parseBrandPath(String data) {
  final path = Path()..fillType = PathFillType.evenOdd;
  final tokens = RegExp(r'[A-Za-z]|-?\d*\.?\d+')
      .allMatches(data)
      .map((m) => m[0]!)
      .toList();
  var i = 0;
  double next() => double.parse(tokens[i++]);
  String? command;
  while (i < tokens.length) {
    if (RegExp(r'[A-Za-z]').hasMatch(tokens[i])) command = tokens[i++];
    switch (command) {
      case 'M':
        path.moveTo(next(), next());
        command = 'L'; // pares siguientes a un M son líneas
      case 'L':
        path.lineTo(next(), next());
      case 'Q':
        final cx = next(), cy = next(), x = next(), y = next();
        path.quadraticBezierTo(cx, cy, x, y);
      case 'Z':
        path.close();
      default:
        throw FormatException('Comando de trazo no admitido: $command');
    }
  }
  return path;
}

final _wordmark = parseBrandPath(wordmarkPathData);
final _isotype = parseBrandPath(isotypePathData);

/// La marca de Pisto dibujada como vector: el logotipo («pisto» con la muesca
/// en la o) o solo el isotipo (la p simple, sin muesca). Se pinta en [color]; por omisión, el color
/// de texto del tema (tinta sobre claro, «claro» sobre oscuro, como pide el kit).
class PistoLogo extends StatelessWidget {
  const PistoLogo({
    super.key,
    this.height = 28,
    this.isotype = false,
    this.color,
  });

  /// Alto del dibujo; el ancho sale de la proporción de la marca.
  final double height;

  /// Solo la p, para superficies pequeñas. No meter la palabra en un cuadrado diminuto.
  final bool isotype;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final path = isotype ? _isotype : _wordmark;
    final bounds = path.getBounds();
    final width = height * bounds.width / bounds.height;
    return Semantics(
      label: 'Pisto',
      image: true,
      excludeSemantics: true,
      child: CustomPaint(
        size: Size(width, height),
        painter: _LogoPainter(
          path,
          color ?? Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.path, this.color);
  final Path path;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = path.getBounds();
    final scale = size.height / bounds.height;
    canvas
      ..save()
      ..scale(scale)
      ..translate(-bounds.left, -bounds.top)
      ..drawPath(
        path,
        Paint()
          ..color = color
          ..isAntiAlias = true,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.path != path || old.color != color;
}
