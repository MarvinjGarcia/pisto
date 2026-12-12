import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../accounts/account_mini_card.dart';
import '../accounts/account_style.dart';
import '../accounts/account_wallet.dart';
import '../workspaces/finance_repository.dart';

/// Cuántas cuentas asoman detrás de la de delante. Con más, un enlace lleva a
/// Cuentas: una billetera con diez tiras ya no se lee.
const homeWalletPeekCount = 3;

const double _stripStep = 44;
const double _frontHeight = 196;

/// La cuenta que va delante si el usuario no ha elegido otra: la de más saldo
/// en la moneda del espacio (o en cualquiera, si ninguna la usa).
String? defaultWalletAccount(List<Account> accounts, String currency) {
  final open = accounts.where((a) => !a.archived).toList();
  if (open.isEmpty) return null;
  final same = open.where((a) => a.currency == currency).toList();
  final pool = same.isEmpty ? open : same;
  return pool.reduce((a, b) => b.balance > a.balance ? b : a).id;
}

/// Las cuentas apiladas como en una billetera: la elegida delante, entera, y
/// las demás asomando arriba con su nombre y su saldo. Tocar una de atrás la
/// trae al frente; tocar la de delante la abre.
class HomeWallet extends StatelessWidget {
  const HomeWallet({
    super.key,
    required this.accounts,
    required this.selected,
    required this.onSelected,
    this.onOpen,
    this.onOpenAccounts,
  });

  /// Cuentas sin archivar, en el orden de Cuentas.
  final List<Account> accounts;
  final String selected;
  final ValueChanged<String> onSelected;
  final ValueChanged<Account>? onOpen;
  final VoidCallback? onOpenAccounts;

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty) return const SizedBox.shrink();
    final front =
        accounts.where((a) => a.id == selected).firstOrNull ?? accounts.first;
    final behind = accounts
        .where((a) => a.id != front.id)
        .take(homeWalletPeekCount)
        .toList();
    final hiddenCount = accounts.length - 1 - behind.length;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final step = _stripStep * math.max(1, scale);
    final frontHeight = _frontHeight + math.max(0, scale - 1) * 60;
    final duration = motionDuration(context, PistoMotion.springDuration);
    // Las de atrás arriba, en orden; la de delante abajo y encima de todas. Al
    // cambiar de cuenta cada tarjeta se desliza a su nuevo sitio.
    final order = [...behind, front];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: behind.length * step + frontHeight,
          child: Stack(
            children: [
              for (final (position, account) in order.indexed)
                AnimatedPositioned(
                  key: ValueKey(account.id),
                  duration: duration,
                  curve: PistoMotion.spring,
                  left: 0,
                  right: 0,
                  top: position * step,
                  // Todas miden lo mismo: las de atrás quedan tapadas por las
                  // de delante y solo asoma su parte de arriba. Así, al pasar
                  // al frente, la tarjeta ya tiene su tamaño entero.
                  height: frontHeight,
                  // Al abrir Inicio suben una tras otra; después ya no.
                  child: _RiseIn(
                    order: position,
                    child: account.id == front.id
                        // La misma etiqueta que en el detalle: la tarjeta crece
                        // hasta él en lugar de aparecer otra pantalla encima.
                        ? HeroMode(
                            enabled: !reduceMotion(context),
                            child: Hero(
                              tag: 'account-card-${account.id}',
                              child: AccountWalletCard(
                                account: account,
                                compact: true,
                                onTap: onOpen == null
                                    ? null
                                    : () => onOpen!(account),
                              ),
                            ),
                          )
                        : _WalletStrip(
                            account: account,
                            onTap: () {
                              Haptics.selection();
                              onSelected(account.id);
                            },
                          ),
                  ),
                ),
            ],
          ),
        ),
        if (hiddenCount > 0 && onOpenAccounts != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onOpenAccounts,
              child: Text(
                hiddenCount == 1
                    ? 'Y 1 cuenta más'
                    : 'Y $hiddenCount cuentas más',
              ),
            ),
          ),
      ],
    );
  }
}

/// La parte de arriba de una cuenta que asoma detrás de otra: icono, nombre y
/// saldo, sobre su color.
class _WalletStrip extends StatelessWidget {
  const _WalletStrip({required this.account, required this.onTap});
  final Account account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (:base, :end, :gradient, :ink) = accountCardPaint(account);
    final privacy = PrivacyScope.of(context);
    final balance = privacy.total(account.balance, account.currency);
    return Semantics(
      button: true,
      label: '${account.name}, $balance',
      hint: 'Pasa al frente',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .10),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Material(
          color: base,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          child: InkWell(
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                gradient: gradient
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [base, end],
                      )
                    : null,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                  child: Row(
                    children: [
                      Icon(
                        accountDisplayIcon(account.kind, account.icon),
                        size: 18,
                        color: ink,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        balance,
                        style: TextStyle(
                          color: ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sube desde abajo y aparece una sola vez, al montarse: [order] la retrasa un
/// poco más que la anterior. Con «reducir animaciones» ya está en su sitio.
class _RiseIn extends StatefulWidget {
  const _RiseIn({required this.order, required this.child});
  final int order;
  final Widget child;

  @override
  State<_RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<_RiseIn> with SingleTickerProviderStateMixin {
  static const _each = 420, _stagger = 70;
  late final _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _each + _stagger * widget.order),
  );
  late final Animation<double> _rise = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      _stagger * widget.order / (_each + _stagger * widget.order),
      1,
      curve: PistoMotion.spring,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else if (_controller.value == 0 && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _rise,
    builder: (context, child) => Transform.translate(
      offset: Offset(0, (1 - _rise.value) * 56),
      child: Opacity(
        opacity: _controller.value == 0 ? 0 : _rise.value.clamp(0.0, 1.0),
        child: child,
      ),
    ),
    child: widget.child,
  );
}
