import 'package:flutter/material.dart';

import '../brand/pisto_logo.dart';
import '../motion/page_transitions.dart';
import 'semantic_colors.dart';
import 'tokens.g.dart';

/// Radio del botón «+». Lo comparten el tema y el anillo de corte de la barra
/// inferior, para que las dos curvas sean concéntricas.
const double pistoFabRadius = 20;

/// Botón compacto: del ancho de su texto y algo más bajo. Para acciones dentro
/// de una pantalla o al pie de un formulario corto, donde un botón de lado a
/// lado pesa más que el contenido.
final ButtonStyle compactButtonStyle = ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
  visualDensity: VisualDensity.compact,
);
const double pistoFabSize = 56;

/// Tema de Pisto: papel cálido y tinta, con el amarillo caléndula solo como
/// color de acción (botón principal y botón «+»). La selección, en cambio, es de
/// tinta: chips, botones segmentados y la pestaña activa de la barra inferior. No
/// usa `fromSeed`: cada color sale de `design/tokens.json`, que valida sus contrastes.
///
/// Como el amarillo de relleno no se lee como texto sobre papel, los textos y
/// enlaces de acción usan `actionText`, y los controles que Material pinta con
/// `primary` (progreso, foco, interruptores) se fijan aquí a tinta.
///
/// [palette] son los colores del tema elegido (con la temporada aplicada, si
/// toca); sin él, los del tema por defecto. [inverse], los del modo contrario.
/// [season], el id de la temporada que se ve hoy, para vestir la marca.
ThemeData pistoTheme(
  Brightness brightness, {
  PistoPalette? palette,
  PistoPalette? inverse,
  String? season,
}) {
  final dark = brightness == Brightness.dark;
  final p = palette ?? (dark ? PistoTokens.dark : PistoTokens.light);
  final opposite = inverse ?? (dark ? PistoTokens.light : PistoTokens.dark);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.action,
    onPrimary: p.onAction,
    primaryContainer: p.actionSoft,
    onPrimaryContainer: p.text,
    secondary: p.text,
    onSecondary: p.bg,
    secondaryContainer: p.surfaceMuted,
    onSecondaryContainer: p.text,
    tertiary: p.actionText,
    onTertiary: p.bg,
    tertiaryContainer: p.actionSoft,
    onTertiaryContainer: p.text,
    error: p.negative,
    onError: dark ? p.bg : const Color(0xFFFFFFFF),
    errorContainer: Color.alphaBlend(
      p.negative.withValues(alpha: .14),
      p.surface,
    ),
    onErrorContainer: p.text,
    surface: p.bg,
    onSurface: p.text,
    onSurfaceVariant: p.textMuted,
    surfaceDim: p.bg,
    surfaceBright: p.surface,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surface,
    surfaceContainerHighest: p.surfaceMuted,
    outline: p.lineStrong,
    outlineVariant: p.line,
    shadow: const Color(0xFF000000),
    scrim: const Color(0xFF000000),
    inverseSurface: p.toastBg,
    onInverseSurface: p.toastText,
    inversePrimary: p.toastAction,
    surfaceTint: const Color(0x00000000),
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: PistoTokens.fontFamily,
  );
  final styled = base.textTheme.copyWith(
    headlineLarge: base.textTheme.headlineLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -.5,
    ),
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -.4,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -.2,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    ),
    titleSmall: base.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
    ),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
    ),
    labelMedium: base.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
    ),
    labelSmall: base.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w600,
    ),
  );
  // Cifras tabulares (todas del mismo ancho) en texto corrido, títulos y
  // etiquetas: los importes de una lista quedan alineados dígito a dígito. Sin
  // ellas, «1111» sale más estrecho que «8888». Los titulares grandes
  // quedan proporcionales, que es como mejor se ven.
  TextStyle? tabular(TextStyle? style) =>
      style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  final text = styled.copyWith(
    titleLarge: tabular(styled.titleLarge),
    titleMedium: tabular(styled.titleMedium),
    titleSmall: tabular(styled.titleSmall),
    bodyLarge: tabular(styled.bodyLarge),
    bodyMedium: tabular(styled.bodyMedium),
    bodySmall: tabular(styled.bodySmall),
    labelLarge: tabular(styled.labelLarge),
    labelMedium: tabular(styled.labelMedium),
    labelSmall: tabular(styled.labelSmall),
  );

  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(PistoTokens.radiusMd + 3),
  );
  // Campos rellenos: un fondo tonal de esquinas redondeadas, sin contorno. La
  // etiqueta flota dentro de la caja y, al enfocar o fallar, una línea fina de
  // tinta (o de rojo) marca el borde inferior.
  UnderlineInputBorder field([Color? line, double width = 2]) =>
      UnderlineInputBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
        borderSide: line == null
            ? BorderSide.none
            : BorderSide(color: line, width: width),
      );

  return base.copyWith(
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const PistoPageTransitionsBuilder(),
      },
    ),
    textTheme: text,
    extensions: [
      PistoColors(p, inversePalette: opposite),
      PistoBrandSeason(season),
    ],
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: p.text),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      // Tarjeta blanca sobre papel, sin contorno: se separa del fondo por tono.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? p.surfaceMuted.withValues(alpha: .5)
            : p.surfaceMuted,
      ),
      border: field(),
      enabledBorder: field(),
      // El foco va en tinta, no en amarillo: el amarillo no se ve sobre papel.
      focusedBorder: field(p.text),
      errorBorder: field(p.negative),
      focusedErrorBorder: field(p.negative),
      disabledBorder: field(),
      labelStyle: TextStyle(color: p.textMuted),
      floatingLabelStyle: TextStyle(color: p.text, fontWeight: FontWeight.w600),
      helperStyle: TextStyle(color: p.textMuted),
      errorStyle: TextStyle(color: p.negative),
      prefixIconColor: p.textMuted,
      suffixIconColor: p.textMuted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.action,
        foregroundColor: p.onAction,
        disabledBackgroundColor: p.surfaceMuted,
        disabledForegroundColor: p.textMuted,
        minimumSize: const Size(64, 48),
        shape: rounded,
        textStyle: text.labelLarge,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: p.action,
        foregroundColor: p.onAction,
        elevation: 0,
        minimumSize: const Size(64, 48),
        shape: rounded,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        side: BorderSide(color: p.text, width: 1.5),
        minimumSize: const Size(64, 48),
        shape: rounded,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.actionText,
        minimumSize: const Size(48, 44),
        textStyle: text.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: p.text),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.action,
      foregroundColor: p.onAction,
      sizeConstraints: const BoxConstraints.tightFor(
        width: pistoFabSize,
        height: pistoFabSize,
      ),
      // En oscuro el «+» no proyecta sombra (se vería como una mancha negra bajo
      // la barra): se distingue por su color y por el anillo que lo recorta.
      elevation: dark ? 0 : 3,
      focusElevation: dark ? 0 : 4,
      hoverElevation: dark ? 0 : 4,
      highlightElevation: dark ? 0 : 6,
      // Misma familia de curvas que la isla compacta y su píldora.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(pistoFabRadius),
      ),
    ),
    // Chips y botones segmentados: la selección es una píldora de tinta.
    chipTheme: ChipThemeData(
      backgroundColor: p.surface,
      selectedColor: p.text,
      disabledColor: p.surfaceMuted,
      checkmarkColor: p.bg,
      iconTheme: IconThemeData(color: p.text, size: 18),
      side: BorderSide(color: p.line),
      shape: const StadiumBorder(),
      // La selección ya es una píldora de tinta: la palomita sobra.
      showCheckmark: false,
      // El color se resuelve por estado a través de `color` (así lo lee el chip);
      // un `WidgetStateTextStyle` lo dejaría nulo y la píldora de tinta perdería el texto.
      labelStyle: (text.labelLarge ?? const TextStyle()).copyWith(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.bg : p.text,
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? p.text : p.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.bg : p.text,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: p.lineStrong)),
        textStyle: WidgetStatePropertyAll(text.labelLarge),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: p.surface,
      showDragHandle: false,
      dragHandleColor: p.lineStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PistoTokens.radiusXl),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusXl),
      ),
      titleTextStyle: text.titleLarge?.copyWith(color: p.text),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.toastBg,
      contentTextStyle: text.bodyMedium?.copyWith(
        color: p.toastText,
        fontWeight: FontWeight.w600,
      ),
      actionTextColor: p.toastAction,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
        side: BorderSide(color: p.line),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: p.toastBg,
        borderRadius: BorderRadius.circular(PistoTokens.radiusSm),
      ),
      textStyle: TextStyle(color: p.toastText, fontSize: 12.5),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.text,
      linearTrackColor: p.surfaceMuted,
      circularTrackColor: p.surfaceMuted,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.text,
      textColor: p.text,
      // Lo elegido va en tinta sobre un fondo tonal, como el resto de selecciones
      // (chips, barra inferior): el amarillo queda para la acción.
      selectedColor: p.text,
      selectedTileColor: p.surfaceMuted,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.onAction : p.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.action : p.surfaceMuted,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? p.action : p.lineStrong,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? p.action
            : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(p.onAction),
      side: BorderSide(color: p.lineStrong, width: 1.5),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.text,
      selectionColor: p.action.withValues(alpha: .35),
      selectionHandleColor: p.actionText,
    ),
    // Calendario en tinta y papel: el rango elegido es un tono suave y los
    // días de inicio y fin, círculos de tinta. El amarillo queda para «Guardar».
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      rangePickerBackgroundColor: p.bg,
      rangePickerSurfaceTintColor: Colors.transparent,
      rangePickerHeaderForegroundColor: p.text,
      rangeSelectionBackgroundColor: p.surfaceMuted,
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? p.text : null,
      ),
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? p.bg
            : states.contains(WidgetState.disabled)
            ? p.textMuted.withValues(alpha: .5)
            : p.text,
      ),
      todayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? p.bg : p.text,
      ),
      todayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? p.text : null,
      ),
      todayBorder: BorderSide(color: p.text),
    ),
  );
}
