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

/// La familia del color de acción que cambia una temporada.
class PistoAccent {
  const PistoAccent({
    required this.action,
    required this.actionHover,
    required this.actionSoft,
    required this.actionText,
    required this.onAction,
    required this.toastAction,
  });
  final Color action, actionHover, actionSoft, actionText, onAction, toastAction;

  /// [palette] con esta familia de acción en lugar de la suya.
  PistoPalette apply(PistoPalette palette) => PistoPalette(
    bg: palette.bg,
    surface: palette.surface,
    surfaceMuted: palette.surfaceMuted,
    line: palette.line,
    lineStrong: palette.lineStrong,
    text: palette.text,
    textMuted: palette.textMuted,
    action: action,
    actionHover: actionHover,
    actionSoft: actionSoft,
    actionText: actionText,
    onAction: onAction,
    income: palette.income,
    negative: palette.negative,
    expense: palette.expense,
    toastBg: palette.toastBg,
    toastText: palette.toastText,
    toastAction: toastAction,
  );
}

/// Un tema: los mismos papeles de color, en claro y en oscuro.
class PistoThemeTokens {
  const PistoThemeTokens({
    required this.id,
    required this.name,
    required this.description,
    required this.light,
    required this.dark,
  });
  final String id, name, description;
  final PistoPalette light, dark;
}

/// Una temporada: cuándo se activa y qué acento pone sobre el tema elegido.
/// O tiene fechas fijas (de [fromMonth]/[fromDay] a [toMonth]/[toDay], que
/// pueden cruzar el año), o va con la Pascua ([easterBefore] días antes y
/// [easterAfter] después del Domingo de Resurrección).
class PistoSeasonTokens {
  const PistoSeasonTokens({
    required this.id,
    required this.name,
    required this.description,
    required this.light,
    required this.dark,
    this.fromMonth,
    this.fromDay,
    this.toMonth,
    this.toDay,
    this.easterBefore,
    this.easterAfter,
  });
  final String id, name, description;
  final PistoAccent light, dark;
  final int? fromMonth, fromDay, toMonth, toDay, easterBefore, easterAfter;
}

abstract final class PistoTokens {
  /// El tema por defecto (papel).
  static const light = PistoPalette(
    bg: Color(0xFFF6F3EE),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFEFEAE2),
    line: Color(0xFFE7E1D6),
    lineStrong: Color(0xFF8A8272),
    text: Color(0xFF2A2724),
    textMuted: Color(0xFF6B655C),
    action: Color(0xFFF2B33D),
    actionHover: Color(0xFFDE9E26),
    actionSoft: Color(0xFFFCEBC8),
    actionText: Color(0xFF7A4E00),
    onAction: Color(0xFF2A2724),
    income: Color(0xFF1F7A44),
    negative: Color(0xFFB3261E),
    expense: Color(0xFF2A2724),
    toastBg: Color(0xFF2A2724),
    toastText: Color(0xFFF6F3EE),
    toastAction: Color(0xFFF2B33D),
  );
  static const dark = PistoPalette(
    bg: Color(0xFF16140F),
    surface: Color(0xFF22201B),
    surfaceMuted: Color(0xFF2C2924),
    line: Color(0xFF3A362F),
    lineStrong: Color(0xFF8C8472),
    text: Color(0xFFF3EEE4),
    textMuted: Color(0xFFADA597),
    action: Color(0xFFF5B94A),
    actionHover: Color(0xFFFFC85F),
    actionSoft: Color(0xFF3A2E14),
    actionText: Color(0xFFF5B94A),
    onAction: Color(0xFF2A2724),
    income: Color(0xFF6FD39A),
    negative: Color(0xFFFF8F80),
    expense: Color(0xFFE4DCCB),
    toastBg: Color(0xFFF3EEE4),
    toastText: Color(0xFF16140F),
    toastAction: Color(0xFF7A4E00),
  );

  static const defaultTheme = 'papel';

  /// Los temas, en el orden en que se ofrecen.
  static const themes = <PistoThemeTokens>[
    PistoThemeTokens(
      id: 'papel',
      name: 'Papel',
      description: 'Papel claro y tinta cálida, con caléndula solo para actuar.',
      light: PistoPalette(
        bg: Color(0xFFF6F3EE),
        surface: Color(0xFFFFFFFF),
        surfaceMuted: Color(0xFFEFEAE2),
        line: Color(0xFFE7E1D6),
        lineStrong: Color(0xFF8A8272),
        text: Color(0xFF2A2724),
        textMuted: Color(0xFF6B655C),
        action: Color(0xFFF2B33D),
        actionHover: Color(0xFFDE9E26),
        actionSoft: Color(0xFFFCEBC8),
        actionText: Color(0xFF7A4E00),
        onAction: Color(0xFF2A2724),
        income: Color(0xFF1F7A44),
        negative: Color(0xFFB3261E),
        expense: Color(0xFF2A2724),
        toastBg: Color(0xFF2A2724),
        toastText: Color(0xFFF6F3EE),
        toastAction: Color(0xFFF2B33D),
      ),
      dark: PistoPalette(
        bg: Color(0xFF16140F),
        surface: Color(0xFF22201B),
        surfaceMuted: Color(0xFF2C2924),
        line: Color(0xFF3A362F),
        lineStrong: Color(0xFF8C8472),
        text: Color(0xFFF3EEE4),
        textMuted: Color(0xFFADA597),
        action: Color(0xFFF5B94A),
        actionHover: Color(0xFFFFC85F),
        actionSoft: Color(0xFF3A2E14),
        actionText: Color(0xFFF5B94A),
        onAction: Color(0xFF2A2724),
        income: Color(0xFF6FD39A),
        negative: Color(0xFFFF8F80),
        expense: Color(0xFFE4DCCB),
        toastBg: Color(0xFFF3EEE4),
        toastText: Color(0xFF16140F),
        toastAction: Color(0xFF7A4E00),
      ),
    ),
    PistoThemeTokens(
      id: 'grafito',
      name: 'Grafito',
      description: 'Grises fríos y azul acero: sobrio, de oficina.',
      light: PistoPalette(
        bg: Color(0xFFF2F3F5),
        surface: Color(0xFFFFFFFF),
        surfaceMuted: Color(0xFFE4E7EB),
        line: Color(0xFFD3D8DF),
        lineStrong: Color(0xFF767E8C),
        text: Color(0xFF16191E),
        textMuted: Color(0xFF4D5562),
        action: Color(0xFF4C8DFF),
        actionHover: Color(0xFF3B7BEE),
        actionSoft: Color(0xFFDCE8FF),
        actionText: Color(0xFF1E57C2),
        onAction: Color(0xFF0E1116),
        income: Color(0xFF157347),
        negative: Color(0xFFB4291F),
        expense: Color(0xFF2E333B),
        toastBg: Color(0xFF16191E),
        toastText: Color(0xFFF2F3F5),
        toastAction: Color(0xFF7FB0FF),
      ),
      dark: PistoPalette(
        bg: Color(0xFF0F1114),
        surface: Color(0xFF171A1F),
        surfaceMuted: Color(0xFF21252B),
        line: Color(0xFF2E333A),
        lineStrong: Color(0xFF858D99),
        text: Color(0xFFEDEFF2),
        textMuted: Color(0xFFA8AFBA),
        action: Color(0xFF6EA3FF),
        actionHover: Color(0xFF8AB5FF),
        actionSoft: Color(0xFF1A2A45),
        actionText: Color(0xFF7FB0FF),
        onAction: Color(0xFF0E1116),
        income: Color(0xFF4FC38A),
        negative: Color(0xFFFF8F80),
        expense: Color(0xFFDDE1E6),
        toastBg: Color(0xFFEDEFF2),
        toastText: Color(0xFF0F1114),
        toastAction: Color(0xFF1E57C2),
      ),
    ),
    PistoThemeTokens(
      id: 'bosque',
      name: 'Bosque',
      description: 'Verde profundo y salvia, con cobre para actuar.',
      light: PistoPalette(
        bg: Color(0xFFEEF2EC),
        surface: Color(0xFFFAFCF8),
        surfaceMuted: Color(0xFFDFE7DB),
        line: Color(0xFFCCD7C7),
        lineStrong: Color(0xFF6A7966),
        text: Color(0xFF13201A),
        textMuted: Color(0xFF45574B),
        action: Color(0xFFC9773B),
        actionHover: Color(0xFFD58A52),
        actionSoft: Color(0xFFF4DFCD),
        actionText: Color(0xFF844619),
        onAction: Color(0xFF13201A),
        income: Color(0xFF1B6E45),
        negative: Color(0xFFB23B2E),
        expense: Color(0xFF2F3A33),
        toastBg: Color(0xFF13201A),
        toastText: Color(0xFFEEF2EC),
        toastAction: Color(0xFFE59A5E),
      ),
      dark: PistoPalette(
        bg: Color(0xFF0E1612),
        surface: Color(0xFF16201B),
        surfaceMuted: Color(0xFF1F2B25),
        line: Color(0xFF2C3A33),
        lineStrong: Color(0xFF7E8F84),
        text: Color(0xFFE8EFE9),
        textMuted: Color(0xFFA9B8AE),
        action: Color(0xFFE08A4C),
        actionHover: Color(0xFFF09C5F),
        actionSoft: Color(0xFF3A2616),
        actionText: Color(0xFFE89A62),
        onAction: Color(0xFF13201A),
        income: Color(0xFF5CC793),
        negative: Color(0xFFFF8F80),
        expense: Color(0xFFDCE5DE),
        toastBg: Color(0xFFE8EFE9),
        toastText: Color(0xFF0E1612),
        toastAction: Color(0xFF844619),
      ),
    ),
  ];

  /// Las temporadas que se activan solas por fecha.
  static const seasons = <PistoSeasonTokens>[
    PistoSeasonTokens(
      id: 'patrio',
      name: 'Septiembre patrio',
      description: 'Azul turquesa, como la bandera.',
      fromMonth: 9,
      fromDay: 1,
      toMonth: 9,
      toDay: 30,
      light: PistoAccent(
        action: Color(0xFF22B8D6),
        actionHover: Color(0xFF12A5C3),
        actionSoft: Color(0xFFD3F1F7),
        actionText: Color(0xFF0A5D70),
        onAction: Color(0xFF0B1A1F),
        toastAction: Color(0xFF5FD3EA),
      ),
      dark: PistoAccent(
        action: Color(0xFF3CC7E2),
        actionHover: Color(0xFF5ED4EA),
        actionSoft: Color(0xFF0E3540),
        actionText: Color(0xFF5FD3EA),
        onAction: Color(0xFF0B1A1F),
        toastAction: Color(0xFF0A5D70),
      ),
    ),
    PistoSeasonTokens(
      id: 'navidad',
      name: 'Navidad',
      description: 'Dorado para actuar y verde pino en los enlaces.',
      fromMonth: 12,
      fromDay: 1,
      toMonth: 1,
      toDay: 6,
      light: PistoAccent(
        action: Color(0xFFE2B341),
        actionHover: Color(0xFFD1A12E),
        actionSoft: Color(0xFFDCEBDD),
        actionText: Color(0xFF1F5C3A),
        onAction: Color(0xFF16120A),
        toastAction: Color(0xFFEDC35A),
      ),
      dark: PistoAccent(
        action: Color(0xFFEDC35A),
        actionHover: Color(0xFFF5D276),
        actionSoft: Color(0xFF173524),
        actionText: Color(0xFF8FD3A8),
        onAction: Color(0xFF16120A),
        toastAction: Color(0xFF1F5C3A),
      ),
    ),
    PistoSeasonTokens(
      id: 'verano',
      name: 'Semana Santa y verano',
      description: 'Coral de atardecer y arena.',
      easterBefore: 14,
      easterAfter: 7,
      light: PistoAccent(
        action: Color(0xFFFF8A6B),
        actionHover: Color(0xFFF27556),
        actionSoft: Color(0xFFFFE3D9),
        actionText: Color(0xFF8A4B12),
        onAction: Color(0xFF1F120D),
        toastAction: Color(0xFFFFA88F),
      ),
      dark: PistoAccent(
        action: Color(0xFFFF9A7E),
        actionHover: Color(0xFFFFB098),
        actionSoft: Color(0xFF3F2219),
        actionText: Color(0xFFFFB797),
        onAction: Color(0xFF1F120D),
        toastAction: Color(0xFF8A4B12),
      ),
    ),
  ];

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

  static const fontFamily = 'Gabarito';
  static const radiusSm = 8.0;
  static const radiusMd = 12.0;
  static const radiusLg = 20.0;
  static const radiusXl = 24.0;
  static const radiusPill = 999.0;
  static const motionFast = Duration(milliseconds: 140);
  static const motionStandard = Duration(milliseconds: 240);
  static const motionSlow = Duration(milliseconds: 520);
  static const motionEase = Cubic(0.2, 0.8, 0.2, 1);
}
