import 'package:flutter/material.dart';

import 'brand_paths.g.dart';
import 'brand_seasons.g.dart';

/// Convierte datos de trazo SVG con comandos absolutos M, L, Q, C y Z (los que usa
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
      case 'C':
        final ax = next(), ay = next(), bx = next(), by = next();
        path.cubicTo(ax, ay, bx, by, next(), next());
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

/// Los accesorios de cada temporada (bandera, lazo, lentes) con su color propio.
/// Vienen en coordenadas del isotipo; en el logotipo la p está 112 más abajo.
final _isotypeSeasons = {
  for (final MapEntry(:key, :value) in brandSeasonLayers.entries)
    key: [for (final (d, color) in value) (parseBrandPath(d), Color(color))],
};
final _wordmarkSeasons = {
  for (final MapEntry(:key, :value) in _isotypeSeasons.entries)
    key: [
      for (final (path, color) in value)
        (path.shift(const Offset(0, 112)), color),
    ],
};

/// La temporada que se ve hoy (la ya resuelta, no «auto»), para que la marca
/// se vista sola donde se le pida. La pone el tema de la app.
class PistoBrandSeason extends ThemeExtension<PistoBrandSeason> {
  const PistoBrandSeason(this.id);
  final String? id;

  @override
  PistoBrandSeason copyWith({String? id}) => PistoBrandSeason(id ?? this.id);

  @override
  PistoBrandSeason lerp(PistoBrandSeason? other, double t) =>
      t < .5 ? this : (other ?? this);

  @override
  bool operator ==(Object other) => other is PistoBrandSeason && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// La marca de Pisto dibujada como vector: el logotipo («pisto» con la muesca
/// en la o) o solo el isotipo (la p). Se pinta en [color]; por omisión, el color
/// de texto del tema (tinta sobre claro, «claro» sobre oscuro, como pide el kit).
///
/// Con [seasonal], la p se viste con el accesorio de la temporada del tema. Los
/// accesorios conservan sus colores; nunca se usa el color de acción en la marca.
class PistoLogo extends StatelessWidget {
  const PistoLogo({
    super.key,
    this.height = 28,
    this.isotype = false,
    this.color,
    this.seasonal = false,
    this.season,
    this.overhang = false,
  });

  /// Alto del dibujo; el ancho sale de la proporción de la marca.
  final double height;

  /// Solo la p, para superficies pequeñas. No meter la palabra en un cuadrado diminuto.
  final bool isotype;
  final Color? color;

  /// Vestir la p con la temporada del tema. Solo en tamaños de 32 px o más.
  final bool seasonal;

  /// Fuerza una temporada (para vistas previas); gana sobre la del tema.
  final String? season;

  /// El accesorio sobresale en lugar de contar en la medida: [height] es el alto
  /// de las letras, que no se encogen ni se corren del margen. Para una cabecera,
  /// donde la marca se alinea con el texto de abajo.
  final bool overhang;

  @override
  Widget build(BuildContext context) {
    final id =
        season ??
        (seasonal ? Theme.of(context).extension<PistoBrandSeason>()?.id : null);
    final base = isotype ? _isotype : _wordmark;
    final layers =
        (isotype ? _isotypeSeasons : _wordmarkSeasons)[id] ??
        const <(Path, Color)>[];
    var bounds = base.getBounds();
    for (final (path, _) in layers) {
      bounds = bounds.expandToInclude(path.getBounds());
    }
    final frame = overhang ? base.getBounds() : bounds;
    final width = height * frame.width / frame.height;
    return Semantics(
      label: 'Pisto',
      image: true,
      excludeSemantics: true,
      child: CustomPaint(
        size: Size(width, height),
        painter: _LogoPainter(
          base,
          color ?? Theme.of(context).colorScheme.onSurface,
          layers,
          frame,
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.path, this.color, this.layers, this.bounds);
  final Path path;
  final Color color;
  final List<(Path, Color)> layers;
  final Rect bounds;

  @override
  void paint(Canvas canvas, Size size) {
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
      );
    for (final (layer, tint) in layers) {
      canvas.drawPath(
        layer,
        Paint()
          ..color = tint
          ..isAntiAlias = true,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.path != path || old.color != color || !identical(old.layers, layers);
}

/// El logotipo por piezas, para animar la entrada: la p (con su ojo), el punto
/// de la i y el resto de las letras. Mismas coordenadas que [wordmarkPathData].
typedef BrandWordmarkParts = ({Path p, Path dot, Path rest});

final BrandWordmarkParts brandWordmarkParts = _splitWordmark();

BrandWordmarkParts _splitWordmark() {
  final contours = [
    for (final metric in _wordmark.computeMetrics())
      metric.extractPath(0, metric.length),
  ];
  // La p es el contorno más a la izquierda, y lo que cae dentro de él su ojo.
  final outer = contours.reduce(
    (a, b) => a.getBounds().left <= b.getBounds().left ? a : b,
  );
  final pBox = outer.getBounds();
  bool inP(Path contour) => pBox.contains(contour.getBounds().center);
  final others = contours.where((c) => !inP(c)).toList();
  // El punto de la i es la pieza suelta más pequeña.
  double area(Path c) => c.getBounds().width * c.getBounds().height;
  final dot = others.reduce((a, b) => area(a) <= area(b) ? a : b);
  Path join(Iterable<Path> pieces) {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final piece in pieces) {
      path.addPath(piece, Offset.zero);
    }
    return path;
  }

  return (
    p: join(contours.where(inP)),
    dot: join([dot]),
    rest: join(others.where((c) => !identical(c, dot))),
  );
}

/// Los accesorios de la temporada [id] sobre la p del logotipo o del isotipo.
List<(Path, Color)> brandSeasonLayersFor(String? id, {bool isotype = false}) =>
    (isotype ? _isotypeSeasons : _wordmarkSeasons)[id] ?? const [];
