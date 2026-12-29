import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/theme/tokens.g.dart';
import '../workspaces/finance_repository.dart';
import 'account_style.dart';
import '../../core/widgets/pressable.dart';

/// Los colores con que se pinta la tarjeta de una cuenta: su color (o un
/// degradado hacia más oscuro) y la tinta que mejor contrasta encima.
({Color base, Color end, bool gradient, Color ink}) accountCardPaint(
  Account account,
) {
  final base = accountDisplayColor(account.kind, account.color);
  final gradient = account.cardDesign == 'gradient';
  final end = gradient ? Color.lerp(base, Colors.black, .26)! : base;
  final ink =
      1.05 / (base.computeLuminance() + .05) >=
          (end.computeLuminance() + .05) / .05
      ? Colors.white
      : Colors.black;
  return (base: base, end: end, gradient: gradient, ink: ink);
}

/// La tarjeta de una cuenta en miniatura, con su color y su icono: la señala en
/// una lista sin repetir la tarjeta entera.
class AccountThumb extends StatelessWidget {
  const AccountThumb(this.account, {super.key});
  final Account account;

  @override
  Widget build(BuildContext context) {
    final paint = accountCardPaint(account);
    return Container(
      width: 46,
      height: 31,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [paint.base, paint.end],
        ),
      ),
      child: Icon(
        accountDisplayIcon(account.kind, account.icon),
        size: 17,
        color: paint.ink,
      ),
    );
  }
}

/// Cómo quedará la cuenta al guardar lo que se está escribiendo: «Quedan L
/// 2,229.00» o, si no alcanza, «Faltan L 363.21».
class AccountPreview {
  const AccountPreview(this.text, {this.short = false});
  final String text;

  /// No alcanza: se avisa, pero no se impide.
  final bool short;
}

ValueKey<String> accountMiniCardKey(String id) =>
    ValueKey<String>('account-mini-$id');

/// Una tarjeta pequeña de una cuenta, con su nombre y saldo, para elegirla de
/// un toque (al registrar un movimiento). La elegida lleva un marco de tinta.
class AccountMiniCard extends StatelessWidget {
  const AccountMiniCard({
    super.key,
    required this.account,
    required this.selected,
    this.preview,
    this.onTap,
  });
  final Account account;
  final bool selected;

  /// En lugar del saldo, cómo quedará.
  final AccountPreview? preview;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paint = accountCardPaint(account);
    final balance = PrivacyScope.of(context)
        .total(account.balance, account.currency);
    final ink = paint.ink;
    return Semantics(
      key: accountMiniCardKey(account.id),
      button: true,
      selected: selected,
      label: [account.name, balance, ?preview?.text].join(', '),
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: motionDuration(context, const Duration(milliseconds: 160)),
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? theme.colorScheme.onSurface : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: Sinks(
          child: Material(
            color: paint.base,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(13),
            child: InkWell(
              onTap: onTap,
              child: Ink(
                decoration: BoxDecoration(
                  // Siempre con degradado, como en el diseño: la tarjetita se
                  // lee como un objeto aunque la cuenta use color liso.
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      paint.base,
                      paint.gradient
                          ? paint.end
                          : Color.lerp(paint.base, Colors.black, .22)!,
                    ],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (preview case final preview?)
                        _Preview(preview, ink: ink)
                      else
                        Text(
                          balance,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _figure(ink.withValues(alpha: .9)),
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

TextStyle _figure(Color color) => TextStyle(
  color: color,
  fontSize: 12,
  fontWeight: FontWeight.w700,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Lo que queda, entero aunque haya que encogerlo un poco. Si no alcanza va en
/// rojo sobre una píldora blanca: se lee igual sobre cualquier color de cuenta,
/// en claro y en oscuro.
class _Preview extends StatelessWidget {
  const _Preview(this.preview, {required this.ink});
  final AccountPreview preview;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    const paper = PistoTokens.light;
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: preview.short
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.triangleAlert,
                  size: 12,
                  color: paper.negative,
                ),
                const SizedBox(width: 4),
                Text(preview.text, style: _figure(paper.negative)),
              ],
            )
          : Text(preview.text, style: _figure(ink)),
    );
    if (!preview.short) return text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: paper.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: text,
    );
  }
}

/// Las cuentas en fila, para elegir una deslizando y tocando. La elegida se
/// asoma a la vista si quedó fuera.
class AccountMiniCardRow extends StatefulWidget {
  const AccountMiniCardRow({
    super.key,
    required this.accounts,
    required this.selected,
    this.preview,
    this.onSelected,
  });
  final List<Account> accounts;
  final String? selected;

  /// Cómo quedará la elegida, en lugar de su saldo: su tarjeta se ensancha.
  final AccountPreview? preview;
  final ValueChanged<String>? onSelected;

  @override
  State<AccountMiniCardRow> createState() => _AccountMiniCardRowState();
}

class _AccountMiniCardRowState extends State<AccountMiniCardRow> {
  static const _width = 116.0, _wide = 152.0, _gap = 8.0;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(false));
  }

  @override
  void didUpdateWidget(AccountMiniCardRow old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected ||
        (old.preview == null) != (widget.preview == null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(true));
    }
  }

  void _reveal(bool animate) {
    if (!mounted || !_scroll.hasClients) return;
    final index = widget.accounts.indexWhere((a) => a.id == widget.selected);
    if (index < 0) return;
    final position = _scroll.position;
    final start = index * (_width + _gap);
    final end = start + (widget.preview == null ? _width : _wide);
    double? target;
    if (start < position.pixels) target = start;
    if (end > position.pixels + position.viewportDimension) {
      target = end - position.viewportDimension;
    }
    if (target == null) return;
    target = target.clamp(0, position.maxScrollExtent);
    if (animate && !reduceMotion(context)) {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scroll.jumpTo(target);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final extra = (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(
      0.0,
      double.infinity,
    );
    return SizedBox(
      height: 72 + extra * 2.4,
      child: ListView.separated(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: widget.accounts.length,
        separatorBuilder: (_, _) => const SizedBox(width: _gap),
        itemBuilder: (context, index) {
          final account = widget.accounts[index];
          final selected = account.id == widget.selected;
          final preview = selected ? widget.preview : null;
          return AnimatedContainer(
            duration: motionDuration(context, PistoMotion.fast),
            curve: PistoMotion.curve,
            width: (preview == null ? _width : _wide) + extra * 3,
            // Al crecer la última, la fila da más de sí: se asoma entera.
            onEnd: () => _reveal(true),
            child: AccountMiniCard(
              account: account,
              selected: selected,
              preview: preview,
              onTap: widget.onSelected == null
                  ? null
                  : () => widget.onSelected!(account.id),
            ),
          );
        },
      ),
    );
  }
}
