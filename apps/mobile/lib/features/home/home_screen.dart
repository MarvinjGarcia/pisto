import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/pisto_refresh.dart';
import '../../core/api/api_client.dart';
import '../../core/brand/pisto_logo.dart';
import '../../core/brand/season_decor.dart';
import '../../core/mascot/mascot.dart';
import '../../core/api/response_snapshot.dart';
import '../../core/format.dart';
import '../../core/mascot/achievements.dart';
import '../../core/motion/celebration.dart';
import '../../core/privacy.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/row_motion.dart';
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
import 'home_mascot.dart';
import 'home_balance.dart';
import 'home_month.dart';
import 'home_wallet.dart';

/// Inicio: cuánto tienes, en qué cuentas y lo último que anotaste.
///
/// Arriba el saldo total; debajo, las cuentas apiladas como en una billetera,
/// con la elegida delante y sus últimos tres movimientos; al final, cómo va el
/// mes. El detalle (categorías, rangos) vive en Estadísticas y en Cuentas.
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
    this.onOpenAccount,
    this.onOpenStatistics,
    this.clock,
    this.refresh,
    this.banner,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final StatisticsRepository? statistics;
  final MovementRepository? movements;
  final VoidCallback? onOpenMovements, onOpenAccounts;

  /// El detalle de una cuenta (al tocar la tarjeta de delante); sin él, la
  /// tarjeta lleva a Cuentas.
  final ValueChanged<Account>? onOpenAccount;
  final VoidCallback? onOpenStatistics;
  final DateTime Function()? clock;

  /// Avisa de que los datos pudieron cambiar: la pantalla se actualiza sin
  /// vaciarse ni perder lo que se estaba viendo.
  final Listenable? refresh;

  /// Un aviso bajo la billetera (por ejemplo, «3 movimientos por confirmar»).
  final Widget? banner;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

typedef _HomeData = ({
  List<Account> accounts,
  List<Category>? categories,
  Statistics? month,
  MovementPage? recent,
  String? wallet,
});

class _HomeScreenState extends State<HomeScreen> {
  List<Account>? _accounts;
  List<Category> _categories = const [];

  Statistics? _month;
  MovementPage? _recent;

  /// Movimientos que llegaron con la última actualización de la misma cuenta
  /// (uno recién guardado): entran abriéndose.
  Set<String> _freshRecent = const {};

  void _setRecent(MovementPage? page, String? wallet) {
    final old = _recent;
    final sameWallet = wallet == _recentFor && old != null;
    _freshRecent = sameWallet && page != null
        ? {
            for (final item in page.items.take(3))
              if (!old.items.any((seen) => seen.id == item.id)) item.id,
          }
        : const {};
    _recent = page;
    _recentFor = wallet;
  }

  String? _recentFor;

  /// La cuenta que va delante en la billetera; sus movimientos son los que se
  /// ven debajo.
  String? _walletId;
  bool _walletPicked = false, _recentLoading = false;
  int _recentGeneration = 0;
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
    // Los movimientos son los de la cuenta de delante, que depende de las
    // cuentas: se piden en cuanto llegan.
    final accounts = await accountsFuture;
    final wallet = _walletFor(accounts);
    final recentFuture = movements == null
        ? Future<MovementPage?>.value()
        : _try(() => movements.movements(id, _recentQuery(wallet)));
    return (
      accounts: accounts,
      categories: await categoriesFuture,
      month: await monthFuture,
      recent: await recentFuture,
      wallet: wallet,
    );
  }

  Map<String, String> _recentQuery(String? wallet) => {
    'limit': '3',
    'offset': '0',
    'includeCancelled': 'false',
    'accountId': ?wallet,
  };

  /// La elegida, si sigue abierta; si no, la de más saldo.
  String? _walletFor(List<Account> accounts) {
    final current = _walletId;
    if (current != null &&
        accounts.any((a) => a.id == current && !a.archived)) {
      return current;
    }
    return defaultWalletAccount(accounts, widget.workspace.currency);
  }

  /// Trae al frente otra cuenta y carga sus movimientos; mientras llegan, los
  /// anteriores se ven atenuados.
  Future<void> _selectWallet(String id) async {
    if (id == _walletId) return;
    setState(() {
      _walletId = id;
      _walletPicked = true;
    });
    await _loadRecent();
  }

  Future<void> _loadRecent() async {
    final movements = widget.movements;
    if (movements == null) return;
    final generation = ++_recentGeneration;
    setState(() => _recentLoading = true);
    final page = await _try(
      () => movements.movements(widget.workspace.id, _recentQuery(_walletId)),
    );
    if (!mounted || generation != _recentGeneration) return;
    setState(() {
      _setRecent(page, _walletId);
      _recentLoading = false;
    });
  }

  /// Si el mes pasado entró más de lo que salió, se celebra una sola vez.
  Future<void> _celebrateGreenMonth(Statistics? month) async {
    final previous = month?.previous;
    final start = previous == null ? null : DateTime.tryParse(previous.from);
    if (previous == null || start == null) return;
    final now = _now;
    // Solo un mes que ya terminó.
    if (DateTime(start.year, start.month + 1).isAfter(now)) return;
    final green = previous.totals.any(
      (t) => t.income > BigInt.zero && t.income > t.expense,
    );
    if (!green) return;
    if (!await Achievements.instance.claim('green-${previous.from}')) return;
    if (!mounted) return;
    showCelebration(
      context,
      title: greenMonthTitle(start, now),
      message: 'Entró más de lo que salió. Así se junta pisto.',
    );
  }

  void _show(_HomeData data, {required bool copy}) {
    _accounts = data.accounts;
    _categories = data.categories ?? const [];
    _month = data.month;
    if (!copy) _celebrateGreenMonth(data.month);
    // Si mientras cargaba se eligió otra cuenta, lo que llegó es de la anterior.
    if (_walletId == null || _walletId == data.wallet) {
      _walletId = data.wallet;
      _setRecent(data.recent, data.wallet);
    } else if (!_recentLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadRecent();
      });
    }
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
    final wallet = _accounts!.where((a) => !a.archived).toList();
    final walletName = wallet.length > 1
        ? wallet.where((a) => a.id == _walletId).firstOrNull?.name
        : null;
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
              child: _BalanceWithMascot(
                hidden: _hidden,
                over: _monthOver(month, currency),
                hasWallet: wallet.isNotEmpty,
                balance: (inset) => HomeBalance(
                  currency: currency,
                  currencies: codes,
                  onCurrency: (code) => setState(() => _currency = code),
                  total: totals[currency]!,
                  hidden: _hidden,
                  onOpenAccounts: widget.onOpenAccounts,
                  trailingInset: inset,
                ),
                month: month == null || _hidden
                    ? null
                    : HomeMonthLeft(
                        statistics: month,
                        currency: currency,
                        now: now,
                        onTap: widget.onOpenStatistics,
                      ),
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
            ?widget.banner,
            if (wallet.isNotEmpty && _walletId != null)
              StaggeredEntry(
                key: const ValueKey('home-wallet'),
                index: 1,
                child: Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: HomeWallet(
                    accounts: wallet,
                    selected: _walletId!,
                    onSelected: _selectWallet,
                    onOpen:
                        widget.onOpenAccount ??
                        (widget.onOpenAccounts == null
                            ? null
                            : (_) => widget.onOpenAccounts!()),
                  ),
                ),
              ),
            if (_recent != null && (_recent!.items.isNotEmpty || _walletPicked))
              StaggeredEntry(
                key: const ValueKey('home-recent'),
                index: 2,
                child: Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: AnimatedOpacity(
                    opacity: _recentLoading ? .45 : 1,
                    duration: motionDuration(context, PistoMotion.fast),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SectionTitle(
                          title: walletName == null
                              ? 'Movimientos'
                              : 'Movimientos · $walletName',
                          trailing: widget.onOpenMovements == null
                              ? null
                              : _SectionLink(
                                  label: 'Todos',
                                  onPressed: widget.onOpenMovements!,
                                ),
                        ),
                        const SizedBox(height: 6),
                        if (_recent!.items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'Aún no hay movimientos en esta cuenta.',
                              style: muted,
                            ),
                          ),
                        // En una tarjeta blanca, como los días de Movimientos.
                        for (final (index, movement)
                            in _recent!.items.take(3).indexed)
                          DayCard(
                            top: index == 0,
                            topGap: false,
                            bottom:
                                index == math.min(3, _recent!.items.length) - 1,
                            divider: index > 0,
                            child: Padding(
                              padding: EdgeInsets.only(top: index == 0 ? 4 : 0),
                              child: RowMotion(
                                key: ValueKey('recent:${movement.id}'),
                                entering: _freshRecent.contains(movement.id),
                                child: MovementRow(
                                  movement: movement,
                                  hideAmount: _hidden || _privacy.hideAmounts,
                                  showAccount: walletName == null,
                                  showDate: true,
                                  inset: 14,
                                  category: movementCategory(
                                    movement,
                                    categoriesById,
                                  ),
                                  onTap: widget.onOpenMovements ?? () {},
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// El mes va en rojo: salió más de lo que entró.
bool _monthOver(Statistics? month, String currency) {
  final totals = month?.totalsFor(currency);
  if (totals == null) return false;
  return totals.income < totals.expense;
}

/// El total (y la píldora del mes) con la mascota sentada a la derecha, sobre
/// la billetera. Con letra muy grande o pantalla angosta la mascota no cabe
/// junto a la cifra y no se muestra.
class _BalanceWithMascot extends StatelessWidget {
  const _BalanceWithMascot({
    required this.hidden,
    required this.over,
    required this.hasWallet,
    required this.balance,
    required this.month,
  });
  final bool hidden;
  final bool over;
  final bool hasWallet;
  final Widget Function(double inset) balance;
  final Widget? month;

  static const _tips = [
    'Toca el total para ver todas tus cuentas.',
    'Desliza la tarjeta de enfrente para cambiar de cuenta.',
    'Anota cada gasto al momento y no se te escapa nada.',
    'Con el ojo de arriba ocultas tus saldos.',
  ];

  @override
  Widget build(BuildContext context) {
    final season = Theme.of(context).extension<PistoBrandSeason>()?.id;
    final width = MediaQuery.sizeOf(context).width;
    final fits =
        width >= 340 && MediaQuery.textScalerOf(context).scale(16) <= 21;
    return ListenableBuilder(
      listenable: MascotStore.instance,
      builder: (context, _) {
        final mascot = MascotStore.instance.kind != null;
        final scene = fits && (mascot || SeasonDecor.decorates(season));
        final inset = scene && mascot ? 84.0 : 0.0;
        final now = DateTime.now();
        final day = now.difference(DateTime(now.year)).inDays;
        final (pose, line) = hidden
            ? (MascotPose.sleep, 'Shh… tus saldos están ocultos.')
            : over
            ? (
                MascotPose.think,
                'Este mes salió más de lo que entró. Toca la píldora y ve en qué.',
              )
            : (
                MascotPose.hello,
                HomeMascot.seasonGreeting(season) ?? _tips[day % _tips.length],
              );
        final column = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            balance(inset),
            if (month != null)
              Padding(
                padding: EdgeInsets.only(top: 10, right: inset),
                child: month,
              ),
          ],
        );
        if (!scene) return column;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Alto mínimo: la mascota nunca sube hasta el selector de moneda.
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 112),
              child: column,
            ),
            Positioned(
              right: -2,
              // Sentada sobre la billetera (que empieza 20 más abajo).
              bottom: hasWallet ? -16 : 0,
              child: HomeMascot(pose: pose, line: line),
            ),
          ],
        );
      },
    );
  }
}

/// Forma de Inicio mientras llegan los datos: el total, la píldora del mes, el
/// mazo de tarjetas (tres asomando y la de delante) y los últimos movimientos.
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();
  @override
  Widget build(BuildContext context) => const SkeletonPage(
    label: 'Cargando tu resumen…',
    children: [
      // En una lista los bloques se estirarían: cada uno a la izquierda.
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Skeleton(width: 110, height: 13),
      ),
      SizedBox(height: 12),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Skeleton(width: 220, height: 44, radius: PistoTokens.radiusMd),
      ),
      SizedBox(height: 14),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Skeleton(width: 170, height: 32, radius: 16),
      ),
      SizedBox(height: 26),
      _DeckSkeleton(),
      SizedBox(height: 26),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Skeleton(width: 170, height: 16),
      ),
      SizedBox(height: 12),
      MovementSkeleton(rows: 3),
    ],
  );
}

/// Las cuatro tarjetas del mazo, apiladas como en la billetera.
class _DeckSkeleton extends StatelessWidget {
  const _DeckSkeleton();
  @override
  Widget build(BuildContext context) {
    const step = 40.0, front = 200.0;
    return SizedBox(
      height: step * 3 + front,
      child: Stack(
        children: [
          for (var i = 0; i < 4; i++)
            Positioned(
              left: 0,
              right: 0,
              top: i * step,
              height: front,
              child: DecoratedBox(
                // Papel debajo (el bloque es translúcido y no debe sumarse con
                // el de atrás) y un borde que separa cada tarjeta.
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.surface,
                    width: 3,
                  ),
                ),
                child: const Skeleton(height: front, radius: 24),
              ),
            ),
        ],
      ),
    );
  }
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w800,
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
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        visualDensity: VisualDensity.compact,
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.underline,
        ),
      ),
      child: Text(label),
    ),
  );
}

/// Los textos del logro «mes en verde» (para las pruebas).
String greenMonthTitle(DateTime month, DateTime now) {
  final name = formatMonthYear(month, now: now);
  return '¡${name[0].toUpperCase()}${name.substring(1)} cerró en verde!';
}

class _NoAccounts extends StatelessWidget {
  const _NoAccounts({this.onOpenAccounts});
  final VoidCallback? onOpenAccounts;
  @override
  Widget build(BuildContext context) => EmptyState(
    mascot: MascotPose.card,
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
    // Una línea discreta bajo el saldo, como en el diseño.
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            if (offline) ...[
              Icon(
                LucideIcons.cloudOff,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                offline
                    ? 'Sin conexión · es lo último que guardamos'
                    : 'Datos guardados · se actualizan al responder',
                style: muted?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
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
