import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/brand/boot_curtain.dart';
import '../../core/brand/pisto_logo.dart';
import '../../core/brand/season_card_decor.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/money_text.dart';
import '../accounts/account_mini_card.dart';
import '../accounts/account_wallet.dart';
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

  /// La que se soltó hacia la izquierda: sale volando por ese lado (y, si
  /// sigue en el mazo, entra por arriba, al fondo).
  ({Account account, double dx, int serial})? _gone;

  /// Las que llegan al fondo del mazo aparecen con un fundido.
  final Set<String> _fadeIn = {};

  /// Ya se pasó el punto en que soltar cambia de cuenta: vibra una vez.
  bool _armed = false;

  /// La última cuenta cuyo saldo cambió (un movimiento nuevo): su importe cae
  /// sobre la tarjeta y la tarjeta rebota.
  ({String id, BigInt delta, String currency, int serial})? _landing;
  int _landings = 0;

  @override
  void didUpdateWidget(HomeWallet old) {
    super.didUpdateWidget(old);
    final before = {for (final a in old.accounts) a.id: a.balance};
    for (final account in widget.accounts) {
      final was = before[account.id];
      if (was != null && was != account.balance) {
        _landing = (
          id: account.id,
          delta: account.balance - was,
          currency: account.currency,
          serial: ++_landings,
        );
      }
    }
  }

  /// Cuánto avanza el mazo mientras se arrastra a la izquierda (0 a 1): las
  /// de atrás bajan un poco, como si ya vinieran.
  double _advance(double width) =>
      _drag >= 0 ? 0 : (-_drag / (width * .5)).clamp(0.0, 1.0);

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
    final still = reduceMotion(context);
    // Lo que el mazo ya había avanzado con el dedo: se parte de ahí.
    final advanced = _advance(width) * step * .5;
    setState(() {
      _serial++;
      _from.clear();
      _fadeIn.clear();
      for (final account in before) {
        if (account != old && after.contains(account)) {
          _from[account.id] = Offset(0, advanced);
        }
      }
      if (by > 0 && !still) {
        // Hacia la izquierda: se va volando y, si sigue en el mazo, aparece
        // al fondo desde arriba.
        _gone = (account: old, dx: _drag == 0 ? -1 : _drag, serial: _serial);
        if (after.contains(old)) {
          _from[old.id] = Offset(0, -step * .8);
          _fadeIn.add(old.id);
        }
      } else if (after.contains(old)) {
        // Hacia la derecha: se mete detrás de la que llega.
        _from[old.id] = Offset(_drag, 0);
      }
      if (!before.contains(next)) {
        // Llega desde el fondo del mazo.
        _from[next.id] = Offset(0, -(after.length - 1) * step);
      }
      _drag = 0;
      _armed = false;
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
                  child: _Landing(
                    landing: _landing?.id == account.id ? _landing : null,
                    front: position == order.length - 1,
                    child: _RiseIn(
                      order: position,
                      child: _SpringFrom(
                        key: ValueKey('${account.id}-$_serial'),
                        from: _from[account.id] ?? Offset.zero,
                        fade: _fadeIn.contains(account.id),
                        // Mientras se arrastra, las de atrás bajan un poco.
                        child: Transform.translate(
                          offset: Offset(
                            0,
                            position == order.length - 1
                                ? 0
                                : _advance(width) * step * .5,
                          ),
                          // Al pasar al frente, la franja se funde en la
                          // tarjeta entera (y al revés).
                          child: AnimatedSwitcher(
                            duration: motionDuration(
                              context,
                              const Duration(milliseconds: 220),
                            ),
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              children: [...previous, ?current],
                            ),
                            child: position == order.length - 1
                                ? KeyedSubtree(
                                    key: const ValueKey('front'),
                                    child: _draggable(account, width, many),
                                  )
                                : _WalletStrip(
                                    key: const ValueKey('strip'),
                                    account: account,
                                    onTap: () {
                                      Haptics.selection();
                                      widget.onSelected(account.id);
                                    },
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              // Encima de todo: la que se lanzó sale por el lado.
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
      onHorizontalDragUpdate: (details) {
        setState(() => _drag += details.delta.dx);
        final armed = _drag.abs() > width * .26;
        if (armed != _armed) {
          _armed = armed;
          if (armed) Haptics.selection();
        }
      },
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
            _armed = false;
          });
        }
      },
      onHorizontalDragCancel: () => setState(() {
        _drag = 0;
        _armed = false;
      }),
      // La tarjeta sigue al dedo, gira un poco desde abajo y se encoge apenas,
      // como si se levantara del mazo.
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..translateByDouble(_drag, -(_drag.abs() / width) * 14, 0, 1)
          ..rotateZ(_drag / width * .14)
          ..scaleByDouble(
            1 - (_drag.abs() / width) * .05,
            1 - (_drag.abs() / width) * .05,
            1,
            1,
          ),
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
    final season = Theme.of(context).extension<PistoBrandSeason>()?.id;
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
              child: TweenAnimationBuilder<double>(
                // El adorno de la temporada entra una vez y se queda quieto.
                key: ValueKey(season),
                tween: Tween(begin: 0, end: 1),
                duration: motionDuration(
                  context,
                  const Duration(milliseconds: 1100),
                ),
                builder: (context, t, child) => CustomPaint(
                  painter: SeasonCardDecor.decorates(season)
                      ? SeasonCardDecor(season: season, ink: ink, progress: t)
                      : null,
                  child: child,
                ),
                child: CustomPaint(
                  // El fondo que la persona eligió para esta cuenta.
                  painter: accountCardPatterned(account.cardDesign)
                      ? AccountCardPattern(ink, account.cardDesign)
                      : null,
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
      ),
    );
  }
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
  const _WalletStrip({super.key, required this.account, required this.onTap});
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
                gradient: gradient
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [base, end],
                      )
                    : null,
              ),
              child: CustomPaint(
                painter: accountCardPatterned(account.cardDesign)
                    ? AccountCardPattern(ink, account.cardDesign)
                    : null,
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
      ),
    );
  }
}

/// Parte de [from] y vuelve a su sitio con el resorte de la app. Para la
/// tarjeta que se soltó a medio arrastrar o la que llega desde el fondo.
class _SpringFrom extends StatelessWidget {
  const _SpringFrom({
    super.key,
    required this.from,
    required this.child,
    this.fade = false,
  });
  final Offset from;
  final Widget child;

  /// Además, aparece con un fundido.
  final bool fade;

  @override
  Widget build(BuildContext context) {
    if (from == Offset.zero && !fade) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: motionDuration(context, PistoMotion.springDuration),
      builder: (context, t, child) => Transform.translate(
        offset: from * (1 - PistoMotion.spring.transform(t)),
        child: fade
            ? Opacity(opacity: Curves.easeOut.transform(t), child: child)
            : child,
      ),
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
        duration: motionDuration(context, const Duration(milliseconds: 320)),
        curve: Curves.easeOutCubic,
        onEnd: onDone,
        builder: (context, t, child) => Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..translateByDouble(from + (to - from) * t, -14 - 30 * t, 0, 1)
            ..rotateZ((from + (to - from) * t) / width * .14),
          child: Opacity(opacity: 1 - t * t, child: child),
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

/// El importe de un movimiento nuevo cae sobre su tarjeta y la tarjeta rebota
/// un poco mientras su saldo rueda al nuevo. Cada [landing] distinto lo repite.
/// Con «reducir animaciones» no pasa nada: el saldo ya cambió.
class _Landing extends StatefulWidget {
  const _Landing({
    required this.landing,
    required this.front,
    required this.child,
  });
  final ({String id, BigInt delta, String currency, int serial})? landing;

  /// La de delante recibe el importe en medio; las de atrás, en su franja.
  final bool front;
  final Widget child;

  @override
  State<_Landing> createState() => _LandingState();
}

class _LandingState extends State<_Landing>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  late final Animation<double> _bump = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(1), weight: 42),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.035,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 14,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.035,
        end: 1.0,
      ).chain(CurveTween(curve: PistoMotion.spring)),
      weight: 44,
    ),
  ]).animate(_controller);

  @override
  void didUpdateWidget(_Landing old) {
    super.didUpdateWidget(old);
    final landing = widget.landing;
    if (landing != null && landing.serial != old.landing?.serial) {
      if (reduceMotion(context)) return;
      _controller.duration = motionDuration(
        context,
        const Duration(milliseconds: 1100),
      );
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final landing = widget.landing;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final flying = landing != null && _controller.isAnimating;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Transform.scale(scale: _bump.value, child: child),
            ),
            if (flying) _drop(context, landing, t),
          ],
        );
      },
      child: widget.child,
    );
  }

  /// La etiqueta con el importe: baja desde arriba, entra en la tarjeta y se
  /// desvanece.
  Widget _drop(
    BuildContext context,
    ({String id, BigInt delta, String currency, int serial}) landing,
    double t,
  ) {
    final fall = Curves.easeInCubic.transform((t / .45).clamp(0.0, 1.0));
    final fade = 1 - Curves.easeOut.transform(((t - .45) / .3).clamp(0.0, 1.0));
    final appear = Curves.easeOut.transform((t / .12).clamp(0.0, 1.0));
    final colors = PistoColors.of(context);
    final income = !landing.delta.isNegative;
    final text = PrivacyScope.of(context)
        .amount(landing.delta, landing.currency, signed: true);
    final land = widget.front ? 86.0 : 8.0;
    return Positioned(
      left: 0,
      right: 0,
      top: -56 + (land + 56) * fall,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Center(
            child: Opacity(
              opacity: (appear * fade).clamp(0.0, 1.0),
              child: Transform.scale(
                scale:
                    1 -
                    .25 *
                        Curves.easeIn.transform(
                          ((t - .45) / .3).clamp(0.0, 1.0),
                        ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(99),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x332A2724),
                        blurRadius: 14,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: income ? colors.income : colors.negative,
                      ),
                    ),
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
