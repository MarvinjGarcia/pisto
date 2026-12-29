import 'package:flutter/material.dart';

import 'marvs_paths.g.dart';
import 'pisto_logo.dart' show parseBrandPath;

final _name = parseBrandPath(marvsPathData);

/// «Desarrollado por» y la firma de quien hizo la app. Sigue su manual
/// (`design/brand/marvs`): en tinta sobre claro y en blanco sobre oscuro, nunca
/// en otro color, y con aire alrededor.
///
/// En la pantalla de arranque es un sello: solo el nombre, pequeño. Con [full],
/// en los créditos, va completa: Bony, el nombre y «SOFTWARE».
class MarvsSignature extends StatelessWidget {
  const MarvsSignature({super.key, this.full = false});
  final bool full;

  static const nameWidth = 80.0, fullWidth = 200.0;

  /// El lienzo de la firma completa en su SVG original.
  static const _fullCanvas = Size(773, 185);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final canvas = full ? _fullCanvas : const Size(marvsWidth, marvsHeight);
    final size = canvas * ((full ? fullWidth : nameWidth) / canvas.width);
    return Semantics(
      label: 'Desarrollado por marvs software',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Desarrollado por',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          // El margen libre del manual: media altura de la «m».
          SizedBox(height: 61 * size.width / canvas.width),
          if (full)
            Image.asset(
              'assets/marvs/principal-${dark ? 'oscuro' : 'claro'}.png',
              width: size.width,
              height: size.height,
              cacheWidth: (size.width * MediaQuery.devicePixelRatioOf(context))
                  .ceil(),
              filterQuality: FilterQuality.medium,
            )
          else
            CustomPaint(
              size: size,
              painter: _NamePainter(
                dark ? const Color(0xFFFFFFFF) : const Color(0xFF121212),
              ),
            ),
        ],
      ),
    );
  }
}

class _NamePainter extends CustomPainter {
  const _NamePainter(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / marvsWidth)
    ..drawPath(_name, Paint()..color = ink);

  @override
  bool shouldRepaint(_NamePainter old) => old.ink != ink;
}
