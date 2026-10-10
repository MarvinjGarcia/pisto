// GENERADO por tools/design-tokens/build.mjs desde design/tokens.json. No editar a mano.
import 'dart:ui';

import 'package:flutter/animation.dart' show Cubic;

/// Colores de un tema (claro u oscuro) de Pisto.
class PistoPalette {
  const PistoPalette({
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.line,
    required this.lineStrong,
    required this.text,
    required this.textMuted,
    required this.action,
    required this.actionHover,
    required this.actionSoft,
    required this.actionText,
    required this.onAction,
    required this.income,
    required this.negative,
    required this.expense,
    required this.toastBg,
    required this.toastText,
    required this.toastAction,
  });
  final Color bg, surface, surfaceMuted, line, lineStrong, text, textMuted, action, actionHover, actionSoft, actionText, onAction, income, negative, expense, toastBg, toastText, toastAction;

  static PistoPalette lerp(PistoPalette a, PistoPalette b, double t) => PistoPalette(
    bg: Color.lerp(a.bg, b.bg, t)!,
    surface: Color.lerp(a.surface, b.surface, t)!,
    surfaceMuted: Color.lerp(a.surfaceMuted, b.surfaceMuted, t)!,
    line: Color.lerp(a.line, b.line, t)!,
    lineStrong: Color.lerp(a.lineStrong, b.lineStrong, t)!,
    text: Color.lerp(a.text, b.text, t)!,
    textMuted: Color.lerp(a.textMuted, b.textMuted, t)!,
    action: Color.lerp(a.action, b.action, t)!,
    actionHover: Color.lerp(a.actionHover, b.actionHover, t)!,
    actionSoft: Color.lerp(a.actionSoft, b.actionSoft, t)!,
    actionText: Color.lerp(a.actionText, b.actionText, t)!,
    onAction: Color.lerp(a.onAction, b.onAction, t)!,
    income: Color.lerp(a.income, b.income, t)!,
    negative: Color.lerp(a.negative, b.negative, t)!,
    expense: Color.lerp(a.expense, b.expense, t)!,
    toastBg: Color.lerp(a.toastBg, b.toastBg, t)!,
    toastText: Color.lerp(a.toastText, b.toastText, t)!,
    toastAction: Color.lerp(a.toastAction, b.toastAction, t)!,
  );
}

abstract final class PistoTokens {
  static const light = PistoPalette(
    bg: Color(0xFFF6F2EA),
    surface: Color(0xFFFFFDF8),
    surfaceMuted: Color(0xFFECE5D8),
    line: Color(0xFFDDD4C4),
    lineStrong: Color(0xFF8A8272),
    text: Color(0xFF1C1914),
    textMuted: Color(0xFF5B5446),
    action: Color(0xFFF2A81D),
    actionHover: Color(0xFFE39A0C),
    actionSoft: Color(0xFFF9E7BF),
    actionText: Color(0xFF7A4E00),
    onAction: Color(0xFF1C1914),
    income: Color(0xFF1D7A50),
    negative: Color(0xFFB8352A),
    expense: Color(0xFF3B352B),
    toastBg: Color(0xFF1C1914),
    toastText: Color(0xFFF6F2EA),
    toastAction: Color(0xFFF2A81D),
  );
  static const dark = PistoPalette(
    bg: Color(0xFF14110D),
    surface: Color(0xFF1D1A15),
    surfaceMuted: Color(0xFF2A261F),
    line: Color(0xFF3A352C),
    lineStrong: Color(0xFF8C8472),
    text: Color(0xFFF3EEE4),
    textMuted: Color(0xFFB5AC9B),
    action: Color(0xFFF5B53A),
    actionHover: Color(0xFFFFC454),
    actionSoft: Color(0xFF3A2E14),
    actionText: Color(0xFFF5B53A),
    onAction: Color(0xFF1C1914),
    income: Color(0xFF55C48C),
    negative: Color(0xFFFF8F80),
    expense: Color(0xFFE4DCCB),
    toastBg: Color(0xFFF3EEE4),
    toastText: Color(0xFF14110D),
    toastAction: Color(0xFF7A4E00),
  );

  /// Series de las gráficas por categoría (la mayor primero) y el gris de «Otras».
  static const chartLight = [Color(0xFFEB6834), Color(0xFF2A78D6), Color(0xFF1BAF7A), Color(0xFF4A3AA7), Color(0xFFE87BA4)];
  static const chartDark = [Color(0xFFD95926), Color(0xFF3987E5), Color(0xFF199E70), Color(0xFF9085E9), Color(0xFFD55181)];
  static const chartOtherLight = Color(0xFF8A8272);
  static const chartOtherDark = Color(0xFFA89F8C);

  /// Marca: el logo se dibuja en tinta sobre claro y en «claro» sobre oscuro.
  static const brandInk = Color(0xFF1C1914);
  static const brandPaper = Color(0xFFF6F2EA);
  static const brandLight = Color(0xFFF3EEE4);
  static const brandDarkBackground = Color(0xFF14110D);

  static const fontFamily = 'Figtree';
  static const radiusSm = 8.0;
  static const radiusMd = 12.0;
  static const radiusLg = 16.0;
  static const radiusXl = 22.0;
  static const radiusPill = 999.0;
  static const motionFast = Duration(milliseconds: 140);
  static const motionStandard = Duration(milliseconds: 240);
  static const motionSlow = Duration(milliseconds: 520);
  static const motionEase = Cubic(0.2, 0.8, 0.2, 1);
}
