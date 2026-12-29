import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/brand/boot_curtain.dart';
import '../../core/brand/pisto_loading.dart' show PeekingCards;
import '../../core/motion/flight.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../accounts/account_front_card.dart';
import '../accounts/account_mini_card.dart';
import '../accounts/account_wallet.dart';
import '../accounts/account_style.dart';
import '../movements/movement_repository.dart' show MoneyFlow;
import '../workspaces/finance_repository.dart';
import '../../core/widgets/pressable.dart';

/// Cuántas cuentas asoman detrás de la de delante: cuatro tarjetas a la vista.
/// Las demás llegan deslizando.
const homeWalletPeekCount = 3;

const double _stripStep = 40;
const double _frontHeight = 200;
const double _radius = accountCardRadius;

ValueKey<String> homeWalletFrontKey(String id) =>
    ValueKey<String>('home-wallet-front-$id');

/// La cuenta que va delante mientras no se haya usado ninguna: la de más saldo
/// de las que suman al total; si no hay, de las de la moneda del espacio, o de
/// todas.
String? defaultWalletAccount(List<Account> accounts, String currency) {
  final open = accounts.where((a) => !a.archived);
  final same = open.where((a) => a.currency == currency);
  return _richest(same.where((a) => a.included)) ??
      _richest(same) ??
      _richest(open);
}

String? _richest(Iterable<Account> accounts) => accounts.isEmpty
    ? null
    : accounts.reduce((a, b) => b.balance > a.balance ? b : a).id;

/// Con qué cuenta se paga la tarjeta de crédito [card]: la última con la que se
/// registró algo ([last]), si sirve; si no, la de más saldo que no sea de
/// crédito. Null si ninguna otra puede (tiene que ser de la misma moneda).
Account? payingAccount(List<Account> accounts, Account card, {String? last}) {
  final able = accounts.where(
    (a) => a.id != card.id && !a.archived && a.currency == card.currency,
  );
  final money = able.where((a) => a.kind != 'credit');
  final id = money.any((a) => a.id == last)
      ? last
      : _richest(money.where((a) => a.included)) ??
            _richest(money) ??
            _richest(able);
  return able.where((a) => a.id == id).firstOrNull;
}

/// Las cuentas apiladas como en una billetera: la elegida delante, entera, y
/// tres más asomando arriba con su nombre y su saldo. Deslizar la de delante a
/// un lado trae la siguiente (o la anterior) y la de delante se va al fondo del
/// mazo; tocar una de atrás la trae al frente; tocar la de delante la abre.
///
/// Con [expanded] el mazo se abre y se ven todas, en dos grupos: las que suman al
/// total de arriba y las que van aparte. Elegir una la deja delante y lo cierra.
class HomeWallet extends StatefulWidget {
  const HomeWallet({
    super.key,
    required this.accounts,
    required this.selected,
    required this.onSelected,
    this.onOpen,
    this.currency,
    this.totalCurrency,
    this.month,
    this.flow,
    this.action,
    this.onAction,
    this.expanded = false,
    this.onExpanded,
    this.archived = const [],
    this.onOpenArchived,
    this.onNew,
  });

  /// Cuentas sin archivar, en el orden de Cuentas: es el orden del mazo.
  final List<Account> accounts;
  final String selected;
  final ValueChanged<String> onSelected;
  final ValueChanged<Account>? onOpen;

  /// La moneda del espacio: las cuentas en otra llevan la suya en la esquina.
  final String? currency;

  /// La moneda del total que se ve arriba: agrupa las cuentas con el mazo abierto.
  final String? totalCurrency;

  /// El mes en curso, abreviado, y lo que entró y salió por la de delante. Sin
  /// mes, la tarjeta no lo cuenta.
  final String? month;
  final MoneyFlow? flow;

  /// El atajo de la de delante («Transferir», «Pagar»).
  final String? action;
  final ValueChanged<Account>? onAction;

  /// El mazo está abierto. Sin [onExpanded] no se puede abrir.
  final bool expanded;
  final ValueChanged<bool>? onExpanded;

  /// Archivadas que siguen sumando al total: no tienen tarjeta, pero sin ellas la
  /// suma de las demás no cuadraría.
  final List<Account> archived;
  final VoidCallback? onOpenArchived;
  final VoidCallback? onNew;

  @override
  State<HomeWallet> createState() => _HomeWalletState();
}

/// Dónde va una tarjeta en el mazo, cerrado o abierto.
typedef _Spot = ({Account account, double top, double height, bool leaving});

class _HomeWalletState extends State<HomeWallet> {
  /// Lo que se arrastró la de delante, mientras el dedo la lleva.
  double _drag = 0;

  /// De dónde arranca cada tarjeta al cambiar el mazo: la que se soltó sigue
  /// desde donde la dejó el dedo y vuelve a su sitio con un resorte.
  final Map<String, Offset> _from = {};
  int _serial = 0;

  /// La que se soltó hacia la izquierda: sale volando por ese lado (y, si
  /// sigue en el mazo, entra por arriba, al fondo). Se va tal como estaba, con
  /// su pie.
  ({Account account, double dx, int serial, Widget card})? _gone;

  /// Las que llegan al fondo del mazo aparecen con un fundido.
  final Set<String> _fadeIn = {};

  /// Ya se pasó el punto en que soltar cambia de cuenta: vibra una vez.
  bool _armed = false;

  /// La última cuenta cuyo saldo cambió (un movimiento nuevo): su importe cae
  /// sobre la tarjeta y la tarjeta rebota.
  ({String id, BigInt delta, String currency, int serial})? _landing;
  int _landings = 0;

  /// Las que no caben en el mazo cerrado: al cerrarlo suben y se meten detrás de
  /// las demás antes de irse.
  Set<String> _leaving = const {};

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
    if (old.expanded == widget.expanded || widget.accounts.isEmpty) return;
    // Al cambiar de vista las tarjetas viajan solas de un sitio al otro.
    _gone = null;
    _drag = 0;
    _armed = false;
    if (widget.expanded || reduceMotion(context)) {
      _leaving = const {};
    } else {
      final stay = _visible(_frontIndex).map((a) => a.id).toSet();
      _leaving = {
        for (final a in widget.accounts)
          if (!stay.contains(a.id)) a.id,
      };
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
        _gone = (
          account: old,
          dx: _drag == 0 ? -1 : _drag,
          serial: _serial,
          card: ExcludeSemantics(child: IgnorePointer(child: _face(old))),
        );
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

  double _scale(BuildContext context) =>
      math.max(1, MediaQuery.textScalerOf(context).scale(16) / 16);

  double _step(BuildContext context) => _stripStep * _scale(context);

  /// El mazo cerrado: tres asoman arriba y la de delante, entera.
  ({List<_Spot> spots, double height}) _stacked(double frontHeight) {
    final order = _visible(_frontIndex);
    final step = _step(context);
    return (
      spots: [
        for (final account in widget.accounts)
          if (_leaving.contains(account.id) && !order.contains(account))
            (account: account, top: 0, height: frontHeight, leaving: true),
        // Todas miden lo mismo: las de atrás quedan tapadas por las de delante y
        // solo asoma su parte de arriba. Así, al pasar al frente, la tarjeta ya
        // tiene su tamaño entero.
        for (final (position, account) in order.indexed)
          (
            account: account,
            top: position * step,
            height: frontHeight,
            leaving: false,
          ),
      ],
      height: (order.length - 1) * step + frontHeight,
    );
  }

  /// El mazo abierto: cada grupo con su título, y sus tarjetas montadas una sobre
  /// otra lo justo para que se siga viendo como una billetera.
  ({List<_Spot> spots, List<Widget> notes, double height}) _fanned() {
    final scale = _scale(context);
    final step = 54 * scale, last = 60 * scale, overlap = _radius + 2;
    final head = math.max(48.0, 34 * scale);
    final currency = widget.totalCurrency ?? widget.currency;
    bool counts(Account a) =>
        a.included && (currency == null || a.currency == currency);
    final groups = [
      ('Suman a tu total', widget.accounts.where(counts).toList()),
      ('Aparte, no suman', widget.accounts.where((a) => !counts(a)).toList()),
    ];
    final spots = <_Spot>[], notes = <Widget>[];
    var y = 0.0;
    void note(String key, double height, Widget child) {
      notes.add(
        Positioned(
          key: ValueKey('wallet-$key'),
          left: 0,
          right: 0,
          top: y,
          height: height,
          child: Semantics(
            container: true,
            sortKey: OrdinalSortKey(y),
            child: _FadeIn(child: child),
          ),
        ),
      );
      y += height;
    }

    for (final (index, (title, accounts)) in groups.indexed) {
      final archived = index == 0 ? widget.archived : const <Account>[];
      if (accounts.isEmpty && archived.isEmpty) continue;
      note(
        'group-$index',
        head,
        _GroupTitle(
          title: '$title · ${accounts.length}',
          // El primero que haya lleva la salida.
          onClose: notes.isEmpty ? () => widget.onExpanded?.call(false) : null,
        ),
      );
      for (final account in accounts) {
        final end = account == accounts.last;
        spots.add((
          account: account,
          top: y,
          height: end ? last : step + overlap,
          leaving: false,
        ));
        y += end ? last : step;
      }
      if (archived.isNotEmpty) {
        note(
          'archived',
          48 * scale,
          _ArchivedLine(
            accounts: archived,
            currency: currency ?? archived.first.currency,
            onTap: widget.onOpenArchived,
          ),
        );
      }
      y += 6;
    }
    if (widget.onNew != null) {
      y += 8;
      note(
        'new',
        52 * scale,
        OutlinedButton.icon(
          onPressed: widget.onNew,
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          icon: const Icon(LucideIcons.plus, size: 18),
          label: const Text('Nueva cuenta'),
        ),
      );
    }
    return (spots: spots, notes: notes, height: y);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accounts.isEmpty) return const SizedBox.shrink();
    final open = widget.expanded;
    final step = _step(context);
    // El pie de la tarjeta lleva dos renglones más que crecen con la letra.
    final frontHeight = _frontHeight + (_scale(context) - 1) * 80;
    final duration = motionDuration(context, PistoMotion.springDuration);
    final stacked = open ? null : _stacked(frontHeight);
    final fanned = open ? _fanned() : null;
    final spots = stacked?.spots ?? fanned!.spots;
    final frontId = widget.accounts[_frontIndex].id;
    // Las que ya estaban a la vista viajan; las demás suben por turnos.
    final peeking = _visible(_frontIndex).map((a) => a.id).toSet();
    var arriving = 0;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        // Adonde vuelan las tarjetas de la pantalla de espera al abrir la app.
        return FlightAnchor(
          id: PeekingCards.walletAnchor,
          child: AnimatedContainer(
            duration: motionDuration(context, PistoMotion.standard),
            curve: PistoMotion.curve,
            height: stacked?.height ?? fanned!.height,
            child: Semantics(
              container: open,
              explicitChildNodes: open,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ...?fanned?.notes,
                  for (final (position, spot) in spots.indexed)
                    AnimatedPositioned(
                      key: ValueKey(spot.account.id),
                      duration: duration,
                      curve: PistoMotion.spring,
                      left: 0,
                      right: 0,
                      top: spot.top,
                      height: spot.height,
                      onEnd: spot.leaving && _leaving.isNotEmpty
                          ? () => setState(() => _leaving = const {})
                          : null,
                      child: IgnorePointer(
                        ignoring: spot.leaving,
                        child: ExcludeSemantics(
                          excluding: spot.leaving,
                          // Abierto se lee de arriba abajo, cada título antes que sus
                          // tarjetas.
                          child: Semantics(
                            container: open,
                            sortKey: open ? OrdinalSortKey(spot.top) : null,
                            child: _card(
                              spot.account,
                              width: width,
                              frontHeight: frontHeight,
                              front: !open && spot.account.id == frontId,
                              order: !open
                                  ? position
                                  : peeking.contains(spot.account.id)
                                  ? 0
                                  : arriving++,
                              // Mientras se arrastra, las de atrás bajan un poco.
                              advance: open || spot.account.id == frontId
                                  ? 0
                                  : _advance(width) * step * .5,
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
                      top: (stacked?.height ?? frontHeight) - frontHeight,
                      height: frontHeight,
                      child: _FlyAway(
                        from: _gone!.dx,
                        width: width,
                        onDone: () => setState(() => _gone = null),
                        child: _gone!.card,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  bool _foreign(Account account) =>
      widget.currency == null || account.currency != widget.currency;

  /// Una tarjeta del mazo: entera si va delante; si no, su franja.
  Widget _card(
    Account account, {
    required double width,
    required double frontHeight,
    required bool front,
    required int order,
    required double advance,
  }) => _Landing(
    landing: _landing?.id == account.id ? _landing : null,
    front: front,
    child: _RiseIn(
      order: order,
      child: _SpringFrom(
        key: ValueKey('${account.id}-$_serial'),
        from: _from[account.id] ?? Offset.zero,
        fade: _fadeIn.contains(account.id),
        child: Transform.translate(
          offset: Offset(0, advance),
          // Al pasar al frente, la franja se funde en la tarjeta entera (y al
          // revés).
          child: AnimatedSwitcher(
            duration: motionDuration(
              context,
              const Duration(milliseconds: 220),
            ),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            transitionBuilder: (child, animation) =>
                _Cover(animation: animation, child: child),
            child: front
                ? KeyedSubtree(
                    key: const ValueKey('front'),
                    child: _draggable(account, width, frontHeight),
                  )
                : _WalletStrip(
                    key: const ValueKey('strip'),
                    account: account,
                    roomy: widget.expanded,
                    current: widget.expanded && account.id == widget.selected,
                    onTap: () {
                      Haptics.selection();
                      widget.onSelected(account.id);
                      if (widget.expanded) widget.onExpanded?.call(false);
                    },
                  ),
          ),
        ),
      ),
    ),
  );

  /// La tarjeta entera, con su lugar en el mazo y su pie.
  Widget _face(Account account, {Key? key, double? width, double? height}) {
    final many = widget.accounts.length > 1;
    final swipes = many && width != null;
    return AccountFrontCard(
      key: key,
      height: height,
      account: account,
      onTap: widget.onOpen == null ? null : () => widget.onOpen!(account),
      onNext: swipes ? () => _shift(1, width) : null,
      onPrevious: swipes ? () => _shift(-1, width) : null,
      counter: many && widget.onExpanded != null
          ? '${widget.accounts.indexOf(account) + 1} de ${widget.accounts.length}'
          : null,
      onCounter: () => widget.onExpanded?.call(true),
      showCurrency: _foreign(account),
      // El sitio del pie se guarda desde el principio: cuando llegan las cifras
      // del mes el saldo no se mueve.
      foot: widget.month == null && widget.action == null
          ? null
          : AccountCardFoot(
              account: account,
              month: widget.month ?? '',
              flow: widget.flow,
              action: widget.action,
              onAction: () => widget.onAction?.call(account),
            ),
    );
  }

  Widget _draggable(Account account, double width, double height) {
    final card = _face(
      account,
      key: homeWalletFrontKey(account.id),
      width: width,
      height: height,
    );
    // La misma etiqueta que en el detalle: la tarjeta crece hasta él en lugar
    // de aparecer otra pantalla encima.
    final hero = AccountCardFlight(id: account.id, child: card);
    if (widget.accounts.length < 2) return hero;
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

/// La parte de arriba de una cuenta que asoma detrás de otra: icono, nombre y
/// saldo, sobre su color en degradado.
class _WalletStrip extends StatelessWidget {
  const _WalletStrip({
    super.key,
    required this.account,
    required this.onTap,
    this.roomy = false,
    this.current = false,
  });
  final Account account;
  final VoidCallback onTap;

  /// Con el mazo abierto hay más aire entre tarjetas.
  final bool roomy;

  /// Con el mazo abierto, la que va delante.
  final bool current;

  @override
  Widget build(BuildContext context) {
    final (:base, :end, :gradient, :ink) = accountCardPaint(account);
    final privacy = PrivacyScope.of(context);
    final balance = privacy.total(account.balance, account.currency);
    return Semantics(
      button: true,
      label: '${account.name}, $balance',
      selected: roomy ? current : null,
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
        child: Sinks(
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
                    child: AnimatedPadding(
                      duration: motionDuration(context, PistoMotion.standard),
                      curve: PistoMotion.curve,
                      padding: EdgeInsets.fromLTRB(18, roomy ? 18 : 11, 18, 0),
                      child: LayoutBuilder(
                        builder: (context, box) => Row(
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
                            if (current) ...[
                              Icon(LucideIcons.check, size: 16, color: ink),
                              const SizedBox(width: 6),
                            ],
                            // Un saldo largo se encoge antes que dejar sin sitio
                            // al nombre.
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: box.maxWidth * .6,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  balance,
                                  style: TextStyle(
                                    color: ink,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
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
        ),
      ),
    );
  }
}

/// El título de un grupo con el mazo abierto; el primero lleva «Cerrar».
class _GroupTitle extends StatelessWidget {
  const _GroupTitle({required this.title, this.onClose});
  final String title;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
      ),
      if (onClose != null)
        TextButton.icon(
          onPressed: onClose,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          icon: const Icon(LucideIcons.chevronsDownUp, size: 16),
          label: const Text('Cerrar'),
        ),
    ],
  );
}

/// Lo que suma al total sin tener tarjeta: las archivadas con saldo.
class _ArchivedLine extends StatelessWidget {
  const _ArchivedLine({
    required this.accounts,
    required this.currency,
    this.onTap,
  });
  final List<Account> accounts;
  final String currency;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final sum = accounts.fold(BigInt.zero, (sum, a) => sum + a.balance);
    return Sinks(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Icon(LucideIcons.archive, size: 15, color: style?.color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  accounts.length == 1
                      ? '1 archivada que aún suma'
                      : '${accounts.length} archivadas que aún suman',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                PrivacyScope.of(context).total(sum, currency),
                style: style?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La que llega se pinta sobre la que se va, que sigue entera debajo: si las dos
/// se fundieran a la vez se vería a través de la tarjeta.
class _Cover extends StatelessWidget {
  const _Cover({required this.animation, required this.child});
  final Animation<double> animation;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (_, child) => Opacity(
      opacity: animation.status == AnimationStatus.reverse
          ? 1
          : animation.value,
      child: child,
    ),
    child: child,
  );
}

/// Aparece con un fundido, cuando las tarjetas ya casi llegaron.
class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
    duration: motionDuration(context, const Duration(milliseconds: 320)),
    curve: const Interval(.35, 1, curve: Curves.easeOut),
    builder: (_, t, child) => Opacity(opacity: t, child: child),
    child: child,
  );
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
