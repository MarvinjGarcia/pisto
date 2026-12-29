import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/motion/skeleton.dart';
import '../../core/widgets/row_card.dart';
import '../accounts/account_mini_card.dart';
import '../accounts/account_style.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import 'finance_repository.dart';

/// Lo alto que mide el dibujo de una ficha.
const _artHeight = 58.0;

/// Con letra grande, el ancho del dibujo a un lado y lo que ocupa «Categorías» a
/// tamaño normal: si no caben juntos, el dibujo vuelve arriba.
const _sideArt = 112.0, _longestTitle = 82.0;

/// La ficha de Cuentas: tus tarjetas apiladas, con su color, su icono y su nombre,
/// y cuántas cuentas hay. No enseña saldos: no hay nada que ocultar.
class AccountsTile extends StatelessWidget {
  const AccountsTile({
    super.key,
    required this.accounts,
    required this.failed,
    required this.onTap,
  });

  /// Nulo mientras llegan.
  final List<Account>? accounts;
  final bool failed;
  final VoidCallback onTap;

  /// Los nombres que se ven en el dibujo también se oyen.
  static String _spoken(List<Account> accounts) {
    final names = accounts.take(2).map((a) => a.name).join(', ');
    final rest = accounts.length - 2;
    final count = accounts.length == 1
        ? '1 cuenta'
        : '${accounts.length} cuentas';
    return '$count: $names${rest > 0 ? ' y $rest más' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final active = accounts?.where((a) => !a.archived).toList();
    return _Tile(
      title: 'Cuentas',
      detail: active == null
          ? 'Saldos y movimientos'
          : switch (active.length) {
              0 => 'Crea la primera',
              1 => '1 cuenta',
              final count => '$count cuentas',
            },
      spoken: active == null || active.isEmpty ? null : _spoken(active),
      loading: active == null && !failed,
      onTap: onTap,
      art: active == null || active.isEmpty
          ? const _EmptyArt(icon: LucideIcons.creditCard)
          : _Cards(active.take(3).toList()),
    );
  }
}

/// La ficha de Categorías: los iconos de verdad, en sus colores, y cuántas hay.
class CategoriesTile extends StatelessWidget {
  const CategoriesTile({
    super.key,
    required this.categories,
    required this.failed,
    required this.onTap,
  });
  final List<Category>? categories;
  final bool failed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = categories?.where((c) => !c.archived).toList();
    return _Tile(
      title: 'Categorías',
      detail: active == null
          ? 'Ingresos y gastos'
          : switch (active.length) {
              0 => 'Crea la primera',
              1 => '1 categoría',
              final count => '$count categorías',
            },
      loading: active == null && !failed,
      onTap: onTap,
      art: active == null || active.isEmpty
          ? const _EmptyArt(icon: LucideIcons.shapes)
          : _Icons(active),
    );
  }
}

/// Una ficha: el dibujo vivo arriba y debajo el nombre y el detalle. Con letra
/// grande el dibujo va a un lado si cabe, para que ningún nombre se corte.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    required this.detail,
    required this.art,
    required this.loading,
    required this.onTap,
    this.spoken,
  });
  final String title, detail;

  /// El detalle para los lectores de pantalla, si dice más que el escrito.
  final String? spoken;
  final Widget art;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final large = largeText(context);
    final drawing = SizedBox(
      height: _artHeight,
      // Se ve, pero no se lee dos veces: lo dice el detalle.
      child: ExcludeSemantics(
        child: loading ? const Skeleton(height: _artHeight, radius: 10) : art,
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          detail,
          semanticsLabel: spoken,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
    final stacked = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [drawing, const SizedBox(height: 12), words],
    );
    final beside = Row(
      children: [
        SizedBox(width: _sideArt, child: drawing),
        const SizedBox(width: 14),
        Expanded(child: words),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardColor(context),
              borderRadius: BorderRadius.circular(20),
            ),
            child: large
                ? LayoutBuilder(
                    builder: (context, box) =>
                        box.maxWidth - _sideArt - 14 >=
                            MediaQuery.textScalerOf(context)
                                .scale(_longestTitle)
                        ? beside
                        : stacked,
                  )
                : stacked,
          ),
        ),
      ),
    );
  }
}

/// Hasta tres tarjetas, como en la Billetera: la primera delante, con su icono y
/// su nombre; de la segunda asoma una franja que también lo dice, y de la tercera
/// solo el color.
class _Cards extends StatelessWidget {
  const _Cards(this.accounts);
  final List<Account> accounts;

  /// Lo que asoma de la segunda y de la tercera.
  static const _named = 21.0, _bare = 7.0;

  @override
  Widget build(BuildContext context) {
    final tops = switch (accounts.length) {
      1 => const [0.0],
      2 => const [_named, 0.0],
      _ => const [_named + _bare, _bare, 0.0],
    };
    return Stack(
      children: [
        for (var i = accounts.length - 1; i >= 0; i--)
          Positioned(
            left: 0,
            right: 0,
            top: tops[i],
            // La de detrás acaba bajo la de delante, sin asomar por sus esquinas.
            bottom: i == 0 ? 0 : 6,
            child: _Card(
              accounts[i],
              key: ValueKey('more-card-${accounts[i].id}'),
              strip: i == 0 ? null : tops[i - 1] - tops[i],
              named: i < 2,
            ),
          ),
      ],
    );
  }
}

/// Una tarjeta del montón. Con [strip] solo asoma esa franja de arriba.
class _Card extends StatelessWidget {
  const _Card(this.account, {super.key, required this.named, this.strip});
  final Account account;
  final bool named;
  final double? strip;

  @override
  Widget build(BuildContext context) {
    final paint = accountCardPaint(account);
    final front = strip == null;
    final face = Row(
      children: [
        Icon(
          accountDisplayIcon(account.kind, account.icon),
          size: front ? 17 : 13,
          color: paint.ink,
        ),
        SizedBox(width: front ? 7 : 6),
        Expanded(
          child: Text(
            account.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // Es parte del dibujo, que mide siempre lo mismo.
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: paint.ink,
              fontSize: front ? 13 : 11,
              height: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        // Un filo del color de la ficha separa dos cuentas del mismo color.
        border: Border(top: BorderSide(color: cardColor(context), width: 1.5)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [paint.base, Color.lerp(paint.base, Colors.black, .22)!],
        ),
      ),
      child: !named
          ? null
          : Align(
              alignment: Alignment.topCenter,
              child: Container(
                height: strip,
                padding: const EdgeInsets.fromLTRB(10, 1.5, 8, 0),
                alignment: Alignment.centerLeft,
                child: face,
              ),
            ),
    );
  }
}

/// Dos filas de cuatro iconos; si no caben todos, el último dice cuántos faltan.
class _Icons extends StatelessWidget {
  const _Icons(this.categories);
  final List<Category> categories;

  static const _columns = 4, _slots = _columns * 2, _gap = 5.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = categories.length > _slots ? _slots - 1 : categories.length;
    final rest = categories.length - shown;
    return LayoutBuilder(
      builder: (context, box) {
        final size = ((box.maxWidth - _gap * (_columns - 1)) / _columns).clamp(
          16.0,
          (_artHeight - _gap) / 2,
        );
        final cells = [
          for (final category in categories.take(shown))
            CategoryDot(category: category, size: size),
          if (rest > 0)
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(size * .36),
              ),
              child: Text(
                '+$rest',
                // Cabe en su cuadro: el número entero ya va en el detalle.
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: rest > 99 ? 9 : 11,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
            ),
        ];
        final space = (box.maxWidth - size * _columns) / (_columns - 1);
        return Wrap(
          spacing: space.clamp(0, 14),
          runSpacing: _gap,
          children: cells,
        );
      },
    );
  }
}

/// Sin nada que enseñar todavía: el hueco con su icono.
class _EmptyArt extends StatelessWidget {
  const _EmptyArt({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(child: Icon(icon, color: scheme.onSurfaceVariant)),
    );
  }
}

/// Se hunde un poco al tocarlo y vuelve con un resorte: el gesto de algo que
/// se puede apretar.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => setState(() => _down = true),
    onTapCancel: () => setState(() => _down = false),
    onTapUp: (_) => setState(() => _down = false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: _down ? .97 : 1,
      duration: motionDuration(
        context,
        _down ? PistoMotion.fast : PistoMotion.springDuration,
      ),
      curve: _down ? PistoMotion.curve : PistoMotion.spring,
      child: widget.child,
    ),
  );
}
