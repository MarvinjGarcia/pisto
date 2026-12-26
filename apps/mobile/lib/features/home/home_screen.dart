import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/widgets/pisto_nav_bar.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/api/api_client.dart';
import '../../core/api/response_snapshot.dart';
import '../../core/api/server_warmup.dart';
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
import '../accounts/account_style.dart';
import '../categories/category.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../statistics/statistics_period.dart';
import '../statistics/statistics_repository.dart';
import '../workspaces/finance_repository.dart';
import 'home_balance.dart';
import 'home_month.dart';
import 'home_season.dart';
import 'home_wait.dart';
import 'home_wallet.dart';

/// Inicio: cuánto tienes, en qué cuentas y lo último que anotaste.
///
/// Arriba el saldo total; debajo, las cuentas apiladas como en una billetera,
/// con la elegida delante y sus últimos tres movimientos; al final, cómo va el
/// mes. El detalle (categorías, rangos) vive en Estadísticas y en Cuentas.
///
/// Solo las cuentas son imprescindibles: si una gráfica falla, el resto sigue
/// visible y se ofrece reintentar.
///
/// La mascota no vive aquí: sale cuando la app está haciendo algo. Mientras el
/// servidor despierta, en una tarjeta arriba de todo ([HomeWaitCard]); al
/// recargar, asomada junto al total ([RefreshPeek]).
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
    this.onFrontAccount,
    this.clock,
    this.refresh,
    this.banner,
    this.wait,
    this.onPlay,
    this.queued,
    this.onDropQueued,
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

  /// Avisa qué cuenta quedó delante en la billetera, al cargar y al elegir otra:
  /// la barra de abajo toma su color.
  final ValueChanged<Account>? onFrontAccount;
  final DateTime Function()? clock;

  /// Avisa de que los datos pudieron cambiar: la pantalla se actualiza sin
  /// vaciarse ni perder lo que se estaba viendo.
  final Listenable? refresh;

  /// Un aviso bajo la billetera (por ejemplo, «3 movimientos por confirmar»).
  final Widget? banner;

  /// Lo que cuenta la tarjeta de espera. Lo pasa quien también lo mira (la barra
  /// de abajo); sin él, la pantalla lleva el suyo.
  final HomeWait? wait;

  /// «Jugar», en la tarjeta de espera.
  final VoidCallback? onPlay;

  /// Lo que se abrirá cuando el servidor despierte («te llevo a Movimientos») y
  /// cómo dejar de esperarlo.
  final String? queued;
  final VoidCallback? onDropQueued;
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

  /// Sigue en pantalla lo de antes porque lo nuevo no llegó. [_answered]: el
  /// servidor contestó, pero con un error.
  bool _offline = false, _answered = false;
  late PrivacyController _privacy;
  int _generation = 0;

  late final HomeWait _wait = widget.wait ?? HomeWait(ServerWarmup.instance);

  /// Lo jalado al recargar: lo cuenta la mascota, junto al total.
  final _pull = RefreshProgress();

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  /// Saldos y totales ocultos (el ojo de esta pantalla y Configuración › Privacidad).
  bool get _hidden => _privacy.hideTotals;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_onRefresh);
    _wait
      ..scrolled(0)
      ..warmup.addListener(_serverChanged);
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
    _wait.warmup.removeListener(_serverChanged);
    if (widget.wait == null) {
      _wait.dispose();
    } else {
      _wait.home(loading: false, failed: false, saved: false);
    }
    _pull.dispose();
    super.dispose();
  }

  void _onRefresh() {
    if (mounted) _load(silent: true);
  }

  /// El servidor contestó (o volvió la conexión): si lo último que se pidió no
  /// llegó, se pide otra vez sin que haya que tocar nada.
  void _serverChanged() {
    if (!mounted || _loading || !_wait.warmup.awake) return;
    if (_offline || _error != null) _load(silent: _error == null);
  }

  /// Le cuenta a la tarjeta de espera en qué va la pantalla.
  void _tellWait() => _wait.home(
    loading: _loading,
    failed: _offline,
    saved: _fromCopy,
    answered: _answered,
    blocked: !_loading && (_error != null || _accounts == null),
  );

  /// Al jalar o tocar «Reintentar».
  Future<void> _retry() {
    if (_wait.stage == WaitStage.offline) _wait.retry();
    return _load();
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
    _tellFrontAccount();
    await _loadRecent();
  }

  void _tellFrontAccount() {
    final front = _accounts?.where((a) => a.id == _walletId).firstOrNull;
    if (front != null) widget.onFrontAccount?.call(front);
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
    _tellWait();
    // Al abrir, lo último que se vio mientras el servidor contesta.
    if (_accounts == null) {
      final copy = await fromSnapshot(_fetch);
      if (copy != null && mounted && generation == _generation) {
        setState(() => _show(copy, copy: true));
        _tellFrontAccount();
        _tellWait();
      }
    }
    try {
      final data = await _fetch();
      if (!mounted || generation != _generation) return;
      setState(() => _show(data, copy: false));
      _tellFrontAccount();
    } catch (error) {
      if (!mounted || generation != _generation) return;
      // Se queda lo que ya se veía y la tarjeta de arriba lo dice. Por detrás no
      // se avisa, salvo que la tarjeta ya estuviera contando esta espera.
      final status = error is ApiException ? error.status : null;
      final told = !silent || _wait.stage != WaitStage.none;
      if (_fromCopy ||
          (told && _accounts != null && (status == null || status >= 500))) {
        setState(() {
          _offline = true;
          _answered = status != null;
        });
      } else if (!(silent && _accounts != null)) {
        setState(
          () => _error = error is ApiException ? error.message : 'No pudimos cargar los saldos. Revisa tu conexión e inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
        _tellWait();
      }
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      _wait.scrolled(notification.metrics.pixels);
    }
    return false;
  }

  /// La espera, arriba de todo. No ocupa nada mientras no haya qué esperar.
  Widget _waitCard() {
    final front = _accounts?.where((a) => a.id == _walletId).firstOrNull;
    return HomeWaitCard(
      key: const ValueKey('home-wait'),
      wait: _wait,
      onRetry: _retry,
      onPlay: widget.onPlay,
      queued: widget.queued,
      onDropQueued: widget.onDropQueued,
      account: front == null
          ? null
          : accountDisplayColor(front.kind, front.color),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _accounts == null) return _HomeSkeleton(top: _waitCard());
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
    // Junto al total hay sitio salvo con letra muy grande o pantalla angosta.
    final corner =
        currency != null &&
        MediaQuery.sizeOf(context).width >= 340 &&
        MediaQuery.textScalerOf(context).scale(16) <= 21;
    return PistoRefresh(
      onRefresh: _retry,
      progress: corner ? _pull : null,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 4, 20, navBarClearance(context)),
          children: [
            _waitCard(),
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
                child: _Balance(
                  corner: corner,
                  wait: _wait,
                  pull: _pull,
                  ok: !_offline && _error == null,
                  balance: HomeBalance(
                    currency: currency,
                    currencies: codes,
                    onCurrency: (code) => setState(() => _currency = code),
                    total: totals[currency]!,
                    hidden: _hidden,
                    onOpenAccounts: widget.onOpenAccounts,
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
              if (_recent != null &&
                  (_recent!.items.isNotEmpty || _walletPicked))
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
                                  index ==
                                  math.min(3, _recent!.items.length) - 1,
                              divider: index > 0,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: index == 0 ? 4 : 0,
                                ),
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
      ),
    );
  }
}

/// El total y la píldora del mes. A su derecha, detrás de la cifra, el adorno de
/// la temporada y el rincón por donde se asoma la mascota al recargar.
class _Balance extends StatelessWidget {
  const _Balance({
    required this.corner,
    required this.wait,
    required this.pull,
    required this.ok,
    required this.balance,
    required this.month,
  });

  /// Hay sitio a la derecha.
  final bool corner;
  final HomeWait wait;
  final RefreshProgress pull;

  /// Lo último que se pidió llegó.
  final bool ok;
  final Widget balance;
  final Widget? month;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      if (corner) ...[
        // Bajo el selector de moneda. Se atenúa mientras la mascota se asoma.
        Positioned(
          top: 38,
          right: -8,
          child: ListenableBuilder(
            listenable: pull,
            builder: (context, season) => AnimatedOpacity(
              opacity: pull.phase == RefreshPhase.idle ? 1 : .35,
              duration: motionDuration(context, PistoMotion.standard),
              child: season,
            ),
            child: const HomeSeason(),
          ),
        ),
        Positioned(
          top: 40,
          // Sale desde el borde de la pantalla, sin llegar a entrar del todo.
          right: -40,
          child: ListenableBuilder(
            listenable: wait,
            // Con la tarjeta de espera a la vista ya hay una mascota.
            builder: (context, peek) =>
                wait.onScreen ? const SizedBox.shrink() : peek!,
            child: RefreshPeek(progress: pull, ok: ok),
          ),
        ),
      ],
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          balance,
          if (month != null)
            Padding(padding: const EdgeInsets.only(top: 10), child: month),
        ],
      ),
    ],
  );
}

/// Forma de Inicio mientras llegan los datos: el total, la píldora del mes, el
/// mazo de tarjetas (tres asomando y la de delante) y los últimos movimientos.
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton({required this.top});

  /// La tarjeta de espera, si el servidor duerme.
  final Widget top;
  @override
  Widget build(BuildContext context) => SkeletonPage(
    label: 'Cargando tu resumen…',
    children: [
      top,
      // En una lista los bloques se estirarían: cada uno a la izquierda.
      const Align(
        alignment: AlignmentDirectional.centerStart,
        child: Skeleton(width: 110, height: 13),
      ),
      const SizedBox(height: 12),
      const Align(
        alignment: AlignmentDirectional.centerStart,
        child: Skeleton(width: 220, height: 44, radius: PistoTokens.radiusMd),
      ),
      const SizedBox(height: 14),
      const Align(
        alignment: AlignmentDirectional.centerStart,
        child: Skeleton(width: 170, height: 32, radius: 16),
      ),
      const SizedBox(height: 26),
      const _DeckSkeleton(),
      const SizedBox(height: 26),
      const Align(
        alignment: AlignmentDirectional.centerStart,
        child: Skeleton(width: 170, height: 16),
      ),
      const SizedBox(height: 12),
      const MovementSkeleton(rows: 3),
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
