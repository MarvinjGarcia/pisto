import 'package:flutter/material.dart';

import '../../core/brand/pisto_logo.dart' show parseBrandPath;
import '../../core/widgets/tinted_dot.dart';
import 'merchant.dart';

/// El logo de un comercio en un cuadro como el de las categorías: su silueta en
/// un solo color sobre un tinte de ese mismo color.
class MerchantDot extends StatelessWidget {
  const MerchantDot({super.key, required this.logo, this.size = 40});
  final MerchantLogo logo;
  final double size;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    // Decorativo, como el de las categorías: la nota ya dice el comercio.
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: TintedDot.box(logo.base(brightness), size),
        child: CustomPaint(painter: _LogoPainter(logo, logo.glyph(brightness))),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.logo, this.color);
  final MerchantLogo logo;
  final Color color;

  static final _paths = <MerchantLogo, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final path = _paths[logo] ??= parseBrandPath(logo.path)
      ..fillType = PathFillType.nonZero;
    canvas
      ..scale(size.width / 100)
      ..drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.logo != logo || old.color != color;
}
