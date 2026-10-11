import 'package:flutter/material.dart';

import '../motion/page_transitions.dart';
import 'semantic_colors.dart';
import 'tokens.g.dart';

/// Tema de Pisto: papel cálido y tinta, con el amarillo caléndula solo como
/// color de acción (botón principal, indicador de pestaña, botón «+»). No usa
/// `fromSeed`: cada color sale de `design/tokens.json`, que valida sus contrastes.
///
/// Como el amarillo de relleno no se lee como texto sobre papel, los textos y
/// enlaces de acción usan `actionText`, y los controles que Material pinta con
/// `primary` (progreso, foco, interruptores) se fijan aquí a tinta.
ThemeData pistoTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final p = dark ? PistoTokens.dark : PistoTokens.light;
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
  final text = base.textTheme.copyWith(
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

  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(PistoTokens.radiusMd + 3),
  );
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
        borderSide: BorderSide(color: color, width: width),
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
    extensions: [dark ? PistoColors.dark : PistoColors.light],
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
        side: BorderSide(color: p.line),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      border: field(p.lineStrong),
      enabledBorder: field(p.lineStrong),
      // El foco va en tinta, no en amarillo: el amarillo no se ve sobre papel.
      focusedBorder: field(p.text, 2),
      errorBorder: field(p.negative),
      focusedErrorBorder: field(p.negative, 2),
      disabledBorder: field(p.line),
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
      // El botón «+» de la barra es la acción principal: 64 en lugar de 56.
      sizeConstraints: const BoxConstraints.tightFor(width: 64, height: 64),
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusXl),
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
      showCheckmark: true,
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
      selectedColor: p.actionText,
      selectedTileColor: p.actionSoft,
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
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      rangeSelectionBackgroundColor: p.actionSoft,
    ),
  );
}
