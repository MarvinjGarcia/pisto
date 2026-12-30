import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/motion/flight.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/pisto_loader.dart';
import '../accounts/account_style.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../merchants/merchant.dart';
import '../merchants/note_dot.dart';
import '../workspaces/finance_repository.dart';
import 'movement_groups.dart' show isBalanceAdjustment;
import 'movement_repository.dart';
import 'movement_row.dart';
import '../../core/motion/sheets.dart';
import '../../core/widgets/pressable.dart';

/// Abre el recibo de un movimiento. Lo usan Movimientos e Inicio: qué pasa al
/// corregir, anular, restaurar o ver los cambios lo decide quien lo abre (cada
/// lista se actualiza a su manera); la hoja ya se cerró cuando se avisa.
///
/// [flightId] es la marca del icono en la fila tocada: desde ahí vuela al recibo.
///
/// [onRepeat] abre el registro con los mismos datos. [onCategory] y [onAccount]
/// son para quien puede filtrar una lista: con ellos, la categoría y las cuentas
/// se tocan para ver solo sus movimientos ([filteredAccount] ya lo está y no se
/// ofrece).
Future<void> showMovementDetail(
  BuildContext context, {
  required Movement movement,
  required Category? category,
  required List<Account> accounts,
  required bool canWrite,
  required String flightId,
  required VoidCallback onCorrect,
  required VoidCallback onCancel,
  required VoidCallback onRestore,
  required VoidCallback onChanges,
  VoidCallback? onRepeat,
  VoidCallback? onCategory,
  ValueChanged<String>? onAccount,
  String? filteredAccount,
}) {
  final from = FlightAnchor.rectOf(flightId);
  // Si va a volar, el icono del recibo empieza oculto: lo trae el vuelo.
  final flying = ValueNotifier(from != null && !reduceMotion(context));
  final target = GlobalKey();
  if (flying.value) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      flyBetween(
        context: context,
        from: from!,
        target: target,
        flying: flying,
        child: movementLeading(context, movement, category),
      );
    });
  }
  // El saldo inicial no se corrige aquí: se ajusta desde la cuenta.
  final editable = canWrite && movement.kind != 'opening_balance';
  return showPistoSheet<void>(
    sheetAnimationStyle: AnimationStyle(
      duration: motionDuration(context, const Duration(milliseconds: 200)),
      reverseDuration: motionDuration(
        context,
        const Duration(milliseconds: 180),
      ),
    ),
    context: context,
    isScrollControlled: true,
    // El tirador va dentro del encabezado teñido; el recorte redondea sus
    // esquinas con las de la hoja.
    showDragHandle: false,
    clipBehavior: Clip.antiAlias,
    builder: (sheet) {
      VoidCallback closing(VoidCallback then) => () {
        Navigator.pop(sheet);
        then();
      };
      return _Receipt(
        movement: movement,
        category: category,
        accounts: {for (final account in accounts) account.id: account},
        flying: flying,
        iconKey: target,
        canEdit: editable && !movement.cancelled,
        canRestore: editable && movement.cancelled,
        onRestore: closing(onRestore),
        onCorrect: closing(onCorrect),
        onCancel: closing(onCancel),
        onChanges: closing(onChanges),
        // Un ajuste de saldo no se repite: se vuelve a ajustar la cuenta.
        onRepeat: onRepeat == null || isBalanceAdjustment(movement)
            ? null
            : closing(onRepeat),
        onCategory: onCategory == null ? null : closing(onCategory),
        onAccount: onAccount == null
            ? null
            : (id) =>
                  id == filteredAccount ? null : closing(() => onAccount(id)),
      );
    },
  );
}

/// Anular desde el recibo pide confirmación.
Future<bool> confirmCancelMovement(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Anular movimiento'),
        content: const Text(
          'Los saldos vuelven a como estaban antes. El movimiento se queda en el historial.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Anular'),
          ),
        ],
      ),
    ) ??
    false;

/// «Movimiento anulado», con «Deshacer».
void offerMovementUndo(BuildContext context, VoidCallback onUndo) =>
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Movimiento anulado'),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: 'Deshacer', onPressed: onUndo),
        ),
      );

/// Lo que se le dice a la persona si falla leer o cambiar un movimiento.
String movementErrorText(Object error) => error is ApiException
    ? error.message
    : 'No pudimos cargar o actualizar los movimientos.';

/// Por qué no se pudo restaurar un movimiento anulado.
String restoreFailure(Object error) =>
    error is ApiException && error.status == 400
    ? 'No pudimos restaurarlo porque su cuenta está archivada. Restáurala desde Cuentas.'
    : 'No pudimos deshacer la anulación. Revisa la lista antes de reintentar.';

/// Las correcciones y anulaciones de un movimiento.
Future<void> showMovementRevisions(
  BuildContext context, {
  required MovementRepository repository,
  required String workspaceId,
  required Movement movement,
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Historial de cambios'),
    content: SizedBox(
      width: 440,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: repository.revisions(workspaceId, movement.id),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(movementErrorText(snapshot.error!));
          }
          if (!snapshot.hasData) {
            return const SizedBox(
              height: 60,
              child: Center(child: PistoLoader()),
            );
          }
          final revisions = snapshot.data!;
          if (revisions.isEmpty) {
            return const Text('Sin correcciones ni anulaciones.');
          }
          final privacy = PrivacyScope.of(context);
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: revisions.map((revision) {
                final data = revision['snapshot'] as Map<String, dynamic>;
                return ListTile(
                  title: Text(switch (revision['action']) {
                    'cancel' => 'Anulación',
                    'restore' => 'Restauración',
                    _ => 'Corrección',
                  }),
                  subtitle: Text(
                    '${formatDateTime(DateTime.parse(revision['created_at'] as String).toLocal())}\nFecha anterior: ${formatDateTime(DateTime.parse(data['occurred_at'] as String).toLocal())}\n${data['note'] ?? ''}\n${(data['entries'] as List).map((entry) => privacy.amount(BigInt.parse(entry['amount_minor'].toString()), entry['currency'] as String)).join(' · ')}',
                  ),
                );
              }).toList(),
            ),
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cerrar'),
      ),
    ],
  ),
);

/// El detalle de un movimiento, como un recibo: arriba, sobre un tinte del color
/// de su comercio o su categoría, el icono, el importe grande y qué fue; una línea punteada; y
/// debajo los datos, con la cuenta en su color de tarjeta. Al abrirse, el icono
/// aparece con un pequeño rebote y el importe cuenta hasta su valor.
class _Receipt extends StatelessWidget {
  const _Receipt({
    required this.movement,
    required this.category,
    required this.accounts,
    required this.flying,
    required this.iconKey,
    required this.canEdit,
    required this.canRestore,
    required this.onCorrect,
    required this.onCancel,
    required this.onRestore,
    required this.onChanges,
    required this.onRepeat,
    required this.onCategory,
    required this.onAccount,
  });
  final Movement movement;
  final Category? category;
  final Map<String, Account> accounts;

  /// Mientras el icono vuela desde la fila, el del recibo no se dibuja.
  final ValueListenable<bool> flying;

  /// Dónde aterriza el vuelo.
  final GlobalKey iconKey;
  final bool canEdit, canRestore;
  final VoidCallback onCorrect, onCancel, onRestore, onChanges;
  final VoidCallback? onRepeat, onCategory;

  /// Qué hace tocar una cuenta; `null` si con esa no hay nada que filtrar.
  final VoidCallback? Function(String id)? onAccount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final colors = PistoColors.of(context);
    final entries = movement.entries;
    Map<String, dynamic>? entry(bool negative) => entries.isEmpty
        ? null
        : entries.firstWhere(
            (e) =>
                BigInt.parse(e['amount_minor'].toString()).isNegative ==
                negative,
            orElse: () => entries.first,
          );
    Widget accountValue(Map<String, dynamic>? source) {
      final name = (source?['account_name'] ?? '').toString();
      final account = accounts[source?['account_id']];
      if (account == null) return Text(name);
      return Row(
        children: [
          // La cuenta en miniatura, con el color de su tarjeta.
          Container(
            width: 22,
            height: 15,
            decoration: BoxDecoration(
              color: accountDisplayColor(account.kind, account.color),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(child: Text(name)),
        ],
      );
    }

    Widget line(String label, Widget value, {VoidCallback? onTap}) {
      final row = Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 96,
              child: Text(label, style: TextStyle(color: muted)),
            ),
            Expanded(child: value),
            if (onTap != null)
              Icon(LucideIcons.chevronRight, size: 18, color: muted),
          ],
        ),
      );
      if (onTap == null) return row;
      return Semantics(
        button: true,
        hint: 'Ver solo sus movimientos',
        child: Sinks(
          child: InkWell(
            key: ValueKey('receipt:$label'),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: row,
            ),
          ),
        ),
      );
    }

    Widget accountLine(String label, Map<String, dynamic>? source) {
      final id = source?['account_id'] as String?;
      return line(
        label,
        accountValue(source),
        onTap: id == null ? null : onAccount?.call(id),
      );
    }

    final lines = <Widget>[
      line('Tipo', Text(movementNames[movement.kind] ?? movement.kind)),
      if (movement.data['category_name'] != null)
        line(
          'Categoría',
          Row(
            children: [
              CategoryDot(category: category, size: 20),
              const SizedBox(width: 8),
              Flexible(child: Text(movement.data['category_name'] as String)),
            ],
          ),
          onTap: onCategory,
        ),
      if (movement.kind == 'transfer') ...[
        accountLine('Origen', entry(true)),
        accountLine('Destino', entry(false)),
      ] else if (entries.isNotEmpty)
        accountLine('Cuenta', entry(true)),
      line('Fecha', Text(formatDateTime(movement.occurred))),
      // Si la nota ya es el título de arriba, no se repite aquí.
      if (movement.note.trim().isNotEmpty &&
          movement.note.trim() != movementTitle(movement))
        line('Nota', Text(movement.note)),
      if (movement.cancelled) line('Estado', const Text('Anulado')),
    ];
    // El importe lleva el color de su signo: verde si entra, tinta si sale.
    final amountColor = movement.cancelled
        ? muted
        : movement.kind == 'income'
        ? colors.income
        : scheme.onSurface;
    final money = movementMoney(movement);
    final symbol = movementSymbol(movement);
    final repeat = onRepeat;
    final logo = symbol == null
        ? (merchantOf(movement.note) ?? merchantOfCategory(category))?.logo
        : null;
    final tone = movement.cancelled || (category == null && logo == null)
        ? scheme.outline
        : logo != null
        ? logo.base(theme.brightness)
        : categoryColor(category!.color);
    final tint = Color.alphaBlend(
      tone.withValues(alpha: theme.brightness == Brightness.dark ? .16 : .10),
      scheme.surface,
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: tint,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
                child: Column(
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.outline.withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _PopIn(
                      flying: flying,
                      landingKey: iconKey,
                      child: symbol == null
                          ? NoteDot(
                              note: movement.note,
                              category: category,
                              size: 56,
                            )
                          : Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(symbol, color: muted),
                            ),
                    ),
                    const SizedBox(height: 14),
                    if (money != null)
                      MoneyText(
                        money.$1,
                        money.$2,
                        signed: money.$3,
                        size: 40,
                        weight: FontWeight.w800,
                        color: amountColor,
                        hidden: PrivacyScope.of(context).hideAmounts,
                        countOnAppear: true,
                        alignment: Alignment.center,
                        decoration: movement.cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    const SizedBox(height: 4),
                    Text(
                      movementTitle(movement),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
            // El corte del recibo.
            SizedBox(
              height: 1,
              child: CustomPaint(painter: _DashedLine(scheme.outlineVariant)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, item) in lines.indexed) ...[
                    if (index > 0) const Divider(height: 1),
                    item,
                  ],
                  const SizedBox(height: 16),
                  // Una acción principal; anular y el historial, más discretos.
                  if (canEdit)
                    Row(
                      spacing: 10,
                      children: [
                        if (repeat != null)
                          Expanded(
                            flex: 2,
                            child: TextButton.icon(
                              onPressed: repeat,
                              style: TextButton.styleFrom(
                                backgroundColor: scheme.surfaceContainerHighest,
                                foregroundColor: scheme.onSurface,
                                minimumSize: const Size(0, 52),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    PistoTokens.radiusLg,
                                  ),
                                ),
                              ),
                              icon: const Icon(LucideIcons.copy, size: 18),
                              label: const Text('Repetir'),
                            ),
                          ),
                        Expanded(
                          flex: 3,
                          child: FilledButton(
                            onPressed: onCorrect,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 52),
                            ),
                            child: const Text('Corregir'),
                          ),
                        ),
                      ],
                    ),
                  if (canRestore)
                    FilledButton(
                      onPressed: onRestore,
                      child: const Text('Restaurar'),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (canEdit)
                        Expanded(
                          child: TextButton(
                            onPressed: onCancel,
                            style: TextButton.styleFrom(
                              foregroundColor: scheme.error,
                            ),
                            child: const Text('Anular'),
                          ),
                        ),
                      if (canEdit) const SizedBox(width: 8),
                      Expanded(
                        child: TextButton(
                          onPressed: onChanges,
                          child: const Text('Cambios'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El icono del recibo. Si llega volando desde la fila, se oculta hasta que el
/// vuelo aterriza; si no, aparece creciendo con el resorte de la app.
class _PopIn extends StatelessWidget {
  const _PopIn({
    required this.child,
    required this.flying,
    required this.landingKey,
  });
  final Widget child;
  final ValueListenable<bool> flying;
  final GlobalKey landingKey;

  @override
  Widget build(BuildContext context) {
    final arriving = flying.value;
    return KeyedSubtree(
      key: landingKey,
      child: ValueListenableBuilder<bool>(
        valueListenable: flying,
        builder: (context, inFlight, child) =>
            Opacity(opacity: inFlight ? 0 : 1, child: child),
        child: arriving
            ? child
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: reduceMotion(context) ? 1 : .6, end: 1),
                duration: motionDuration(context, PistoMotion.springDuration),
                curve: PistoMotion.spring,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: child,
              ),
      ),
    );
  }
}

/// Línea punteada horizontal: el corte del recibo.
class _DashedLine extends CustomPainter {
  const _DashedLine(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (double x = 4; x < size.width; x += 9) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + 4, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedLine oldDelegate) => color != oldDelegate.color;
}
