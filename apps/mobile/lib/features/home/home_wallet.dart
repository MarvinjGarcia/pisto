import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/widgets/money_text.dart';
import '../accounts/account_style.dart';
import '../workspaces/finance_repository.dart';

/// Las cuentas bajo el saldo de Inicio, como tarjetas en una cartera.
///
/// Recogida es una sola línea: los cantos de las tarjetas asomando uno sobre
/// otro, con cuántas hay. Al tocarla se abre en abanico: cada tarjeta baja a
/// su sitio con un resorte, una tras otra, con su nombre y su saldo. Tocar una
/// tarjeta abre Cuentas. Con «reducir animaciones» se abre y cierra sin más.
class HomeWallet extends StatefulWidget {
  const HomeWallet({super.key, required this.accounts, this.onOpenAccounts});

  /// Las cuentas activas, en el orden en que se muestran.
  final List<Account> accounts;
  final VoidCallback? onOpenAccounts;

  @override
  State<HomeWallet> createState() => _HomeWalletState();
}

class _HomeWalletState extends State<HomeWallet>
    with SingleTickerProviderStateMixin {
  static const _cardHeight = 60.0, _cardGap = 8.0;
  late final AnimationController _fan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );
  bool _open = false;

  @override
  void dispose() {
    _fan.dispose();
    super.dispose();
  }

  void _toggle() {
    Haptics.selection();
    setState(() => _open = !_open);
    if (reduceMotion(context)) {
      _fan.value = _open ? 1 : 0;
    } else if (_open) {
      _fan.forward();
    } else {
      _fan.animateBack(0, duration: const Duration(milliseconds: 280));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.accounts;
    if (accounts.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final peek = accounts.take(4).toList();
    final count = accounts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          label: count == 1 ? '1 cuenta' : '$count cuentas',
          hint: _open ? 'Ocultar las cuentas' : 'Ver las cuentas',
          excludeSemantics: true,
          child: InkWell(
            key: const ValueKey('home-wallet-toggle'),
            onTap: _toggle,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  // Los cantos de las tarjetas, superpuestos como en una cartera.
                  SizedBox(
                    width: 30.0 + (peek.length - 1) * 14,
                    height: 22,
                    child: Stack(
                      children: [
                        for (final (index, account) in peek.indexed)
                          Positioned(
                            left: index * 14.0,
                            child: Container(
                              width: 30,
                              height: 22,
                              decoration: BoxDecoration(
                                color: accountDisplayColor(
                                  account.kind,
                                  account.color,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: theme.scaffoldBackgroundColor,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      count == 1 ? '1 cuenta' : '$count cuentas',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                  ),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: _open ? .5 : 0,
                    duration: motionDuration(context, PistoMotion.standard),
                    curve: PistoMotion.curve,
                    child: Icon(Icons.expand_more, size: 20, color: muted),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _fan,
          builder: (context, _) {
            if (_fan.value == 0) return const SizedBox.shrink();
            // Alto que ocupa el abanico ahora mismo: crece con la animación.
            final full = count * (_cardHeight + _cardGap);
            return ClipRect(
              child: SizedBox(
                height: full * Curves.easeOutCubic.transform(_fan.value),
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: full,
                  maxHeight: full,
                  child: Column(
                    children: [
                      for (final (index, account) in accounts.indexed)
                        _fanned(index, count, account),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  /// Una tarjeta del abanico, que llega un poco después que la anterior.
  Widget _fanned(int index, int count, Account account) {
    final step = .35 / math.max(1, count - 1);
    final start = math.min(.35, index * step);
    final local = ((_fan.value - start) / (1 - start)).clamp(0.0, 1.0);
    final t = _open ? PistoMotion.spring.transform(local) : local;
    return Padding(
      padding: const EdgeInsets.only(top: _cardGap),
      child: Opacity(
        opacity: local.clamp(0.0, 1.0),
        child: Transform.translate(
          // Sale de detrás de la anterior: empieza más arriba y algo encogida.
          offset: Offset(0, -(_cardHeight * .7) * (1 - t)),
          child: Transform.scale(
            scale: .94 + .06 * t,
            child: _MiniCard(account: account, onTap: widget.onOpenAccounts),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta pequeña de una cuenta: su color, icono, nombre y saldo.
class _MiniCard extends StatelessWidget {
  const _MiniCard({required this.account, this.onTap});
  final Account account;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final base = accountDisplayColor(account.kind, account.color);
    final ink =
        1.05 / (base.computeLuminance() + .05) >=
            (base.computeLuminance() + .05) / .05
        ? Colors.white
        : Colors.black;
    return SizedBox(
      height: _HomeWalletState._cardHeight,
      child: Material(
        color: base,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    accountDisplayIcon(account.kind, account.icon),
                    size: 17,
                    color: ink,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    account.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: MoneyText(
                      account.balance,
                      account.currency,
                      size: 18,
                      weight: FontWeight.w700,
                      color: ink,
                      softColor: ink.withValues(alpha: .7),
                      hidden: PrivacyScope.of(context).hideTotals,
                      alignment: Alignment.centerRight,
                      semanticsPrefix: account.name,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
