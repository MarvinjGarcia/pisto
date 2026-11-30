import 'package:flutter/material.dart';

import '../../core/widgets/pisto_refresh.dart';
import '../../core/api/api_client.dart';
import '../../core/api/response_snapshot.dart';
import '../../core/privacy.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/skeleton.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../categories/category.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../statistics/statistics_period.dart';
import '../statistics/statistics_repository.dart';
import '../workspaces/finance_repository.dart';
import 'home_balance.dart';
import 'home_month.dart';
import '../../core/widgets/pisto_loader.dart';

/// Inicio: cuánto tienes, cómo va el mes y lo último que anotaste.
///
/// Tres cosas y una gráfica, sin tarjetas: el saldo total, los ingresos y gastos
/// del mes con su anillo por categoría, y los últimos tres movimientos. El
/// detalle (categorías, cuentas, rangos) vive en Estadísticas y en Cuentas.
///
/// Solo las cuentas son imprescindibles: si una gráfica falla, el resto sigue
/// visible y se ofrece reintentar.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.workspace,
    required this.finance,
    this.statistics,
    this.movements,
    this.onOpenMovements,
    this.onOpenAccounts,
    this.onOpenStatistics,
    this.clock,
    this.refresh,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final StatisticsRepository? statistics;
  final MovementRepository? movements;
  final VoidCallback? onOpenMovements, onOpenAccounts;
  final VoidCallback? onOpenStatistics;
  final DateTime Function()? clock;

  /// Avisa de que los datos pudieron cambiar: la pantalla se actualiza sin
  /// vaciarse ni perder lo que se estaba viendo.
  final Listenable? refresh;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

typedef _HomeData = ({
  List<Account> accounts,
  List<Category>? categories,
  Statistics? month,
  MovementPage? recent,
});

class _HomeScreenState extends State<HomeScreen> {
  List<Account>? _accounts;
  List<Category> _categories = const [];

  Statistics? _month;
  MovementPage? _recent;
  String? _currency, _error;
  bool _loading = true, _partial = false;

  /// Se ve la copia guardada (lo último visto), no lo que dice el servidor.
  bool _fromCopy = false;

  /// La copia sigue en pantalla porque el servidor no contestó.
  bool _offline = false;
  late PrivacyController _privacy;
  int _generation = 0;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  /// Saldos y totales ocultos (el ojo de esta pantalla y Configuración › Privacidad).
  bool get _hidden => _privacy.hideTotals;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_onRefresh);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Se vuelve a pintar cuando cambia lo que se oculta.
    _privacy = PrivacyScope.of(context);
  }

  @override
  void didUpdateWidget(covariant HomeScreen old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) {
      old.refresh?.removeListener(_onRefresh);
      widget.refresh?.addListener(_onRefresh);
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_onRefresh);
    _generation++;
    super.dispose();
  }

  void _onRefresh() {
    if (mounted) _load(silent: true);
  }

  Future<T?> _try<T>(Future<T> Function() load) async {
    try {
      return await load();
    } catch (_) {
      return null;
    }
  }

  /// Todo lo que pinta el inicio, pedido a la vez; solo las cuentas pueden
  /// hacer fallar la pantalla.
  Future<_HomeData> _fetch() async {
    final id = widget.workspace.id;
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(today.year, today.month);
    final statistics = widget.statistics;
    final movements = widget.movements;
    final accountsFuture = widget.finance.accounts(id);
    final categoriesFuture = _try(() => widget.finance.categories(id));
    final monthFuture = statistics == null
        ? Future<Statistics?>.value()
        : _try(
            () => statistics.statistics(id, {
              'from': apiDate(monthStart),
              'to': apiDate(today),
              'granularity': 'month',
            }),
          );
    final recentFuture = movements == null
        ? Future<MovementPage?>.value()
        : _try(
            () => movements.movements(id, {
              'limit': '3',
              'offset': '0',
              'includeCancelled': 'false',
            }),
          );
    return (
      accounts: await accountsFuture,
      categories: await categoriesFuture,
      month: await monthFuture,
      recent: await recentFuture,
    );
  }

  void _show(_HomeData data, {required bool copy}) {
    _accounts = data.accounts;
    _categories = data.categories ?? const [];
    _month = data.month;
    _recent = data.recent;
    // En la copia puede faltar el resumen; no es un fallo del servidor.
    _partial = !copy && widget.statistics != null && data.month == null;
    _fromCopy = copy;
    final codes = accountTotals(data.accounts).keys.toList()..sort();
    if (!codes.contains(_currency)) {
      _currency = codes.contains(widget.workspace.currency)
          ? widget.workspace.currency
          : codes.firstOrNull;
    }
  }

  /// [silent]: actualización en segundo plano; si falla se conserva lo que ya hay.
  Future<void> _load({bool silent = false}) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _offline = false;
      if (!silent) _error = null;
    });
    // Al abrir, lo último que se vio mientras el servidor contesta.
    if (_accounts == null) {
      final copy = await fromSnapshot(_fetch);
      if (copy != null && mounted && generation == _generation) {
        setState(() => _show(copy, copy: true));
      }
    }
    try {
      final data = await _fetch();
      if (!mounted || generation != _generation) return;
      setState(() => _show(data, copy: false));
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (_fromCopy) {
        setState(() => _offline = true);
      } else if (!(silent && _accounts != null)) {
        setState(
          () => _error = error is ApiException ? error.message : 'No pudimos cargar los saldos. Revisa tu conexión e inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _accounts == null) return const _HomeSkeleton();
    if (_error != null || _accounts == null) {
      return Center(
        child: ErrorPanel(
          message: _error ?? 'No pudimos cargar los saldos.',
          retry: _load,
        ),
      );
    }
    final theme = Theme.of(context);
    final totals = accountTotals(_accounts!);
    final codes = totals.keys.toList()..sort();
    final currency = _currency;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final now = _now;
    final month = _month;
    final categoriesById = {for (final c in _categories) c.id: c};
    return PistoRefresh(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        children: [
          if (widget.workspace.role == 'viewer')
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('Solo lectura', style: muted),
              ),
            ),
          // Lo último guardado, mientras el servidor contesta (o si no lo hace).
          AnimatedSize(
            duration: motionDuration(context, PistoMotion.standard),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _fromCopy
                ? _CopyNotice(offline: _offline, retry: _load)
                : const SizedBox(width: double.infinity),
          ),
          if (currency == null)
            StaggeredEntry(
              key: const ValueKey('home-none'),
              index: 0,
              child: _NoAccounts(onOpenAccounts: widget.onOpenAccounts),
            )
          else ...[
            StaggeredEntry(
              key: const ValueKey('home-balance'),
              index: 0,
              child: HomeBalance(
                currency: currency,
                currencies: codes,
                onCurrency: (code) => setState(() => _currency = code),
                total: totals[currency]!,
                hidden: _hidden,
                onToggleHidden: _privacy.enabled ? _privacy.toggleTotals : null,
                onOpenAccounts: widget.onOpenAccounts,
              ),
            ),
            if (_partial)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'No pudimos cargar todas las gráficas.',
                        style: muted,
                      ),
                    ),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            if (month != null)
              StaggeredEntry(
                key: const ValueKey('home-month'),
                index: 1,
                child: Padding(
                  padding: const EdgeInsets.only(top: 28),
                  child: HomeMonth(
                    statistics: month,
                    currency: currency,
                    categories: _categories,
                    now: now,
                    hidden: _hidden,
                    onOpenStatistics: widget.onOpenStatistics,
                  ),
                ),
              ),
          ],
          if (_recent != null && _recent!.items.isNotEmpty)
            StaggeredEntry(
              key: const ValueKey('home-recent'),
              index: 2,
              child: Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SectionTitle(
                      title: 'Últimos movimientos',
                      trailing: widget.onOpenMovements == null
                          ? null
                          : _SectionLink(
                              label: 'Ver todos',
                              onPressed: widget.onOpenMovements!,
                            ),
                    ),
                    const SizedBox(height: 8),
                    for (final (index, movement)
                        in _recent!.items.take(3).indexed) ...[
                      if (index > 0) const Divider(indent: 52),
                      MovementRow(
                        movement: movement,
                        hideAmount: _hidden || _privacy.hideAmounts,
                        showAccount: true,
                        category: movementCategory(movement, categoriesById),
                        onTap: widget.onOpenMovements ?? () {},
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Forma de Inicio mientras llegan los datos: saldo, mes con su gráfica y filas.
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();
  @override
  Widget build(BuildContext context) => SkeletonPage(
    label: 'Cargando tu resumen…',
    children: [
      const Skeleton(width: 90, height: 14),
      const SizedBox(height: 14),
      const Skeleton(width: 230, height: 46, radius: PistoTokens.radiusMd),
      const SizedBox(height: 32),
      const Skeleton(width: 150, height: 16),
      const SizedBox(height: 18),
      const Row(
        children: [
          Expanded(child: Skeleton(height: 40)),
          SizedBox(width: 24),
          Expanded(child: Skeleton(height: 40)),
        ],
      ),
      const SizedBox(height: 24),
      Row(
        children: [
          SizedBox.square(
            dimension: 156,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Skeleton(height: 156, circle: true),
                Container(
                  width: 124,
                  height: 124,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Theme.of(context).colorScheme.surface,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(height: 14),
                SizedBox(height: 10),
                Skeleton(width: 70, height: 14),
                SizedBox(height: 20),
                Skeleton(height: 14),
                SizedBox(height: 10),
                Skeleton(width: 70, height: 14),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 28),
      const Skeleton(width: 150, height: 16),
      const SizedBox(height: 12),
      const Skeleton(height: 48, radius: PistoTokens.radiusMd),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Semantics(
            header: true,
            // Más peso y un punto más de tamaño que el texto de las filas que
            // encabeza: el título no se lee igual que los nombres de abajo.
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -.2,
              ),
            ),
          ),
        ),
        if (trailing != null) Flexible(child: trailing!),
      ],
    ),
  );
}

/// «Ver todos ›»: un enlace discreto al final de un título de sección, más
/// ligero que el título para que no compitan.
class _SectionLink extends StatelessWidget {
  const _SectionLink({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: TextButton.icon(
      onPressed: onPressed,
      iconAlignment: IconAlignment.end,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.only(left: 8, right: 2),
        textStyle: Theme.of(context).textTheme.labelMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      icon: const Icon(Icons.chevron_right, size: 18),
      label: Text(label),
    ),
  );
}

class _NoAccounts extends StatelessWidget {
  const _NoAccounts({this.onOpenAccounts});
  final VoidCallback? onOpenAccounts;
  @override
  Widget build(BuildContext context) => EmptyState(
    title: 'Aún no tienes cuentas en este espacio.',
    message: 'Crea tu primera cuenta (efectivo, banco o tarjeta) y empieza a registrar tu dinero.',
    actionLabel: onOpenAccounts == null ? null : 'Ir a Cuentas',
    onAction: onOpenAccounts,
  );
}

/// Avisa que se ve lo último guardado: primero «actualizando», y si el servidor
/// no contesta, que no hay conexión, con la opción de reintentar.
class _CopyNotice extends StatelessWidget {
  const _CopyNotice({required this.offline, required this.retry});
  final bool offline;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 16,
              child: offline
                  ? Icon(
                      Icons.cloud_off_outlined,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    )
                  : PistoLoader(
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                      label: 'Actualizando',
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                offline
                    ? 'Sin conexión. Es lo último que guardamos.'
                    : 'Lo último que viste. Actualizando…',
                style: muted,
              ),
            ),
            if (offline)
              TextButton(
                onPressed: retry,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Reintentar'),
              ),
          ],
        ),
      ),
    );
  }
}
