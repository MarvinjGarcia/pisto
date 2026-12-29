import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/row_card.dart';
import '../workspaces/finance_repository.dart';
import 'account_front_card.dart';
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

/// Cómo va quedando la tarjeta de una cuenta mientras se crea o se edita: su color,
/// su fondo, su nombre y su saldo. El color cambia fundiéndose.
class AccountWalletCard extends StatelessWidget {
  const AccountWalletCard({super.key, required this.account, this.action});
  final Account account;

  /// Un botón en la esquina de abajo; recibe el color de la tinta y el de fondo.
  final Widget Function(Color ink, Color base)? action;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
    tween: ColorTween(end: accountDisplayColor(account.kind, account.color)),
    duration: motionDuration(context, const Duration(milliseconds: 260)),
    builder: (context, color, _) => _surface(context, color!),
  );

  Widget _surface(BuildContext context, Color base) {
    final design = account.cardDesign;
    final end = design == 'gradient'
        ? Color.lerp(base, Colors.black, .26)!
        : base;
    final whiteContrast = 1.05 / (base.computeLuminance() + .05);
    final blackContrast = (end.computeLuminance() + .05) / .05;
    final ink = whiteContrast >= blackContrast ? Colors.white : Colors.black;
    final soft = ink.withValues(alpha: .76);
    final large = largeText(context);
    // Con letra grande no caben además del nombre, que ya los lleva.
    final digits = large ? null : accountDigits(account.name);
    final hidden = PrivacyScope.of(context).hideTotals;
    final (:label, :amount) = accountBalance(account, hidden: hidden);
    return Material(
      color: base,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: ink.withValues(alpha: .14), width: .7),
      ),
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
            padding: const EdgeInsets.fromLTRB(17, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        accountDisplayIcon(account.kind, account.icon),
                        color: ink,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        account.name,
                        maxLines: large ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.25,
                        ),
                      ),
                    ),
                    // Los últimos 4 dígitos, como en una tarjeta de verdad.
                    if (digits != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '•••• $digits',
                        style: TextStyle(
                          color: ink.withValues(alpha: .85),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: soft,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          // Rueda del saldo anterior al que se escribe.
                          MoneyText(
                            amount,
                            account.currency,
                            size: 26,
                            weight: FontWeight.w600,
                            color: ink,
                            softColor: soft,
                            hidden: hidden,
                          ),
                        ],
                      ),
                    ),
                    if (action != null) ...[
                      const SizedBox(width: 8),
                      action!(ink, base),
                    ],
                  ],
                ),
              ],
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
