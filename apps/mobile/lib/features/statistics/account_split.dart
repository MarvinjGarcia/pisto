import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../accounts/account_mini_card.dart';
import '../movements/movement_repository.dart';
import '../workspaces/finance_repository.dart';

/// De qué tarjeta salió (o a qué cuenta entró) el dinero del período: una
/// barra partida con el color de cada cuenta y su porcentaje debajo. Tocar una cuenta
/// lleva a sus movimientos. Las cifras salen del resumen de movimientos de cada
/// cuenta; si alguna falla o solo una cuenta tiene movimientos, no se dibuja.
class AccountSplit extends StatefulWidget {
  const AccountSplit({
    super.key,
    required this.repository,
    required this.workspace,
    required this.accounts,
    required this.currency,
    required this.kind,
    required this.from,
    required this.to,
    this.refresh,
    this.onOpen,
  });
  final MovementRepository repository;
  final String workspace;

  /// Las cuentas abiertas; solo cuentan las de [currency].
  final List<Account> accounts;
  final String currency;

  /// `expense` o `income`.
  final String kind;

  /// Días civiles, ambos incluidos.
  final DateTime from, to;

  /// Cambia cuando los datos pudieron cambiar: se vuelve a pedir.
  final Object? refresh;
  final ValueChanged<Account>? onOpen;

  @override
  State<AccountSplit> createState() => _AccountSplitState();
}

class _AccountSplitState extends State<AccountSplit> {
  List<(Account, BigInt)>? _parts;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Object _keyOf(AccountSplit w) => Object.hashAll([
    w.workspace,
    w.currency,
    w.kind,
    w.from,
    w.to,
    w.refresh,
    for (final a in w.accounts) a.id,
  ]);

  @override
  void didUpdateWidget(AccountSplit old) {
    super.didUpdateWidget(old);
    if (_keyOf(old) != _keyOf(widget)) _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final accounts = widget.accounts
        .where((a) => !a.archived && a.currency == widget.currency)
        .toList();
    if (accounts.length < 2) {
      setState(() => _parts = null);
      return;
    }
    final to = DateTime(widget.to.year, widget.to.month, widget.to.day + 1);
    final key = widget.kind == 'income' ? 'income_minor' : 'expense_minor';
    try {
      final amounts = await Future.wait([
        for (final account in accounts)
          widget.repository
              .movements(widget.workspace, {
                'limit': '1',
                'offset': '0',
                'includeCancelled': 'false',
                'kind': widget.kind,
                'accountId': account.id,
                'from': widget.from.toUtc().toIso8601String(),
                'to': to.toUtc().toIso8601String(),
              })
              .then((page) {
                final row = page.summary
                    .where((s) => s['currency'] == widget.currency)
                    .firstOrNull;
                return row == null
                    ? BigInt.zero
                    : BigInt.parse(row[key].toString()).abs();
              }),
      ]);
      if (!mounted || generation != _generation) return;
      final parts = [
        for (var i = 0; i < accounts.length; i++)
          if (amounts[i] > BigInt.zero) (accounts[i], amounts[i]),
      ]..sort((a, b) => b.$2.compareTo(a.$2));
      setState(() => _parts = parts.length < 2 ? null : parts);
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _parts = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parts = _parts;
    return AnimatedSize(
      duration: motionDuration(context, const Duration(milliseconds: 220)),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: parts == null
          ? const SizedBox(width: double.infinity)
          : _Bar(
              title: widget.kind == 'income'
                  ? 'A qué cuenta entró'
                  : 'De qué tarjeta salió',
              parts: parts,
              onOpen: widget.onOpen,
            ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.title, required this.parts, this.onOpen});
  final String title;
  final List<(Account, BigInt)> parts;
  final ValueChanged<Account>? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final total = parts.fold(BigInt.zero, (sum, p) => sum + p.$2);
    // Porcentajes enteros que suman 100: el resto va a los de mayor decimal.
    final exact = [for (final p in parts) p.$2 * BigInt.from(100) / total];
    final shares = [for (final e in exact) e.floor()];
    final order = [for (var i = 0; i < parts.length; i++) i]
      ..sort((a, b) => (exact[b] - shares[b]).compareTo(exact[a] - shares[a]));
    final missing = 100 - shares.fold(0, (a, b) => a + b);
    for (var i = 0; i < missing; i++) {
      shares[order[i % order.length]]++;
    }
    // Sin caja propia: va dentro de la tarjeta del resumen, bajo las cifras.
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
          ),
          const SizedBox(height: 6),
          // La barra se llena de izquierda a derecha al aparecer.
          ExcludeSemantics(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
              duration: motionDuration(
                context,
                const Duration(milliseconds: 750),
              ),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => ClipRect(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: t,
                  child: child,
                ),
              ),
              child: Row(
                children: [
                  for (final (index, (account, _)) in parts.indexed) ...[
                    if (index > 0) const SizedBox(width: 3),
                    Expanded(
                      flex: shares[index] < 1 ? 1 : shares[index],
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: accountCardPaint(account).base,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          // La leyenda va en el mismo orden que los tramos de la barra.
          Wrap(
            spacing: 4,
            children: [
              for (final (index, (account, _)) in parts.indexed)
                InkWell(
                  onTap: onOpen == null ? null : () => onOpen!(account),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
                    child: Text(
                      '${account.name} ${shares[index]} %',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
