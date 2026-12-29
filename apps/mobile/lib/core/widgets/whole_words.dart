import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'row_card.dart';

/// Un título que baja de línea entre palabras, nunca a mitad de una: con letra
/// muy grande, si la palabra más larga no cabe («Categ-orías»), se encoge lo
/// justo para que quepa entera.
class WholeWords extends StatelessWidget {
  const WholeWords(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (!largeText(context)) return Text(text, style: style);
    final merged = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        var longest = 0.0;
        for (final word in text.split(RegExp(r'\s+'))) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: merged),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          longest = math.max(longest, painter.width);
          painter.dispose();
        }
        // Medio punto de holgura: al redondear, la última letra caería abajo.
        final room = box.maxWidth - .5;
        final shrink = longest > room && room > 0 ? room / longest : 1.0;
        final size = merged.fontSize ?? 14;
        return Text(text, style: merged.copyWith(fontSize: size * shrink));
      },
    );
  }
}
