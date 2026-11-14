import 'package:flutter/material.dart';

import '../../core/privacy.dart';
import '../../core/widgets/money_text.dart';
import '../accounts/account_style.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import 'finance_repository.dart';

/// Carga una lista para una vista previa de «Más» y la vuelve a pedir cuando
/// llega [refresh]. Si falla, la vista previa simplemente no se dibuja: la ficha
/// sigue funcionando como entrada.
mixin _Loads<T, W extends StatefulWidget> on State<W> {
  Future<List<T>> Function() get load;
  Listenable? get refresh;
  List<T>? items;

  @override
  void initState() {
    super.initState();
    refresh?.addListener(_fetch);
    _fetch();
  }

  @override
  void dispose() {
    refresh?.removeListener(_fetch);
    super.dispose();
  }

  Future<void> _fetch() async {
    try {
      final result = await load();
      if (mounted) setState(() => items = result);
    } catch (_) {
      /* Sin vista previa: la ficha sigue abriendo el módulo. */
    }
  }
}

/// Las cuentas en miniatura: sus cantos de color superpuestos y el saldo total
/// de la moneda principal.
class AccountsPreview extends StatefulWidget {
  const AccountsPreview({
    super.key,
    required this.load,
    required this.currency,
    this.refresh,
  });
  final Future<List<Account>> Function() load;
  final String currency;
  final Listenable? refresh;

  @override
  State<AccountsPreview> createState() => _AccountsPreviewState();
}

class _AccountsPreviewState extends State<AccountsPreview>
    with _Loads<Account, AccountsPreview> {
  @override
  Future<List<Account>> Function() get load => widget.load;
  @override
  Listenable? get refresh => widget.refresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = (items ?? const <Account>[])
        .where((a) => !a.archived)
        .toList();
    final total = active
        .where((a) => a.included && a.currency == widget.currency)
        .fold(BigInt.zero, (sum, a) => sum + a.balance);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 34,
          child: Stack(
            children: [
              for (final (index, account) in active.take(4).indexed)
                Positioned(
                  left: index * 16.0,
                  top: 0,
                  child: Container(
                    width: 44,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accountDisplayColor(account.kind, account.color),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: theme.colorScheme.surfaceContainerLowest,
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (items != null)
          MoneyText(
            total,
            widget.currency,
            size: 18,
            weight: FontWeight.w700,
            hidden: PrivacyScope.of(context).hideTotals,
            semanticsPrefix: 'Saldo total',
          ),
      ],
    );
  }
}

/// Las categorías en miniatura: sus fichas de color superpuestas y cuántas hay.
class CategoriesPreview extends StatefulWidget {
  const CategoriesPreview({super.key, required this.load, this.refresh});
  final Future<List<Category>> Function() load;
  final Listenable? refresh;

  @override
  State<CategoriesPreview> createState() => _CategoriesPreviewState();
}

class _CategoriesPreviewState extends State<CategoriesPreview>
    with _Loads<Category, CategoriesPreview> {
  @override
  Future<List<Category>> Function() get load => widget.load;
  @override
  Listenable? get refresh => widget.refresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = (items ?? const <Category>[])
        .where((c) => !c.archived)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 34,
          child: Stack(
            children: [
              for (final (index, category) in active.take(5).indexed)
                Positioned(
                  left: index * 20.0,
                  // Un aro del color de la ficha separa cada icono del de atrás.
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.surfaceContainerLowest,
                    ),
                    child: CategoryDot(category: category, size: 30),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (items != null)
          Text(
            active.length == 1 ? '1 categoría' : '${active.length} categorías',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}
