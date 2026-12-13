import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/money_text.dart';
import '../workspaces/finance_repository.dart';
import 'account_style.dart';

const accountCardDesigns = {
  'plain': 'Liso',
  'gradient': 'Degradado',
  'rings': 'Anillos',
  'waves': 'Ondas',
  'diagonal': 'Diagonal',
  'dots': 'Puntos',
  'grid': 'Cuadrícula',
  'topo': 'Topográfico',
  'stripes': 'Rayas',
  'mesh': 'Malla',
  'monogram': 'Monograma',
};

/// Los últimos 4 dígitos que se ven en la tarjeta, sacados del nombre de la
/// cuenta: «BAC 0045821» → «5821». Pisto no guarda números de cuenta, así que no
/// se piden aparte. Un año suelto («Ahorro 2025») no cuenta como número.
String? accountDigits(String name) {
  final groups = RegExp(r'\d{4,}').allMatches(name).map((m) => m.group(0)!);
  if (groups.isEmpty) return null;
  final number = groups.last;
  if (number.length == 4) {
    final year = int.parse(number);
    if (year >= 1900 && year <= 2099) return null;
  }
  return number.substring(number.length - 4);
}

/// Una muestra pequeña de un fondo sobre un color: lo que se elige en el
/// editor. La elegida lleva borde de tinta.
class AccountCardSwatch extends StatelessWidget {
  const AccountCardSwatch({
    super.key,
    required this.color,
    required this.design,
    required this.selected,
  });
  final Color color;
  final String design;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Color.lerp(color, Colors.black, .26)!;
    final ink =
        1.05 / (color.computeLuminance() + .05) >=
            (color.computeLuminance() + .05) / .05
        ? Colors.white
        : Colors.black;
    return AnimatedContainer(
      duration: motionDuration(context, PistoMotion.standard),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? scheme.onSurface : Colors.transparent,
          width: 2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            gradient: design == 'gradient'
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color, dark],
                  )
                : null,
          ),
          child: CustomPaint(
            painter: _patterned.contains(design)
                ? AccountCardPattern(ink, design)
                : null,
            child: const SizedBox(width: 68, height: 44),
          ),
        ),
      ),
    );
  }
}

/// Icono de cada fondo en el selector del editor.
IconData accountCardDesignIcon(String design) => switch (design) {
  'gradient' => LucideIcons.blend,
  'rings' => LucideIcons.circle,
  'waves' => LucideIcons.waves,
  'diagonal' => LucideIcons.slash,
  'dots' => LucideIcons.grip,
  'grid' => LucideIcons.grid3x3,
  'topo' => LucideIcons.mountain,
  'stripes' => LucideIcons.alignJustify,
  'mesh' => LucideIcons.spline,
  'monogram' => LucideIcons.type,
  _ => LucideIcons.square,
};

/// Si el fondo [design] se dibuja con trazos sobre el color de la tarjeta.
bool accountCardPatterned(String? design) => _patterned.contains(design);

/// Los fondos que se dibujan con trazos sobre el color de la tarjeta.
const _patterned = {
  'rings',
  'waves',
  'diagonal',
  'dots',
  'grid',
  'topo',
  'stripes',
  'mesh',
  'monogram',
};

/// Shared presentation in Accounts, Movements and the appearance preview.
class AccountWalletCard extends StatelessWidget {
  const AccountWalletCard({
    super.key,
    this.account,
    this.accountCount = 0,
    this.onTap,
    this.selected = true,
    this.compact = false,
    this.dense = false,
    this.totals = const {},
  });
  final Account? account;
  final int accountCount;

  /// En la tarjeta «Todas las cuentas»: el saldo total por moneda, la principal
  /// primero. Sin él la tarjeta solo dice cuántas cuentas hay.
  final Map<String, BigInt> totals;
  final VoidCallback? onTap;
  final bool selected, compact;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final base = account == null
        ? Theme.of(context).colorScheme.inverseSurface
        : accountDisplayColor(account!.kind, account!.color);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: base),
      duration: motionDuration(context, const Duration(milliseconds: 260)),
      builder: (context, color, _) => _surface(context, color ?? base),
    );
  }

  Widget _surface(BuildContext context, Color base) {
    final value = account;
    final design = value?.cardDesign ?? 'plain';
    final end = design == 'gradient'
        ? Color.lerp(base, Colors.black, .26)!
        : base;
    final whiteContrast = 1.05 / (base.computeLuminance() + .05);
    final blackContrast = (end.computeLuminance() + .05) / .05;
    final ink = whiteContrast >= blackContrast ? Colors.white : Colors.black;
    final name = value?.name ?? 'Todas las cuentas';
    final radius = BorderRadius.circular(compact ? 22 : 26);
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: selected ? null : name,
      excludeSemantics: !selected,
      child: AnimatedContainer(
        duration: motionDuration(context, const Duration(milliseconds: 260)),
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: selected ? .16 : .06),
              blurRadius: selected ? 24 : 10,
              offset: Offset(0, selected ? 10 : 4),
            ),
          ],
        ),
        child: Material(
          color: base,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: ink.withValues(alpha: .14), width: .7),
          ),
          child: InkWell(
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                gradient: design == 'gradient'
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [base, end],
                      )
                    : null,
              ),
              child: CustomPaint(
                painter: _patterned.contains(design)
                    ? AccountCardPattern(ink, design)
                    : null,
                child: Padding(
                  padding: EdgeInsets.all(compact ? 17 : 21),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: ink),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: ink.withValues(alpha: .10),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                value == null
                                    ? LucideIcons.layers
                                    : accountDisplayIcon(
                                        value.kind,
                                        value.icon,
                                      ),
                                color: ink,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: compact ? 15 : 16,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -.25,
                                    ),
                                  ),
                                  if (!dense && (selected || compact)) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      value == null
                                          ? (accountCount == 1
                                                ? '1 cuenta'
                                                : '$accountCount cuentas')
                                          : accountKindStyle(value.kind).label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: ink.withValues(alpha: .72),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            // Los últimos 4 dígitos, como en una tarjeta de verdad.
                            if (value != null &&
                                accountDigits(value.name) != null) ...[
                              const SizedBox(width: 8),
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '•••• ${accountDigits(value.name)}',
                                  style: TextStyle(
                                    fontSize: compact ? 12 : 13,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.2,
                                    color: ink.withValues(alpha: .85),
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const Spacer(),
                        if (!dense && (value != null || totals.isNotEmpty))
                          Text(
                            value == null ? 'Saldo total' : 'Saldo actual',
                            style: TextStyle(
                              fontSize: 12,
                              color: ink.withValues(alpha: .72),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: value == null && totals.isNotEmpty
                                  ? MoneyText(
                                      totals.values.first,
                                      totals.keys.first,
                                      size: compact ? 26 : 34,
                                      weight: FontWeight.w600,
                                      color: ink,
                                      softColor: ink.withValues(alpha: .7),
                                      hidden: PrivacyScope.of(context)
                                          .hideTotals,
                                      semanticsPrefix: 'Saldo total',
                                    )
                                  : value == null
                                  ? FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '$accountCount cuentas',
                                        style: TextStyle(
                                          fontSize: compact ? 25 : 32,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: -1,
                                        ),
                                      ),
                                    )
                                  // El saldo con la tipografía de cifras de la
                                  // app; rueda cuando cambia.
                                  : MoneyText(
                                      value.balance,
                                      value.currency,
                                      size: compact ? 26 : 34,
                                      weight: FontWeight.w600,
                                      color: ink,
                                      softColor: ink.withValues(alpha: .7),
                                      hidden: PrivacyScope.of(context)
                                          .hideTotals,
                                      semanticsPrefix: 'Saldo actual',
                                    ),
                            ),
                            // Las demás monedas, pequeñas a la derecha: no se
                            // suman pesos con dólares.
                            if (value == null && totals.length > 1) ...[
                              const SizedBox(width: 8),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final entry in totals.entries.skip(1))
                                      Text(
                                        PrivacyScope.of(context)
                                            .total(entry.value, entry.key),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: ink.withValues(alpha: .8),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            if (value != null) ...[
                              const SizedBox(width: 8),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: Text(
                                  value.currency,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: ink.withValues(alpha: .72),
                                  ),
                                ),
                              ),
                            ],
                          ],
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

/// El fondo elegido para la tarjeta de una cuenta (anillos, ondas, puntos…),
/// trazado muy suave en el color del texto.
class AccountCardPattern extends CustomPainter {
  const AccountCardPattern(this.ink, this.design);
  final Color ink;
  final String design;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ink.withValues(alpha: .10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (design == 'grid') {
      paint.color = ink.withValues(alpha: .08);
      for (double x = 18; x < size.width; x += 18) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
      for (double y = 18; y < size.height; y += 18) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    } else if (design == 'stripes') {
      paint.color = ink.withValues(alpha: .08);
      for (double y = 6; y < size.height; y += 7) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    } else if (design == 'mesh') {
      // Puntos al tresbolillo, más densos hacia la esquina de arriba a la
      // derecha, como una trama de imprenta.
      paint.style = PaintingStyle.fill;
      var row = 0;
      for (double y = 6; y < size.height; y += 11, row++) {
        for (double x = row.isEven ? 6 : 11.5; x < size.width; x += 11) {
          final fade = (x / size.width) * (1 - y / size.height);
          final radius = .4 + 1.6 * fade;
          canvas.drawCircle(Offset(x, y), radius, paint);
        }
      }
    } else if (design == 'topo') {
      // Curvas de nivel: anillos irregulares alrededor de una «cima».
      final center = Offset(size.width * .78, size.height * .3);
      for (var level = 1; level <= 9; level++) {
        final base = level * 17.0;
        final path = Path();
        for (var step = 0; step <= 72; step++) {
          final angle = step / 72 * 2 * math.pi;
          final wobble =
              1 +
              .12 * math.sin(angle * 3 + level * .7) +
              .06 * math.cos(angle * 5 - level);
          final point =
              center +
              Offset(math.cos(angle), math.sin(angle) * .78) * base * wobble;
          step == 0
              ? path.moveTo(point.dx, point.dy)
              : path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path..close(), paint);
      }
    } else if (design == 'monogram') {
      // La «p» de Pisto repetida y girada, muy tenue.
      final letter = TextPainter(
        text: TextSpan(
          text: 'p',
          style: TextStyle(
            color: ink.withValues(alpha: .09),
            fontFamily: PistoTokens.fontFamily,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      var row = 0;
      for (double y = -10; y < size.height + 20; y += 30, row++) {
        for (double x = row.isEven ? -6 : 12; x < size.width + 20; x += 36) {
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(-.26);
          letter.paint(canvas, Offset.zero);
          canvas.restore();
        }
      }
      letter.dispose();
    } else if (design == 'diagonal') {
      for (double x = -size.height; x < size.width; x += 24) {
        canvas.drawLine(
          Offset(x, size.height),
          Offset(x + size.height, 0),
          paint,
        );
      }
    } else if (design == 'dots') {
      paint.style = PaintingStyle.fill;
      for (double x = size.width * .52; x < size.width; x += 16) {
        for (double y = 12; y < size.height; y += 16) {
          canvas.drawCircle(Offset(x, y), 1.6, paint);
        }
      }
    } else if (design == 'waves') {
      for (var i = 0; i < 6; i++) {
        final y = size.height * .25 + i * 20;
        final path = Path()
          ..moveTo(size.width * .35, y)
          ..cubicTo(
            size.width * .6,
            y - 65,
            size.width * .8,
            y + 65,
            size.width + 10,
            y - 15,
          );
        canvas.drawPath(path, paint);
      }
    } else {
      for (var i = 0; i < 4; i++) {
        canvas.drawCircle(
          Offset(size.width + 30 - i * 22, size.height + 10),
          110 + i * 14,
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(AccountCardPattern oldDelegate) =>
      ink != oldDelegate.ink || design != oldDelegate.design;
}

class AccountWalletStack extends StatefulWidget {
  const AccountWalletStack({
    super.key,
    required this.accounts,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });
  final List<Account> accounts;
  final String selected;
  final ValueChanged<String> onSelected;
  final bool enabled;
  @override
  State<AccountWalletStack> createState() => _AccountWalletStackState();
}

class _AccountWalletStackState extends State<AccountWalletStack> {
  double _drag = 0;
  void _step(int delta) {
    if (!widget.enabled || widget.accounts.length < 2) return;
    final index = widget.accounts.indexWhere((a) => a.id == widget.selected);
    Haptics.snap();
    widget.onSelected(
      widget.accounts[(index + delta) % widget.accounts.length].id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.accounts;
    if (accounts.isEmpty) return const SizedBox.shrink();
    final selected =
        accounts.where((a) => a.id == widget.selected).firstOrNull ??
        accounts.first;
    final index = accounts.indexOf(selected);
    final others = List.generate(
      math.min(3, accounts.length - 1),
      (i) => accounts[(index + i + 1) % accounts.length],
    );
    // La que asoma justo detrás de la de delante es la siguiente; la de más
    // atrás, la última. Así, al lanzar la de delante, pasa al frente la que se
    // veía detrás.
    final order = [...others.reversed, selected];
    final height =
        206.0 +
        math.max(0, MediaQuery.textScalerOf(context).scale(16) - 16) * 6;
    return Column(
      children: [
        GestureDetector(
          onHorizontalDragStart: widget.enabled ? (_) => _drag = 0 : null,
          onHorizontalDragUpdate: widget.enabled
              ? (event) => setState(() => _drag += event.delta.dx)
              : null,
          onHorizontalDragEnd: widget.enabled
              ? (event) {
                  final velocity = event.primaryVelocity ?? 0;
                  // Se lance hacia donde se lance, la de delante se va al fondo.
                  if (_drag.abs() > 40 || velocity.abs() > 250) _step(1);
                  setState(() => _drag = 0);
                }
              : null,
          onHorizontalDragCancel: () => setState(() => _drag = 0),
          child: SizedBox(
            height: height + (order.length - 1) * 48,
            child: Stack(
              children: [
                for (final (position, account) in order.indexed)
                  AnimatedPositioned(
                    key: ValueKey(account.id),
                    duration: motionDuration(
                      context,
                      const Duration(milliseconds: 360),
                    ),
                    curve: Curves.easeOutCubic,
                    top: position * 48,
                    left: (order.length - 1 - position) * 5,
                    right: (order.length - 1 - position) * 5,
                    height: height,
                    child: AnimatedContainer(
                      // Al soltarla vuelve a su sitio con un resorte; mientras
                      // se arrastra sigue al dedo casi sin retraso.
                      duration: motionDuration(
                        context,
                        _drag == 0
                            ? PistoMotion.springDuration
                            : const Duration(milliseconds: 40),
                      ),
                      curve: _drag == 0 ? PistoMotion.spring : Curves.linear,
                      transformAlignment: Alignment.center,
                      transform:
                          account.id == selected.id && !reduceMotion(context)
                          ? (Matrix4.rotationZ(
                              (_drag * .00035).clamp(-.045, .045),
                            )..setTranslationRaw(
                              (_drag * .14).clamp(-28, 28),
                              0,
                              0,
                            ))
                          : Matrix4.identity(),
                      child: AccountWalletCard(
                        account: account,
                        selected: account.id == selected.id,
                        onTap: widget.enabled
                            ? () => widget.onSelected(account.id)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (accounts.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Cuenta anterior',
                onPressed: widget.enabled ? () => _step(-1) : null,
                icon: const Icon(LucideIcons.chevronLeft),
              ),
              Flexible(
                child: Text(
                  'Cuenta ${index + 1} de ${accounts.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              IconButton(
                tooltip: 'Cuenta siguiente',
                onPressed: widget.enabled ? () => _step(1) : null,
                icon: const Icon(LucideIcons.chevronRight),
              ),
            ],
          ),
      ],
    );
  }
}
