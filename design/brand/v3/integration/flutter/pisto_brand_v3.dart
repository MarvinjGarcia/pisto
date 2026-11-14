import 'dart:convert';

import 'package:flutter/material.dart';

import 'pisto_brand_data.g.dart';

enum PistoBrandSeason { none, patrio, navidad, verano }

PistoBrandSeason brandSeasonFromId(String? id) => switch (id) {
  'patrio' => PistoBrandSeason.patrio,
  'navidad' => PistoBrandSeason.navidad,
  'verano' => PistoBrandSeason.verano,
  _ => PistoBrandSeason.none,
};

final _data = jsonDecode(pistoV3Data) as Map<String, dynamic>;
final _cache = <String, Path>{};
final _layerCache = <(bool, PistoBrandSeason), List<_Layer>>{};

Path _parse(String data) => _cache.putIfAbsent(data, () {
  final tokens = RegExp(r'[A-Za-z]|-?\d*\.?\d+')
      .allMatches(data)
      .map((match) => match[0]!)
      .toList();
  final path = Path()..fillType = PathFillType.evenOdd;
  var i = 0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    final op = tokens[i++];
    switch (op) {
      case 'M':
        path.moveTo(next(), next());
      case 'L':
        path.lineTo(next(), next());
      case 'Q':
        final cx = next(), cy = next(), x = next(), y = next();
        path.quadraticBezierTo(cx, cy, x, y);
      case 'Z':
        path.close();
      default:
        throw FormatException('Unsupported Pisto v3 path command: $op');
    }
  }
  return path;
});

class _Layer {
  const _Layer(this.path, this.color);
  final Path path;
  final Color? color;
}

List<_Layer> _layers(bool isotype, PistoBrandSeason season) {
  final cached = _layerCache[(isotype, season)];
  if (cached != null) return cached;
  final result = <_Layer>[
    _Layer(_parse(_data[isotype ? 'p' : 'word'] as String), null),
  ];
  final raw = (_data['seasons'] as Map<String, dynamic>)[season.name];
  if (raw is List) {
    for (final entry in raw.cast<Map<String, dynamic>>()) {
      final path = _parse(entry['d'] as String);
      final hex = (entry['color'] as String).substring(1);
      result.add(
        _Layer(
          isotype ? path : path.shift(const Offset(0, 112)),
          Color(int.parse('FF$hex', radix: 16)),
        ),
      );
    }
  }
  _layerCache[(isotype, season)] = result;
  return result;
}

Rect _frame(bool isotype) {
  var rect = _parse(_data[isotype ? 'p' : 'word'] as String).getBounds();
  for (final season in PistoBrandSeason.values) {
    for (final layer in _layers(isotype, season)) {
      rect = rect.expandToInclude(layer.path.getBounds());
    }
  }
  return rect.inflate(2);
}

final _wordFrame = _frame(false), _pFrame = _frame(true);

/// D1 and its selected accessories, drawn as paths without fonts, images or SVG packages.
/// Pass the resolved season from ThemeController.season?.id, not the setting "auto".
class PistoBrandV3 extends StatelessWidget {
  const PistoBrandV3({
    super.key,
    this.height = 28,
    this.isotype = false,
    this.season = PistoBrandSeason.none,
    this.color,
    this.accessoryOpacity = 1,
  }) : assert(height > 0),
       assert(accessoryOpacity >= 0 && accessoryOpacity <= 1);

  final double height;
  final bool isotype;
  final PistoBrandSeason season;
  final Color? color;
  final double accessoryOpacity;

  @override
  Widget build(BuildContext context) {
    final frame = isotype ? _pFrame : _wordFrame;
    return Semantics(
      label: 'Pisto',
      image: true,
      excludeSemantics: true,
      child: CustomPaint(
        size: Size(height * frame.width / frame.height, height),
        painter: _BrandPainter(
          _layers(isotype, season),
          frame,
          color ?? Theme.of(context).colorScheme.onSurface,
          accessoryOpacity,
        ),
      ),
    );
  }
}

class _BrandPainter extends CustomPainter {
  const _BrandPainter(this.layers, this.frame, this.ink, this.opacity);
  final List<_Layer> layers;
  final Rect frame;
  final Color ink;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / frame.height;
    canvas
      ..save()
      ..scale(scale)
      ..translate(-frame.left, -frame.top);
    for (final layer in layers) {
      final base = layer.color == null;
      final color = layer.color ?? ink;
      canvas.drawPath(
        layer.path,
        Paint()
          ..color = base ? color : color.withValues(alpha: opacity)
          ..isAntiAlias = true,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BrandPainter oldDelegate) =>
      !identical(layers, oldDelegate.layers) ||
      ink != oldDelegate.ink ||
      opacity != oldDelegate.opacity;
}

/// Optional visual entrance only; it never delays navigation or loads data.
/// Do not stack this entrance with another splash animation around the same mark.
class PistoV3SplashMark extends StatelessWidget {
  const PistoV3SplashMark({
    super.key,
    this.height = 112,
    this.season = PistoBrandSeason.none,
  });
  final double height;
  final PistoBrandSeason season;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.scale(scale: .94 + .06 * value, child: child),
      ),
      child: PistoBrandV3(height: height, isotype: true, season: season),
    );
  }
}
