import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/widgets/money_text.dart';
import '../movements/movement_repository.dart' show MoneyFlow;
import '../workspaces/finance_repository.dart';
import 'account_mini_card.dart';
import 'account_style.dart';
import 'account_wallet.dart';
import '../../core/widgets/pressable.dart';

const double accountCardRadius = 24;

/// Cómo se llama el saldo de una cuenta en su tarjeta, y la cifra que va debajo.
/// Una tarjeta de crédito en negativo es dinero que debes, no saldo disponible; y
/// una cuenta que no suma lo dice ahí mismo, para que el total de arriba cuadre.
/// Con los saldos ocultos tampoco se dice que hay una deuda.
({String label, BigInt amount}) accountBalance(
  Account account, {
  bool hidden = false,
}) {
  final debt =
      account.kind == 'credit' && account.balance.isNegative && !hidden;
  return (
    label: switch ((debt, account.included)) {
      (true, true) => 'Debes',
      (true, false) => 'Debes, aparte de tu total',
      (false, true) => 'Saldo disponible',
      (false, false) => 'Saldo, aparte de tu total',
    },
    amount: debt ? -account.balance : account.balance,
  );
}

/// La tarjeta de una cuenta como en el diseño: su color con dos ondas, un
/// destello al aparecer, el icono, el nombre y el saldo. La usan Inicio (al
/// frente de la billetera) y el detalle de la cuenta.
class AccountFrontCard extends StatefulWidget {
  const AccountFrontCard({
    super.key,
    required this.account,
    this.onTap,
    this.onNext,
    this.onPrevious,
    this.footer,
    this.counter,
    this.onCounter,
    this.showCurrency = true,
    this.foot,
    this.height,
    this.nameLines = 1,
  });
  final Account account;
  final VoidCallback? onTap, onNext, onPrevious;

  /// Una línea suave bajo el saldo («68 % de todo tu dinero»).
  final String? footer;

  /// «2 de 7»: su lugar entre las cuentas. Tocarlo ([onCounter]) las abre todas.
  final String? counter;
  final VoidCallback? onCounter;

  /// La moneda en la esquina, si no hay [counter]. Sobra cuando es la del
  /// espacio: el símbolo del saldo ya la dice.
  final bool showCurrency;

  /// Lo de abajo del todo, tras una línea ([AccountCardFoot]).
  final Widget? foot;

  /// El alto de su contenido. Si el hueco es menor (mientras el mazo se abre o se
  /// cierra) la tarjeta se pliega: lo de abajo se tapa en vez de apretarse.
  final double? height;

  /// En cuántos renglones pueden ir el nombre y el pie, si no caben en uno.
  final int nameLines;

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

  Widget _fold(Widget content) => widget.height == null
      ? content
      : OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: widget.height,
          maxHeight: widget.height,
          child: content,
        );

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final (:base, :end, :gradient, :ink) = accountCardPaint(account);
    final privacy = PrivacyScope.of(context);
    final soft = ink.withValues(alpha: .76);
    final (:label, :amount) = accountBalance(
      account,
      hidden: privacy.hideTotals,
    );
    // La tarjeta es un botón y sus atajos, otros: cada uno se lee aparte.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      button: widget.onTap != null,
      onTap: widget.onTap,
      label:
          '${account.name}, ${label.toLowerCase()}, ${privacy.total(amount, account.currency)}',
      hint: widget.onTap == null
          ? null
          : widget.onNext == null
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
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(accountCardRadius),
          boxShadow: [
            BoxShadow(
              color: base.withValues(alpha: .32),
              blurRadius: 30,
              offset: const Offset(0, 16),
              spreadRadius: -6,
            ),
          ],
        ),
        child: Sinks(
          child: Material(
            color: base,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(accountCardRadius),
            ),
            child: InkWell(
              excludeFromSemantics: true,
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
                  // El fondo que la persona eligió para esta cuenta.
                  painter: accountCardPatterned(account.cardDesign)
                      ? AccountCardPattern(ink, account.cardDesign)
                      : null,
                  foregroundPainter: _ShinePainter(_shine),
                  child: _fold(
                    Padding(
                      // Los atajos miden 48 para el dedo y menos a la vista: el
                      // margen de arriba y de abajo ya cuenta con esa diferencia.
                      padding: EdgeInsets.fromLTRB(
                        18,
                        9,
                        18,
                        widget.foot == null ? 16 : 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: ink.withValues(alpha: .18),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(
                                    accountDisplayIcon(
                                      account.kind,
                                      account.icon,
                                    ),
                                    size: 18,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ExcludeSemantics(
                                    child: Text(
                                      account.name,
                                      maxLines: widget.nameLines,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: ink,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (widget.counter != null)
                                  _Counter(
                                    label: widget.counter!,
                                    ink: ink,
                                    onTap: widget.onCounter,
                                  )
                                else if (widget.showCurrency)
                                  _CurrencyChip(account.currency, ink),
                              ],
                            ),
                          ),
                          const Spacer(),
                          ExcludeSemantics(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label,
                                  style: TextStyle(
                                    color: soft,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                MoneyText(
                                  amount,
                                  account.currency,
                                  size: 32,
                                  weight: FontWeight.w800,
                                  color: ink,
                                  softColor: soft,
                                  hidden: privacy.hideTotals,
                                ),
                              ],
                            ),
                          ),
                          if (widget.footer != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.footer!,
                              maxLines: widget.nameLines,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: soft,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          if (widget.foot != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              height: 1,
                              color: ink.withValues(alpha: .16),
                            ),
                            const SizedBox(height: 4),
                            widget.foot!,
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
      ),
    );
  }
}

class _CurrencyChip extends StatelessWidget {
  const _CurrencyChip(this.currency, this.ink);
  final String currency;
  final Color ink;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: ink.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(999),
    ),
    child: ExcludeSemantics(
      child: Text(
        currency,
        style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// «2 de 7»: dice cuántas cuentas hay y las abre todas.
class _Counter extends StatelessWidget {
  const _Counter({required this.label, required this.ink, this.onTap});
  final String label;
  final Color ink;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: ink,
      disabledForegroundColor: ink,
      backgroundColor: ink.withValues(alpha: .18),
      disabledBackgroundColor: ink.withValues(alpha: .18),
      padding: const EdgeInsets.fromLTRB(11, 5, 8, 5),
      minimumSize: const Size(0, 30),
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.padded,
      shape: const StadiumBorder(),
      textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, semanticsLabel: 'Cuenta $label. Ver todas las cuentas'),
        const SizedBox(width: 4),
        const Icon(LucideIcons.chevronsUpDown, size: 14),
      ],
    ),
  );
}

/// El pie de la tarjeta de delante en Inicio: lo que entró y salió este mes por
/// esa cuenta y el atajo que más se usa en ella. Lo que está en cero no se dice.
class AccountCardFoot extends StatelessWidget {
  const AccountCardFoot({
    super.key,
    required this.account,
    required this.month,
    this.flow,
    this.action,
    this.onAction,
  });
  final Account account;

  /// El mes abreviado («dic»).
  final String month;

  /// Sin él (no ha llegado o falló) no se dice nada.
  final MoneyFlow? flow;

  /// El atajo («Transferir», «Pagar»); sin él no hay botón.
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final (:base, end: _, gradient: _, :ink) = accountCardPaint(account);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final icon = account.kind == 'credit'
        ? LucideIcons.creditCard
        : LucideIcons.arrowLeftRight;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: motionDuration(context, PistoMotion.standard),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, ?current],
                ),
                child: flow == null
                    ? const SizedBox.shrink()
                    // Dos importes largos se encogen antes que cortarse.
                    : FittedBox(
                        key: ValueKey(account.id),
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _figures(context, flow!, ink),
                      ),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 8),
              // En una pantalla angosta, o con letra grande, solo el icono.
              if (box.maxWidth < 270 * scale)
                IconButton(
                  onPressed: onAction,
                  tooltip: action,
                  style: IconButton.styleFrom(
                    foregroundColor: base,
                    backgroundColor: ink,
                    minimumSize: const Size(44, 36),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.padded,
                    shape: const StadiumBorder(),
                  ),
                  icon: Icon(icon, size: 17),
                )
              else
                FilledButton.icon(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    foregroundColor: base,
                    backgroundColor: ink,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.padded,
                    shape: const StadiumBorder(),
                    textStyle: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  icon: Icon(icon, size: 15),
                  label: Text(action!),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _figures(BuildContext context, MoneyFlow flow, Color ink) {
    final soft = ink.withValues(alpha: .76);
    // Resume movimientos: se oculta con cualquiera de las dos preferencias.
    final privacy = PrivacyScope.of(context);
    Widget figure(String label, BigInt value) => Semantics(
      label: '$label ${privacy.summary(value, account.currency)}',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: soft,
              fontSize: 11.5,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            privacy.summary(value, account.currency),
            style: TextStyle(
              color: ink,
              fontSize: 13.5,
              height: 1.25,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    final came = flow.income > BigInt.zero, went = flow.expense > BigInt.zero;
    if (!came && !went) {
      return Text(
        'Sin gastos ni ingresos en $month.',
        style: TextStyle(
          color: soft,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (came) figure('Entró en $month.', flow.income),
        if (came && went) const SizedBox(width: 18),
        if (went)
          figure(
            account.kind == 'credit'
                ? 'Compraste en $month.'
                : came
                ? 'Salió'
                : 'Salió en $month.',
            flow.expense,
          ),
      ],
    );
  }
}

/// La tarjeta crece desde la billetera hasta el detalle de la cuenta, y vuelve.
/// Las dos llevan cosas distintas abajo, así que por el camino una se funde en la
/// otra en lugar de cambiar de golpe.
class AccountCardFlight extends StatelessWidget {
  const AccountCardFlight({super.key, required this.id, required this.child});
  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) => HeroMode(
    enabled: !reduceMotion(context),
    child: Hero(
      tag: 'account-card-$id',
      flightShuttleBuilder: (_, animation, direction, from, to) {
        // La animación es la del detalle: va de 0 a 1 al abrirlo y vuelve.
        final opening = direction == HeroFlightDirection.push;
        final wallet = ((opening ? from : to).widget as Hero).child;
        final detail = ((opening ? to : from).widget as Hero).child;
        return Stack(
          fit: StackFit.expand,
          children: [
            wallet,
            FadeTransition(opacity: animation, child: detail),
          ],
        );
      },
      child: child,
    ),
  );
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
