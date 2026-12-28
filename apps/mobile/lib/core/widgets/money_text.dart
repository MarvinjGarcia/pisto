import 'package:flutter/material.dart';

import '../brand/boot_curtain.dart';

import '../money_format.dart';
import '../motion/motion.dart';
import '../privacy.dart';

/// Un importe con la tipografía de Pisto: la cifra manda y el símbolo y los
/// centavos van más pequeños y en tono suave («L 123,242.00»). Es el estilo del
/// saldo de Inicio, compartido por tarjetas, detalle y estadísticas para que un
/// importe se lea igual en toda la app.
///
/// El texto completo es exactamente el de [formatAmount] (mismo signo, mismo
/// espacio tras el símbolo; ver [spacedSymbol]), así que buscarlo o leerlo da
/// lo mismo que antes. Oculto, es la máscara de privacidad sola.
///
/// Movimiento: cuando [value] cambia, la cifra «rueda» del valor anterior al
/// nuevo; con [countOnAppear] además cuenta desde cero al aparecer. La cuenta
/// usa aritmética exacta (`BigInt`) y el último cuadro es siempre [value]. Los
/// lectores de pantalla oyen solo el valor final. Con «reducir animaciones» no
/// hay ni cuenta ni rueda.
class MoneyText extends StatefulWidget {
  const MoneyText(
    this.value,
    this.currency, {
    super.key,
    this.size = 32,
    this.weight = FontWeight.w700,
    this.color,
    this.softColor,
    this.negativeColor,
    this.signed = false,
    this.hidden = false,
    this.countOnAppear = false,
    this.semanticsPrefix,
    this.alignment = Alignment.centerLeft,
    this.spacedSymbol = false,
    this.decoration,
  });

  /// Importe en unidades menores (centavos).
  final BigInt value;
  final String currency;

  /// Tamaño de la cifra; símbolo y centavos se derivan de él.
  final double size;
  final FontWeight weight;

  /// Color de la cifra (por defecto, el del texto) y del símbolo y los
  /// centavos (por defecto, la cifra a 60 %).
  final Color? color, softColor;

  /// Si se da, los negativos se pintan enteros de este color.
  final Color? negativeColor;

  /// Positivos con «+».
  final bool signed;

  /// Muestra la máscara de privacidad en lugar del importe.
  final bool hidden;

  /// Cuenta desde cero la primera vez que aparece.
  final bool countOnAppear;

  /// Lo que se lee antes del importe («Saldo total»…).
  final String? semanticsPrefix;

  /// Hacia dónde se encoge si no cabe.
  final AlignmentGeometry alignment;

  /// Separa siempre el símbolo de la cifra («$ 1,200.00»). En tamaños grandes
  /// el símbolo pequeño pegado a la cifra se pierde; en el resto, el texto es
  /// el de [formatAmount] tal cual.
  final bool spacedSymbol;

  /// Por ejemplo, tachado para un movimiento anulado.
  final TextDecoration? decoration;

  /// Lo que ocupa a lo ancho [value] entero, sin encoger, con las mismas letras
  /// con que se pinta. Para saber si a su lado cabe algo más.
  static double widthOf(
    BuildContext context,
    BigInt value,
    String currency, {
    double size = 32,
    FontWeight weight = FontWeight.w700,
    bool spacedSymbol = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        style: DefaultTextStyle.of(context).style,
        children: [
          _moneySpan(
            moneyParts(value, currency),
            size: size,
            weight: weight,
            spacedSymbol: spacedSymbol,
          ),
        ],
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  State<MoneyText> createState() => _MoneyTextState();
}

class _MoneyTextState extends State<MoneyText> {
  late BigInt _from = widget.countOnAppear ? BigInt.zero : widget.value;
  int _serial = 0;

  /// La cortina del arranque aún tapa la pantalla: la cuenta espera en cero
  /// para que se vea al abrirse, no detrás.
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    if (widget.countOnAppear && BootCurtain.holding.value) {
      _waiting = true;
      BootCurtain.holding.addListener(_release);
    }
  }

  void _release() {
    if (BootCurtain.holding.value || !mounted) return;
    BootCurtain.holding.removeListener(_release);
    setState(() {
      _waiting = false;
      _serial++;
    });
  }

  @override
  void dispose() {
    BootCurtain.holding.removeListener(_release);
    super.dispose();
  }

  @override
  void didUpdateWidget(MoneyText old) {
    super.didUpdateWidget(old);
    if (old.currency != widget.currency) {
      // Otra moneda no es «el mismo número que cambió»: salta, no rueda.
      _from = widget.value;
      _serial++;
    } else if (old.value != widget.value) {
      _from = old.value;
      _serial++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.value;
    final still = reduceMotion(context);
    if (_waiting && !still && !widget.hidden) {
      return Semantics(
        label: widget.semanticsPrefix == null
            ? formatAmount(target, widget.currency, signed: widget.signed)
            : '${widget.semanticsPrefix} ${formatAmount(target, widget.currency, signed: widget.signed)}',
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: widget.alignment,
          child: _spans(context, _from),
        ),
      );
    }
    final animate = !widget.hidden && !still && _from != target;
    final prefix = widget.semanticsPrefix;
    final spoken = widget.hidden
        ? 'oculto'
        : formatAmount(target, widget.currency, signed: widget.signed);
    return Semantics(
      label: prefix == null ? spoken : '$prefix $spoken',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: widget.alignment,
        child: animate
            ? TweenAnimationBuilder<double>(
                key: ValueKey(_serial),
                tween: Tween(begin: 0, end: 1),
                // La primera cuenta (desde cero) es un poco más larga.
                duration: motionDuration(
                  context,
                  Duration(
                    milliseconds: _from == BigInt.zero && widget.countOnAppear
                        ? 950
                        : 700,
                  ),
                ),
                curve: Curves.easeOutCubic,
                builder: (context, t, _) => _spans(context, _between(t)),
              )
            : _spans(context, target),
      ),
    );
  }

  /// El importe a una fracción [t] del camino, exacto en los extremos.
  BigInt _between(double t) {
    if (t >= 1) return widget.value;
    final step = BigInt.from((t * 1000).round());
    return _from + (widget.value - _from) * step ~/ BigInt.from(1000);
  }

  Widget _spans(BuildContext context, BigInt shown) {
    final theme = Theme.of(context);
    final negative = widget.value.isNegative && !widget.hidden;
    final base = negative && widget.negativeColor != null
        ? widget.negativeColor!
        : widget.color ??
              DefaultTextStyle.of(context).style.color ??
              theme.colorScheme.onSurface;
    final soft = negative && widget.negativeColor != null
        ? base
        : widget.softColor ?? base.withValues(alpha: .6);
    final parts = moneyParts(
      shown,
      widget.currency,
      signed: widget.signed,
      // El signo sigue al valor real: mientras rueda de −5 a +5 no parpadea.
      negative: widget.value.isNegative,
    );
    return Text.rich(
      _moneySpan(
        parts,
        size: widget.size,
        weight: widget.weight,
        spacedSymbol: widget.spacedSymbol,
        hidden: widget.hidden,
        color: base,
        softColor: soft,
        decoration: widget.decoration,
      ),
      maxLines: 1,
      softWrap: false,
    );
  }
}

/// Las letras de un importe: la cifra grande y, a la mitad, el símbolo y los
/// centavos. Con [hidden], solo la máscara, como el resto de importes ocultos.
TextSpan _moneySpan(
  ({String lead, String units, String cents}) parts, {
  required double size,
  required FontWeight weight,
  required bool spacedSymbol,
  bool hidden = false,
  Color? color,
  Color? softColor,
  TextDecoration? decoration,
}) {
  final lead = spacedSymbol && !parts.lead.endsWith(' ')
      ? '${parts.lead} '
      : parts.lead;
  final small = TextStyle(
    fontSize: size * .5,
    fontWeight: FontWeight.w600,
    color: softColor,
    letterSpacing: 0,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  return TextSpan(
    style: TextStyle(decoration: decoration, decorationColor: color),
    children: [
      if (!hidden) TextSpan(text: lead, style: small),
      TextSpan(
        text: hidden ? maskedAmount : parts.units,
        style: TextStyle(
          fontSize: size,
          height: 1.1,
          fontWeight: weight,
          letterSpacing: -size * .025,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      if (!hidden) TextSpan(text: parts.cents, style: small),
    ],
  );
}

/// Las tres piezas de [formatAmount]: lo que va delante de la cifra (signo,
/// símbolo y espacio), la cifra con sus comas y los centavos con su punto.
/// Unidas dan exactamente `formatAmount(value, currency, signed: signed)`.
///
/// [negative] fuerza el signo (útil mientras una cifra rueda hacia su valor).
({String lead, String units, String cents}) moneyParts(
  BigInt value,
  String currency, {
  bool signed = false,
  bool? negative,
}) {
  final isNegative = negative ?? value.isNegative;
  final text = formatAmount(
    isNegative ? -value.abs() : value.abs(),
    currency,
    signed: signed,
  );
  final dot = text.lastIndexOf('.');
  final firstDigit = text.indexOf(RegExp(r'\d'));
  return (
    lead: text.substring(0, firstDigit),
    units: text.substring(firstDigit, dot),
    cents: text.substring(dot),
  );
}
