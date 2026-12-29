import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/motion/skeleton.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/pressable.dart';

/// Cuánto suman los movimientos: los del mes, con la lista entera a la vista, o
/// los que cumplen los filtros puestos. Salen de los totales del servidor, no de
/// lo que se haya cargado al deslizar. Es texto suelto, sin caja, alineado con
/// lo que llevan dentro las tarjetas de los días.
///
/// Las transferencias no suman (el dinero solo cambió de cuenta): si no hay ni
/// gastos ni ingresos, solo se dice cuántos son.
class MovementTotals extends StatelessWidget {
  const MovementTotals({
    super.key,
    required this.count,
    required this.summary,
    required this.currency,
    this.title,
    this.onTap,
    this.onClear,
  });

  final int count;

  /// Lo que devuelve la API: una fila por moneda, con lo que entró y salió.
  final List<Map<String, dynamic>> summary;

  /// La moneda del espacio, que va primero.
  final String currency;

  /// De qué son los totales («Diciembre»).
  final String? title;

  /// Tocar la franja (ver solo ese mes).
  final VoidCallback? onTap;

  /// «Quitar filtros».
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final privacy = PrivacyScope.of(context);
    final rows = [
      ...summary.where((row) => row['currency'] == currency),
      ...summary.where((row) => row['currency'] != currency),
    ];
    String amounts(String key) => [
      for (final row in rows)
        if (BigInt.parse(row[key].toString()) != BigInt.zero)
          privacy.summary(
            BigInt.parse(row[key].toString()),
            row['currency'] as String,
          ),
    ].join(' · ');
    final spent = amounts('expense_minor'), earned = amounts('income_minor');
    final soft = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final strong = theme.textTheme.titleSmall?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget flow(String label, String amount, [Color? color]) => Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$label ', style: soft),
          TextSpan(
            text: amount,
            style: strong?.copyWith(color: color),
          ),
        ],
      ),
    );
    final flows = [
      if (spent.isNotEmpty) flow('Salió', spent),
      if (earned.isNotEmpty)
        flow('Entró', earned, PistoColors.of(context).income),
    ];
    final many = switch (count) {
      0 => 'Sin movimientos',
      1 => '1 movimiento',
      _ => '${formatCount(count)} movimientos',
    };
    final clear = onClear;
    // Siempre dos renglones a la izquierda y hasta dos a la derecha: con filtros
    // o sin ellos la franja mide lo mismo y la lista no se mueve.
    final heading = Padding(
      padding: const EdgeInsets.fromLTRB(_inset, 2, 12, 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title ?? many, style: strong),
          if (title != null)
            Text(many, style: soft)
          else if (clear != null)
            Text(
              'Quitar filtros',
              style: soft?.copyWith(
                color: PistoColors.of(context).actionText,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
    final tap = onTap;
    Widget tappable(Widget child) => tap == null
        ? child
        : Semantics(
            button: true,
            hint: 'Ver solo estos movimientos',
            child: Sinks(
              scale: .97,
              child: InkWell(onTap: tap, child: child),
            ),
          );
    // Aparte del resto de la cabecera: si no, el lector de pantalla junta los
    // importes con el campo de búsqueda.
    return Semantics(
      container: true,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: tappable(
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: _minHeight),
            alignment: Alignment.center,
            child: SizedBox(
              width: double.infinity,
              // Con letra grande lo de la derecha baja de renglón.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (clear == null)
                    heading
                  else
                    // Aparte de los importes: el lector de pantalla lo anuncia
                    // como el botón que es.
                    Semantics(
                      container: true,
                      button: true,
                      child: Sinks(
                        scale: .97,
                        child: InkWell(onTap: clear, child: heading),
                      ),
                    ),
                  if (flows.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(_inset, 2, _inset, 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: flows,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Lo que piden dos renglones de importes, para medir siempre lo mismo.
  static const _minHeight = 48.0, _inset = 14.0;

  /// El hueco mientras llegan los totales: la lista no salta.
  static Widget skeleton() => Builder(
    builder: (context) => SizedBox(
      height: MediaQuery.textScalerOf(context)
          .scale(_minHeight)
          .clamp(_minHeight, _minHeight * 2),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: _inset),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Skeleton(width: 92, height: 14, radius: 7),
            Skeleton(width: 128, height: 14, radius: 7),
          ],
        ),
      ),
    ),
  );
}
