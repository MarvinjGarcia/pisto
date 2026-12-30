import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/motion/flight.dart';
import '../../core/motion/skeleton.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/row_card.dart';
import '../categories/category.dart';
import '../categories/category_presentation.dart';
import '../merchants/note_dot.dart';
import 'movement_groups.dart';
import 'movement_repository.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/pressable.dart';

/// La categoría de un ingreso o gasto tal como se dibuja: la guardada, con icono
/// y color propuestos por nombre si le faltan. Transferencias y saldos
/// iniciales no tienen categoría y devuelven `null`.
Category? movementCategory(Movement movement, Map<String, Category> byId) {
  if (movement.kind != 'income' && movement.kind != 'expense') return null;
  final id = movement.data['category_id'] as String?;
  return presentedCategory(
    category: byId[id],
    name: movement.data['category_name'] as String? ?? 'Sin categoría',
    kind: movement.kind,
    id: id,
  );
}

/// Título de una fila: la nota si existe; si no, la categoría o el tipo.
String movementTitle(Movement movement) {
  if (movement.kind == 'opening_balance') return 'Saldo inicial';
  if (movement.note.trim().isNotEmpty) return movement.note.trim();
  if (movement.kind == 'transfer') return 'Transferencia';
  return movement.data['category_name'] as String? ?? 'Sin categoría';
}

/// Segunda línea: categoría (si el título es la nota) y cuenta; en una
/// transferencia, el recorrido «origen → destino».
///
/// Con [showAccount] en falso (listas compactas como Inicio) la cuenta se omite
/// cuando la categoría ya ocupa la línea; si no hay otra cosa que decir, se
/// muestra igual. Sin [showCategory] no se repite la de la pantalla en que se está.
/// Con [accountElsewhere] la fila ya la escribe en otro sitio
/// (bajo el importe) y aquí no se repite nunca, aunque la línea quede vacía.
String movementSubtitle(
  Movement movement, {
  bool showAccount = true,
  bool showCategory = true,
  bool accountElsewhere = false,
}) {
  final entries = movement.entries;
  if (movement.kind == 'transfer' && entries.length > 1) {
    final from = entries.firstWhere(
      (e) => BigInt.parse(e['amount_minor'].toString()).isNegative,
      orElse: () => entries.first,
    );
    final to = entries.firstWhere(
      (e) => !BigInt.parse(e['amount_minor'].toString()).isNegative,
      orElse: () => entries.last,
    );
    return '${from['account_name']} → ${to['account_name']}';
  }
  final account = entries.isEmpty ? null : entries.first['account_name'];
  final category = movement.data['category_name'] as String?;
  final noteIsTitle = movement.note.trim().isNotEmpty;
  final showsCategory = showCategory && noteIsTitle && category != null;
  return [
    if (showsCategory) category,
    if (!accountElsewhere && (showAccount || !showsCategory)) ?account,
    if (movement.cancelled) 'Anulado',
  ].join(' · ');
}

/// Importe, moneda y si lleva signo, para dibujarlo con `MoneyText`: lo mismo
/// que [movementAmount] pero en piezas. `null` si no hay apuntes.
(BigInt, String, bool)? movementMoney(Movement movement) {
  final entries = movement.entries;
  if (entries.isEmpty) return null;
  if (movement.kind == 'transfer') {
    final entry = entries.firstWhere(
      (e) => !BigInt.parse(e['amount_minor'].toString()).isNegative,
      orElse: () => entries.first,
    );
    return (
      BigInt.parse(entry['amount_minor'].toString()).abs(),
      entry['currency'] as String,
      false,
    );
  }
  final entry = entries.first;
  return (
    BigInt.parse(entry['amount_minor'].toString()),
    entry['currency'] as String,
    true,
  );
}

/// Importe de una fila, con signo en ingresos y gastos.
String movementAmount(Movement movement) {
  final entries = movement.entries;
  if (entries.isEmpty) return '';
  if (movement.kind == 'transfer') {
    final entry = entries.firstWhere(
      (e) => !BigInt.parse(e['amount_minor'].toString()).isNegative,
      orElse: () => entries.first,
    );
    return formatAmount(
      BigInt.parse(entry['amount_minor'].toString()).abs(),
      entry['currency'] as String,
    );
  }
  final entry = entries.first;
  return formatAmount(
    BigInt.parse(entry['amount_minor'].toString()),
    entry['currency'] as String,
    signed: true,
  );
}

/// Un trozo de la tarjeta blanca de un día: [top] redondea arriba (el
/// encabezado), [bottom] abajo y deja aire antes del día siguiente, y
/// [divider] traza la línea fina que separa un movimiento del anterior.
class DayCard extends StatelessWidget {
  const DayCard({
    super.key,
    required this.child,
    this.top = false,
    this.bottom = false,
    this.divider = false,
    this.topGap = true,
  });
  final Widget child;
  final bool top, bottom, divider;

  /// Aire antes de la tarjeta, para separarla del día anterior.
  final bool topGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const radius = Radius.circular(22);
    return Padding(
      padding: EdgeInsets.only(top: top && topGap ? 12 : 0),
      child: Material(
        color: theme.colorScheme.surfaceContainerLowest,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.vertical(
          top: top ? radius : Radius.zero,
          bottom: bottom ? radius : Radius.zero,
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: bottom ? 6 : 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (divider) const Divider(height: 1, indent: 66, endIndent: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class DayHeader extends StatelessWidget {
  const DayHeader({
    super.key,
    required this.group,
    this.inCard = false,
    this.complete = true,
  });
  final DayGroup group;

  /// Ya llegaron todos los movimientos de este día. Si aún faltan (están en la
  /// página siguiente) el neto sería otro, así que no se dice.
  final bool complete;

  /// Dentro de la tarjeta blanca del día: con margen a los lados y menos aire.
  final bool inCard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final hide = PrivacyScope.of(context).hideAmounts;
    // Con un solo movimiento el neto repetiría su importe: solo se muestra
    // cuando el día suma varios.
    final net = !complete || group.countedMovements < 2
        ? ''
        : group.net.entries
              .map(
                (e) => hide
                    ? maskedAmount
                    : formatAmount(e.value, e.key, signed: true),
              )
              .join(' · ');
    return Padding(
      padding: inCard
          ? const EdgeInsets.fromLTRB(14, 12, 14, 2)
          : const EdgeInsets.only(top: 18, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                dayLabel(group.day),
                style: theme.textTheme.labelLarge?.copyWith(color: muted),
              ),
            ),
          ),
          if (net.isNotEmpty)
            Text(
              net,
              style: theme.textTheme.bodySmall?.copyWith(
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}

/// El símbolo de lo que no lleva categoría: transferencias, saldos iniciales y
/// ajustes de saldo. `null` si lo suyo es su comercio o su categoría.
IconData? movementSymbol(Movement movement) => switch (movement.kind) {
  'transfer' => LucideIcons.arrowLeftRight,
  'opening_balance' => LucideIcons.flag,
  _ => isBalanceAdjustment(movement) ? LucideIcons.scale : null,
};

/// El icono de una fila: el logo de su comercio, la ficha de su categoría o, si
/// no la lleva, un cuadro neutro con su símbolo.
Widget movementLeading(
  BuildContext context,
  Movement movement,
  Category? category,
) {
  final symbol = movementSymbol(movement);
  return symbol == null
      ? NoteDot(note: movement.note, category: category)
      : _SymbolBox(symbol);
}

class _SymbolBox extends StatelessWidget {
  const _SymbolBox(this.symbol);
  final IconData symbol;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
      ),
      child: Icon(symbol, color: scheme.onSurfaceVariant),
    );
  }
}

/// Los ajustes de saldo de un día en una fila: cuántos son y cuánto suman. Al
/// tocarla se abre y salen uno por uno.
class AdjustmentsRow extends StatelessWidget {
  const AdjustmentsRow({
    super.key,
    required this.group,
    required this.open,
    required this.onTap,
    this.inset = 0,
  });
  final AdjustmentGroup group;
  final bool open;
  final VoidCallback onTap;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final net = privacy.hideAmounts
        ? maskedAmount
        : group.net.entries
              .map((e) => formatAmount(e.value, e.key, signed: true))
              .join(' · ');
    return Semantics(
      button: true,
      expanded: open,
      child: Sinks(
        scale: .97,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 8, horizontal: inset),
            child: Row(
              children: [
                const _SymbolBox(LucideIcons.scale),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ajustes de saldo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        group.caption,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // Pegado a la derecha, como los demás importes.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      net,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MovementRow extends StatelessWidget {
  const MovementRow({
    super.key,
    required this.movement,
    required this.category,
    required this.onTap,
    this.hideAmount = false,
    this.showAccount = true,
    this.showCategory = true,
    this.flightId,
    this.inset = 0,
    this.showDate = false,
    this.accountColors,
  });
  final Movement movement;
  final Category? category;
  final VoidCallback onTap;

  /// Marca el icono de la fila con este id, para que el detalle pueda salir
  /// volando desde él.
  final String? flightId;

  /// Oculta el importe («••••») aunque la preferencia general no lo oculte: lo usa
  /// Inicio cuando están ocultos los saldos y totales.
  final bool hideAmount;

  /// Escribe la cuenta en la segunda línea; Inicio la omite (la ve quien abre el
  /// movimiento) para que cada fila diga solo qué fue y de qué categoría.
  final bool showAccount;

  /// Escribe la categoría; sobra en la pantalla de esa categoría.
  final bool showCategory;

  /// Margen a los lados, dentro de una tarjeta; el toque sigue cubriendo todo
  /// el ancho.
  final double inset;

  /// La fecha al final del subtítulo («Hogar · 12 dic»), para listas que no
  /// van agrupadas por día.
  final bool showDate;

  /// El color de cada cuenta por id: con él la cuenta va bajo el importe, con
  /// un cuadrito de su color, y el subtítulo dice solo la categoría.
  final Map<String, Color>? accountColors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PistoColors.of(context);
    final entry = movement.entries.firstOrNull;
    final tagged =
        accountColors != null && movement.kind != 'transfer' && entry != null;
    final tagName = tagged ? entry['account_name'] as String? : null;
    final tagColor = tagged
        ? accountColors![entry['account_id']?.toString()]
        : null;
    final muted = theme.colorScheme.onSurfaceVariant;
    final income = movement.kind == 'income' && !movement.cancelled;
    final amountStyle = theme.textTheme.titleSmall?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: movement.cancelled
          ? muted
          : income
          ? colors.income
          : null,
      decoration: movement.cancelled ? TextDecoration.lineThrough : null,
    );
    final leading = movementLeading(context, movement, category);
    final subtitle = [
      movementSubtitle(
        movement,
        showAccount: showAccount,
        showCategory: showCategory,
        accountElsewhere: tagName != null,
      ),
      if (showDate) formatDay(movement.occurred),
    ].where((part) => part.isNotEmpty).join(' · ');
    // Con letra grande el importe va debajo: al lado no dejaría ver el nombre.
    final large = largeText(context);
    final figures = Column(
      crossAxisAlignment: large
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            hideAmount || PrivacyScope.of(context).hideAmounts
                ? maskedAmount
                : movementAmount(movement),
            style: amountStyle,
          ),
        ),
        if (tagName != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: tagColor ?? muted,
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    tagName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    return Sinks(
      scale: .97,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8, horizontal: inset),
          child: Row(
            children: [
              Opacity(
                opacity: movement.cancelled ? .5 : 1,
                child: flightId == null
                    ? leading
                    : FlightAnchor(id: flightId!, child: leading),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      movementTitle(movement),
                      maxLines: large ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        decoration: movement.cancelled
                            ? TextDecoration.lineThrough
                            : null,
                        color: movement.cancelled ? muted : null,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: large ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          color: muted,
                        ),
                      ),
                    if (large) figures,
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 10), figures],
            ],
          ),
        ),
      ),
    );
  }
}

/// Filas de carga con la forma de la lista, mientras llega la primera página:
/// la tarjeta blanca con su icono, nombre, detalle e importe.
class MovementSkeleton extends StatelessWidget {
  const MovementSkeleton({super.key, this.rows = 6});
  final int rows;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando movimientos',
    child: ExcludeSemantics(
      child: SkeletonPanel(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Column(
          children: [
            for (var i = 0; i < rows; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    const Skeleton(
                      width: 40,
                      height: 40,
                      radius: PistoTokens.radiusMd,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Skeleton(
                            width: 110 + (i % 3) * 30,
                            height: 14,
                            radius: 6,
                          ),
                          const SizedBox(height: 7),
                          Skeleton(
                            width: 70 + (i % 2) * 36,
                            height: 10,
                            radius: 6,
                          ),
                        ],
                      ),
                    ),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Skeleton(width: 70, height: 14, radius: 6),
                        SizedBox(height: 7),
                        Skeleton(width: 44, height: 10, radius: 4),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
