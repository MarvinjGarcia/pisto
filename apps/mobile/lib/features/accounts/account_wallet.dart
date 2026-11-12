import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../workspaces/finance_repository.dart';
import 'account_style.dart';

const accountCardDesigns = {
  'plain': 'Liso',
  'gradient': 'Degradado',
  'rings': 'Anillos',
  'waves': 'Ondas',
  'diagonal': 'Diagonal',
  'dots': 'Puntos',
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
  });
  final Account? account;
  final int accountCount;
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
                painter: ['rings', 'waves', 'diagonal', 'dots'].contains(design)
                    ? _WalletPattern(ink, design)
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
                                    ? Icons.layers_outlined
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
                                          ? 'Vista general'
                                          : accountKindStyle(value.kind).label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        if (!dense)
                          Text(
                            value == null ? 'Movimientos de' : 'Saldo actual',
                            style: const TextStyle(
                              fontSize: 11,
                              letterSpacing: .2,
                            ),
                          ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  value == null
                                      ? '$accountCount cuentas'
                                      : PrivacyScope.of(
                                          context,
                                        ).total(value.balance, value.currency),
                                  style: TextStyle(
                                    fontSize: compact ? 25 : 32,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: -1.1,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                value?.currency ?? 'PISTO',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 1.6,
                                ),
                              ),
                            ),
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

class _WalletPattern extends CustomPainter {
  const _WalletPattern(this.ink, this.design);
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
    if (design == 'diagonal') {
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
  bool shouldRepaint(_WalletPattern oldDelegate) =>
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
    final order = [...others, selected];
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
                  if (_drag.abs() > 40 || velocity.abs() > 250) {
                    final direction = velocity.abs() > 250 ? velocity : _drag;
                    _step(direction < 0 ? 1 : -1);
                  }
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
                      duration: motionDuration(
                        context,
                        Duration(milliseconds: _drag == 0 ? 260 : 40),
                      ),
                      curve: Curves.easeOutCubic,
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
                icon: const Icon(Icons.chevron_left),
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
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}
