import 'package:flutter/material.dart';

import '../categories/category.dart';
import 'finance_repository.dart';

/// Carga una lista para una vista previa de «Más» y la vuelve a pedir cuando
/// llega [refresh]. Mientras carga, o si falla, la ficha muestra su detalle de
/// siempre y sigue funcionando como entrada.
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

/// El detalle vivo de la ficha Cuentas: cuántas tarjetas tienes («4 tarjetas»).
/// Solo cuenta, sin saldos: no hay nada que ocultar con la privacidad.
class AccountsPreview extends StatefulWidget {
  const AccountsPreview({
    super.key,
    required this.load,
    required this.currency,
    this.refresh,
    this.placeholder = 'Saldos y tarjetas',
  });
  final Future<List<Account>> Function() load;

  /// Ya no se usa (la ficha no enseña saldos); se conserva por compatibilidad.
  final String currency;
  final Listenable? refresh;

  /// Lo que dice la ficha mientras carga o si no se pudo cargar.
  final String placeholder;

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
    final list = items;
    if (list == null) return Text(widget.placeholder);
    final count = list.where((a) => !a.archived).length;
    return Text(switch (count) {
      0 => 'Sin tarjetas',
      1 => '1 tarjeta',
      _ => '$count tarjetas',
    });
  }
}

/// El detalle vivo de la ficha Categorías: cuántas hay («47 con ícono» si todas
/// llevan el suyo).
class CategoriesPreview extends StatefulWidget {
  const CategoriesPreview({
    super.key,
    required this.load,
    this.refresh,
    this.placeholder = 'Ingresos y gastos',
  });
  final Future<List<Category>> Function() load;
  final Listenable? refresh;

  /// Lo que dice la ficha mientras carga o si no se pudo cargar.
  final String placeholder;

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
    final list = items;
    if (list == null) return Text(widget.placeholder);
    final active = list.where((c) => !c.archived).toList();
    final withIcon = active.every((c) => (c.icon ?? '').isNotEmpty);
    return Text(switch (active.length) {
      0 => 'Sin categorías',
      final n when withIcon => '$n con ícono',
      1 => '1 categoría',
      final n => '$n categorías',
    });
  }
}
