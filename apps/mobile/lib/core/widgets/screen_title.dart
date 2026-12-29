import 'package:flutter/material.dart';

import 'title_bar.dart';
import 'whole_words.dart';

/// Título de un módulo: dice dónde estás. Inicio no lo lleva (ahí manda el
/// saldo); las demás pantallas lo ponen arriba, a la izquierda, con una
/// aclaración opcional debajo y, si hace falta, una acción redonda a la derecha
/// (por ejemplo el «+» de Cuentas).
///
/// Es un encabezado semántico: los lectores de pantalla pueden saltar de uno a
/// otro.
///
/// Tamaño: 24 px (`headlineSmall`). Con 28 px el título pesaba más que el
/// contenido de la pantalla; así dice dónde estás sin competir con las cifras.
///
/// Con la barra superior:
/// - En las pestañas principales el título ya está en la barra
///   ([ScreenTitleHost]) y aquí no se dibuja.
/// - En una [PistoPage] se le pasa el texto a la barra, que lo repite en
///   pequeño cuando este se va al desplazarse.
class ScreenTitle extends StatefulWidget {
  const ScreenTitle(this.title, {super.key, this.subtitle, this.trailing});

  final String title;

  /// Una línea corta bajo el título; sin ella el encabezado queda compacto.
  final String? subtitle;

  /// Acción alineada a la derecha del título.
  final Widget? trailing;

  @override
  State<ScreenTitle> createState() => _ScreenTitleState();
}

class _ScreenTitleState extends State<ScreenTitle> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tellBar();
  }

  @override
  void didUpdateWidget(ScreenTitle old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title) _tellBar();
  }

  void _tellBar() {
    final bar = TitleBarScope.maybeOf(context);
    if (bar == null || bar.title.value == widget.title) return;
    // Fuera de la construcción: avisar a la barra la reconstruye a ella.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) bar.title.value = widget.title;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (ScreenTitleHost.hosts(context)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final title = widget.title;
    final hint = widget.subtitle;
    final trailing = widget.trailing;
    // En una página abierta encima (PistoPage) la flecha de volver va en la
    // misma línea que el título, no en una fila vacía de arriba.
    final back =
        TitleBarScope.maybeOf(context) != null &&
        (ModalRoute.of(context)?.canPop ?? false);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (back)
          Transform.translate(
            // El icono queda alineado con el margen de la pantalla.
            offset: const Offset(-8, 0),
            child: SizedBox(
              width: 36,
              height: 32,
              child: BackButton(
                style: IconButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(36, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: WholeWords(title, style: theme.textTheme.headlineSmall),
              ),
              if (hint != null) ...[
                const SizedBox(height: 4),
                Text(
                  hint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    );
  }
}
