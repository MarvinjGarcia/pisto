import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/brand/boot_curtain.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/widgets/money_text.dart';
import '../accounts/account_mini_card.dart';
import '../accounts/account_style.dart';
import '../workspaces/finance_repository.dart';

/// Cuántas cuentas asoman detrás de la de delante: cuatro tarjetas a la vista.
/// Las demás llegan deslizando.
const homeWalletPeekCount = 3;

const double _stripStep = 40;
const double _frontHeight = 200;
const double _radius = 24;

ValueKey<String> homeWalletFrontKey(String id) =>
    ValueKey<String>('home-wallet-front-$id');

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
/// tres más asomando arriba con su nombre y su saldo. Deslizar la de delante a
/// un lado trae la siguiente (o la anterior) y la de delante se va al fondo del
/// mazo; tocar una de atrás la trae al frente; tocar la de delante la abre.
class HomeWallet extends StatefulWidget {
  const HomeWallet({
    super.key,
    required this.accounts,
    required this.selected,
    required this.onSelected,
    this.onOpen,
  });

  /// Cuentas sin archivar, en el orden de Cuentas: es el orden del mazo.
  final List<Account> accounts;
  final String selected;
  final ValueChanged<String> onSelected;
  final ValueChanged<Account>? onOpen;

  @override
  State<HomeWallet> createState() => _HomeWalletState();
}

class _HomeWalletState extends State<HomeWallet> {
  /// Lo que se arrastró la de delante, mientras el dedo la lleva.
  double _drag = 0;

  /// De dónde arranca cada tarjeta al cambiar el mazo: la que se soltó sigue
  /// desde donde la dejó el dedo y vuelve a su sitio con un resorte.
  final Map<String, Offset> _from = {};
  int _serial = 0;

  /// La que se fue del todo (con más de cuatro cuentas): sale volando.
  ({Account account, double dx, int serial})? _gone;

  int get _frontIndex {
    final i = widget.accounts.indexWhere((a) => a.id == widget.selected);
    return i < 0 ? 0 : i;
  }

  /// Arriba la más lejana, abajo la de delante.
  List<Account> _visible(int front) {
    final n = widget.accounts.length;
    final behind = [
      for (var k = 1; k <= math.min(homeWalletPeekCount, n - 1); k++)
        widget.accounts[(front + k) % n],
    ];
    return [...behind.reversed, widget.accounts[front]];
  }

  void _shift(int by, double width) {
    final n = widget.accounts.length;
    if (n < 2) return;
    final front = _frontIndex;
    final old = widget.accounts[front];
    final next = widget.accounts[(front + by + n) % n];
    final step = _step(context);
    final before = _visible(front);
    final after = _visible((front + by + n) % n);
    setState(() {
      _serial++;
      _from.clear();
      if (after.contains(old)) {
        // Se va al fondo (o un lugar atrás) desde donde la soltó el dedo.
        _from[old.id] = Offset(_drag, 0);
      } else if (!reduceMotion(context)) {
        // Sin animaciones no hay vuelo: la tarjeta simplemente ya no está.
        _gone = (account: old, dx: _drag, serial: _serial);
      }
      if (!before.contains(next)) {
        // Llega desde el fondo del mazo.
        _from[next.id] = Offset(0, -(after.length - 1) * step);
      }
      _drag = 0;
    });
    Haptics.selection();
    widget.onSelected(next.id);
  }

  double _step(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return _stripStep * math.max(1, scale);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accounts.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final step = _step(context);
    final frontHeight = _frontHeight + math.max(0, scale - 1) * 60;
    final duration = motionDuration(context, PistoMotion.springDuration);
    final front = _frontIndex;
    final order = _visible(front);
    final many = widget.accounts.length > 1;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        return SizedBox(
          height: (order.length - 1) * step + frontHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (_gone != null)
                Positioned(
                  key: ValueKey('gone-${_gone!.serial}'),
                  left: 0,
                  right: 0,
                  top: (order.length - 1) * step,
                  height: frontHeight,
                  child: _FlyAway(
                    from: _gone!.dx,
                    width: width,
                    onDone: () => setState(() => _gone = null),
                    child: AccountFrontCard(account: _gone!.account),
                  ),
                ),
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
                  child: _RiseIn(
                    order: position,
                    child: _SpringFrom(
                      key: ValueKey('${account.id}-$_serial'),
                      from: _from[account.id] ?? Offset.zero,
                      child: position == order.length - 1
                          ? _draggable(account, width, many)
                          : _WalletStrip(
                              account: account,
                              onTap: () {
                                Haptics.selection();
                                widget.onSelected(account.id);
                              },
                            ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _draggable(Account account, double width, bool many) {
    final card = AccountFrontCard(
      key: homeWalletFrontKey(account.id),
      account: account,
      onTap: widget.onOpen == null ? null : () => widget.onOpen!(account),
      onNext: many ? () => _shift(1, width) : null,
      onPrevious: many ? () => _shift(-1, width) : null,
    );
    // La misma etiqueta que en el detalle: la tarjeta crece hasta él en lugar
    // de aparecer otra pantalla encima.
    final hero = HeroMode(
      enabled: !reduceMotion(context),
      child: Hero(tag: 'account-card-${account.id}', child: card),
    );
    if (!many) return hero;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) =>
          setState(() => _drag += details.delta.dx),
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        final far = _drag.abs() > width * .26;
        final fast = velocity.abs() > 650;
        if (far || fast) {
          final direction = fast ? velocity.sign : _drag.sign;
          // A la izquierda, la siguiente; a la derecha, la anterior.
          _shift(direction < 0 ? 1 : -1, width);
        } else {
          setState(() {
            _serial++;
            _from
              ..clear()
              ..[account.id] = Offset(_drag, 0);
            _drag = 0;
          });
        }
      },
      onHorizontalDragCancel: () => setState(() => _drag = 0),
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..translateByDouble(_drag, 0, 0, 1)
          ..rotateZ(_drag / width * .12),
        child: hero,
      ),
    );
  }
}

/// La tarjeta de delante, como en el diseño: su color con dos ondas y un
/// círculo de luz, el icono en un cuadrito, el nombre, la moneda y el saldo
/// disponible en grande. Al pasar al frente la cruza un brillo, una vez.
/// La tarjeta de una cuenta como en el diseño: su color con dos ondas, un
/// destello al aparecer, el icono, el nombre y el saldo. La usan Inicio (al
/// frente de la billetera) y el detalle de la cuenta, para que el vuelo entre
/// las dos no cambie de aspecto.
class AccountFrontCard extends StatefulWidget {
  const AccountFrontCard({
    super.key,
    required this.account,
    this.onTap,
    this.onNext,
    this.onPrevious,
    this.footer,
  });
  final Account account;
  final VoidCallback? onTap, onNext, onPrevious;

  /// Una línea suave bajo el saldo («68 % de todo tu dinero»).
  final String? footer;

  @override
  State<AccountFrontCard> createState() => _AccountFrontCardState();
}

class _AccountFrontCardState extends State<AccountFrontCard>
    with SingleTickerProviderStateMixin {
  late final _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _shine.value = 1;
    } else if (_shine.value == 0 && !_shine.isAnimating) {
      _shine.forward();
    }
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final (:base, :end, :gradient, :ink) = accountCardPaint(account);
    final privacy = PrivacyScope.of(context);
    final soft = ink.withValues(alpha: .76);
    return Semantics(
      button: widget.onTap != null,
      label:
          '${account.name}, ${privacy.total(account.balance, account.currency)}',
      hint: widget.onNext == null
          ? 'Abre la cuenta'
          : 'Abre la cuenta. Desliza a un lado para cambiar de cuenta.',
      customSemanticsActions: {
        if (widget.onNext != null)
          const CustomSemanticsAction(label: 'Siguiente cuenta'):
              widget.onNext!,
        if (widget.onPrevious != null)
          const CustomSemanticsAction(label: 'Cuenta anterior'):
              widget.onPrevious!,
      },
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: [
            BoxShadow(
              color: base.withValues(alpha: .32),
              blurRadius: 30,
              offset: const Offset(0, 16),
              spreadRadius: -6,
            ),
          ],
        ),
        child: Material(
          color: base,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius),
          ),
          child: InkWell(
            onTap: widget.onTap,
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
              child: CustomPaint(
                painter: _CardWaves(ink),
                foregroundPainter: _ShinePainter(_shine),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: ink.withValues(alpha: .18),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              accountDisplayIcon(account.kind, account.icon),
                              size: 18,
                              color: ink,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              account.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: ink.withValues(alpha: .18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              account.currency,
                              style: TextStyle(
                                color: ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        'Saldo disponible',
                        style: TextStyle(
                          color: soft,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      MoneyText(
                        account.balance,
                        account.currency,
                        size: 32,
                        weight: FontWeight.w800,
                        color: ink,
                        softColor: soft,
                        hidden: privacy.hideTotals,
                      ),
                      if (widget.footer != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.footer!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: soft,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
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

/// Dos ondas abajo y un círculo arriba a la derecha, en el color del texto muy
/// suave: el dibujo de la tarjeta del diseño.
class _CardWaves extends CustomPainter {
  _CardWaves(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // El diseño mide 350 × 200; se escala al ancho, pegado abajo.
    final sx = w / 350, sy = h / 200;
    Path wave(List<double> p) => Path()
      ..moveTo(0, p[0] * sy)
      ..cubicTo(
        p[1] * sx,
        p[2] * sy,
        p[3] * sx,
        p[4] * sy,
        p[5] * sx,
        p[6] * sy,
      )
      ..cubicTo(p[7] * sx, p[8] * sy, p[9] * sx, p[10] * sy, w, p[11] * sy)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas
      ..drawCircle(
        Offset(310 * sx, 30 * sy),
        70 * sx,
        Paint()..color = ink.withValues(alpha: .07),
      )
      ..drawPath(
        wave([132, 70, 100, 130, 162, 200, 128, 270, 94, 300, 96, 118]),
        Paint()..color = ink.withValues(alpha: .09),
      )
      ..drawPath(
        wave([160, 80, 134, 140, 188, 220, 156, 300, 124, 310, 138, 150]),
        Paint()..color = ink.withValues(alpha: .11),
      );
  }

  @override
  bool shouldRepaint(_CardWaves old) => old.ink != ink;
}

/// Una franja de luz que cruza la tarjeta en diagonal, una sola vez.
class _ShinePainter extends CustomPainter {
  _ShinePainter(this.progress) : super(repaint: progress);
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeInOut.transform(
      const Interval(.25, 1).transform(progress.value),
    );
    if (t <= 0 || t >= 1) return;
    const band = 70.0;
    final x = -band * 2 + (size.width + band * 4) * t;
    canvas
      ..save()
      ..translate(x, 0)
      ..skew(-.36, 0);
    canvas.drawRect(
      Rect.fromLTWH(0, -20, band, size.height + 40),
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: .2),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, band, size.height)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShinePainter old) => false;
}

/// La parte de arriba de una cuenta que asoma detrás de otra: icono, nombre y
/// saldo, sobre su color en degradado.
class _WalletStrip extends StatelessWidget {
  const _WalletStrip({required this.account, required this.onTap});
  final Account account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (:base, :end, :gradient, :ink) = accountCardPaint(account);
    final privacy = PrivacyScope.of(context);
    final balance = privacy.total(account.balance, account.currency);
    final darker = gradient ? end : Color.lerp(base, Colors.black, .22)!;
    return Semantics(
      button: true,
      label: '${account.name}, $balance',
      hint: 'Pasa al frente',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x242A2724),
              blurRadius: 16,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Material(
          color: base,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius),
            side: BorderSide(color: Colors.white.withValues(alpha: .14)),
          ),
          child: InkWell(
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [base, darker],
                ),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 11, 18, 0),
                  child: Row(
                    children: [
                      Icon(
                        accountDisplayIcon(account.kind, account.icon),
                        size: 18,
                        color: ink,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: ink,
                            fontSize: 14,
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
                          fontWeight: FontWeight.w800,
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

/// Parte de [from] y vuelve a su sitio con el resorte de la app. Para la
/// tarjeta que se soltó a medio arrastrar o la que llega desde el fondo.
class _SpringFrom extends StatelessWidget {
  const _SpringFrom({super.key, required this.from, required this.child});
  final Offset from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (from == Offset.zero) return child;
    return TweenAnimationBuilder<Offset>(
      tween: Tween(begin: from, end: Offset.zero),
      duration: motionDuration(context, PistoMotion.springDuration),
      curve: PistoMotion.spring,
      builder: (context, offset, child) =>
          Transform.translate(offset: offset, child: child),
      child: child,
    );
  }
}

/// La tarjeta que dejó el mazo: sigue hacia el lado al que se arrastró y se
/// desvanece.
class _FlyAway extends StatelessWidget {
  const _FlyAway({
    required this.from,
    required this.width,
    required this.onDone,
    required this.child,
  });
  final double from, width;
  final VoidCallback onDone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final to = (from == 0 ? -1 : from.sign) * width * 1.15;
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: motionDuration(context, const Duration(milliseconds: 260)),
        curve: Curves.easeOutCubic,
        onEnd: onDone,
        builder: (context, t, child) => Transform.translate(
          offset: Offset(from + (to - from) * t, 0),
          child: Opacity(opacity: 1 - t, child: child),
        ),
        child: ExcludeSemantics(child: child),
      ),
    );
  }
}

/// Sube desde abajo y aparece una sola vez, al montarse: [order] la retrasa un
/// poco más que la anterior. Si la cortina del arranque aún tapa Inicio, espera
/// a que se abra. Con «reducir animaciones» ya está en su sitio.
class _RiseIn extends StatefulWidget {
  const _RiseIn({required this.order, required this.child});
  final int order;
  final Widget child;

  @override
  State<_RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<_RiseIn> with SingleTickerProviderStateMixin {
  static const _each = 460, _stagger = 70;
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

  void _start() {
    if (!mounted || BootCurtain.holding.value) return;
    BootCurtain.holding.removeListener(_start);
    if (_controller.value == 0 && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else if (BootCurtain.holding.value) {
      BootCurtain.holding.removeListener(_start);
      BootCurtain.holding.addListener(_start);
    } else {
      _start();
    }
  }

  @override
  void dispose() {
    BootCurtain.holding.removeListener(_start);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _rise,
    builder: (context, child) => Transform.translate(
      offset: Offset(0, (1 - _rise.value) * 90),
      child: Opacity(
        opacity: _controller.value == 0 ? 0 : _rise.value.clamp(0.0, 1.0),
        child: child,
      ),
    ),
    child: widget.child,
  );
}
