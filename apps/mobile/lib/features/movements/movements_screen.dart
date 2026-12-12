import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/pisto_refresh.dart';
import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/privacy.dart';
import '../../core/usage_store.dart';

import 'package:flutter/foundation.dart' show ValueListenable;

import '../../core/motion/flight.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/content_transition.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/theme/semantic_colors.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../statistics/statistics_period.dart' show formatRange;
import '../workspaces/finance_repository.dart';
import '../accounts/account_style.dart';
import '../accounts/account_wallet_selector.dart';
import 'movement_groups.dart';
import 'movement_repository.dart';
import 'quick_add_sheet.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/screen_title.dart';
import 'movement_row.dart';
import 'movements_preset.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/pisto_loader.dart';

class MovementsScreen extends StatefulWidget {
  const MovementsScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.repository,
    this.showCreateButton = true,
    this.preset,
    this.refresh,
    this.onDataChanged,
    this.usage,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final MovementRepository repository;

  /// Preferencias del dispositivo; con ellas, las primeras veces se enseña que
  /// las cuentas se deslizan. Sin ellas no hay pista.
  final UsageStore? usage;

  /// El contenedor principal ofrece un botón flotante «+» y lo desactiva aquí.
  final bool showCreateButton;

  /// Filtros iniciales (al llegar desde una gráfica); el usuario puede quitarlos.
  final MovementsPreset? preset;

  /// Avisa de que los datos pudieron cambiar: se actualiza la primera página sin
  /// perder los filtros ni la posición de la lista.
  final Listenable? refresh;

  /// Se avisa tras cambiar datos desde aquí (corregir, anular, restaurar): las
  /// demás pestañas (saldos, estadísticas) deben actualizarse al mostrarse.
  final VoidCallback? onDataChanged;
  @override
  State<MovementsScreen> createState() => _MovementsScreenState();
}

class _Intro {
  const _Intro();
}

OutlineInputBorder _searchBorder([Color? focus]) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(999),
  borderSide: focus == null
      ? BorderSide.none
      : BorderSide(color: focus, width: 1.5),
);

class _Footer {
  const _Footer();
}

class _MovementsScreenState extends State<MovementsScreen> {
  final _scroll = ScrollController();

  /// La tarjeta de cuenta ya pasó bajo la barra: se muestra su franja fija.
  bool _strip = false;

  /// Cuánto hay que desplazar para que la tarjeta haya salido de la vista.
  static const _stripAfter = 190.0;

  void _watchStrip() {
    if (!_scroll.hasClients) return;
    final show = _scroll.offset > _stripAfter;
    if (show != _strip) setState(() => _strip = show);
  }

  /// Saldo total por moneda para la tarjeta «Todas las cuentas», con la moneda
  /// del espacio primero.
  Map<String, BigInt> get _totals {
    final balances = <String, BigInt>{
      for (final account in _accounts)
        if (account.included &&
            !account.archived &&
            account.currency == widget.workspace.currency)
          account.currency: BigInt.zero,
    };
    for (final account in _accounts.where((a) => a.included && !a.archived)) {
      balances[account.currency] =
          (balances[account.currency] ?? BigInt.zero) + account.balance;
    }
    return balances;
  }

  final _searchField = TextEditingController();
  Timer? _searchTimer;
  List<Movement> _items = [];
  final _restored = <String>{};
  List<Map<String, dynamic>> _summary = [];
  List<Account> _accounts = [];
  List<Category> _categories = [];
  int _total = 0;
  String? _kind, _account, _category, _error;

  /// Texto buscado (nota, categoría o cuenta); vacío = sin búsqueda.
  String _query = '';
  DateTime? _from, _to;
  bool _cancelled = false, _loading = true, _loadingMore = false;
  bool _writing = false;

  /// Las primeras filas entran escalonadas; se apaga tras el primer pintado
  /// para que lo que aparezca al desplazarse o actualizar no se anime.
  bool _entering = true;
  int _generation = 0;

  /// La pista de deslizar cuentas se ofrece unas pocas veces (y no más cuando la
  /// persona ya cambió de cuenta).
  static const _maxWalletHints = 3;
  bool _walletHint = false;
  int _walletHintsShown = 0;

  @override
  void initState() {
    super.initState();
    _loadWalletHint();
    final preset = widget.preset;
    if (preset != null) {
      _kind = preset.kind;
      _account = preset.accountId;
      _category = preset.categoryId;
      _from = preset.from;
      _to = preset.to;
    }
    _scroll.addListener(_maybeLoadMore);
    _scroll.addListener(_watchStrip);
    widget.refresh?.addListener(_onRefresh);
    _load();
  }

  @override
  void didUpdateWidget(covariant MovementsScreen old) {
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
    _searchTimer?.cancel();
    _searchField.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadWalletHint() async {
    final usage = widget.usage;
    if (usage == null) return;
    final shown = await usage.walletHints();
    if (!mounted || shown >= _maxWalletHints) return;
    setState(() {
      _walletHintsShown = shown;
      _walletHint = true;
    });
  }

  void _walletHintPlayed() {
    _walletHintsShown++;
    _walletHint = false;
    final usage = widget.usage;
    if (usage != null) unawaited(usage.saveWalletHints(_walletHintsShown));
  }

  /// Cambió de cuenta deslizando o eligiendo: ya sabe cómo, no se insiste.
  void _walletLearned() {
    _walletHint = false;
    final usage = widget.usage;
    if (usage == null || _walletHintsShown >= _maxWalletHints) return;
    _walletHintsShown = _maxWalletHints;
    unawaited(usage.saveWalletHints(_maxWalletHints));
  }

  String _message(Object error) => error is ApiException
      ? error.message
      : 'No pudimos cargar o actualizar los movimientos.';

  int get _activeFilters =>
      (_account != null ? 1 : 0) +
      (_category != null ? 1 : 0) +
      (_from != null ? 1 : 0) +
      (_to != null ? 1 : 0) +
      (_cancelled ? 1 : 0);

  /// Hay algo que limita la lista: búsqueda, tipo o filtros.
  bool get _filtering =>
      _activeFilters > 0 || _kind != null || _query.isNotEmpty;

  Map<String, String> _filters(int offset) => {
    'offset': '$offset',
    'includeCancelled': '$_cancelled',
    if (_query.isNotEmpty) 'q': _query,
    'kind': ?_kind,
    'accountId': ?_account,
    'categoryId': ?_category,
    if (_from != null) 'from': _from!.toUtc().toIso8601String(),
    if (_to != null)
      'to': DateTime(
        _to!.year,
        _to!.month,
        _to!.day + 1,
      ).toUtc().toIso8601String(),
  };

  void _onRefresh() {
    if (mounted && !_writing) _load(silent: true);
  }

  /// [silent]: actualización en segundo plano; si falla se conserva la lista.
  Future<void> _load({bool silent = false}) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    try {
      if (_from != null && _to != null && _from!.isAfter(_to!)) {
        throw const ApiException(
          'La fecha inicial no puede ser posterior a la final.',
        );
      }
      final accounts = await widget.finance.accounts(widget.workspace.id);
      final categories = await widget.finance.categories(widget.workspace.id);
      // Al actualizar en segundo plano se pide lo que ya se había cargado (hasta
      // el máximo del servidor) para que la lista no se acorte bajo el dedo.
      final shown = _items.length;
      final page = await widget.repository.movements(widget.workspace.id, {
        ..._filters(0),
        if (silent && shown > 25) 'limit': '${shown > 100 ? 100 : shown}',
      });
      if (!mounted || generation != _generation) return;
      setState(() {
        _accounts = accounts;
        _categories = categories;
        _items = page.items;
        _total = page.total;
        _summary = page.summary;
      });
    } catch (error) {
      if (mounted &&
          generation == _generation &&
          !(silent && _items.isNotEmpty)) {
        setState(() => _error = _message(error));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
        // Si la primera página no llena la pantalla, se pide la siguiente.
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadMore());
        if (_entering && _items.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _entering = false,
          );
        }
      }
    }
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients || _loading || _loadingMore) return;
    if (_items.length < _total && _scroll.position.extentAfter < 600) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.repository.movements(
        widget.workspace.id,
        _filters(_items.length),
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [..._items, ...page.items];
        // Una página vacía con total mayor es una carrera: se deja de pedir.
        _total = page.items.isEmpty ? _items.length : page.total;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = _message(error));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loadingMore = false);
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadMore());
      }
    }
  }

  /// Crea a pantalla completa o corrige en una hoja compacta.
  Future<void> _form([Movement? movement]) async {
    if (!widget.workspace.canWrite || _loading || _writing) return;
    await showQuickAdd(
      context,
      workspace: widget.workspace,
      finance: widget.finance,
      repository: widget.repository,
      movement: movement,
    );
    // Se refresca siempre: tras una respuesta incierta el servidor pudo guardar.
    widget.onDataChanged?.call();
    if (mounted) await _load(silent: true);
  }

  /// Anular desde el detalle: pide confirmación (y ofrece «Deshacer» después).
  Future<void> _cancel(Movement movement) async {
    if (!widget.workspace.canWrite || _loading || _writing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Anular movimiento'),
        content: const Text(
          'Se revertirá su efecto en los saldos. El registro permanecerá en el historial. ¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Anular'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _applyCancel(movement);
  }

  /// Deslizar para anular: la fila ya salió (la quita `Dismissible`), no se pide
  /// confirmación porque «Deshacer» lo revierte.
  Future<void> _swipeCancel(Movement movement) async {
    setState(() {
      _items = _items.where((item) => item.id != movement.id).toList();
      if (_total > 0) _total--;
    });
    // `Dismissible` exige que la fila salga del árbol en este mismo cuadro: se
    // espera a que se pinte antes de seguir, por si el servidor falla enseguida
    // y la lista vuelve a incluirla.
    await WidgetsBinding.instance.endOfFrame;
    await _applyCancel(movement);
  }

  Future<void> _applyCancel(Movement movement) async {
    if (!mounted) return;
    var cancelled = false;
    setState(() => _writing = true);
    try {
      await widget.repository.cancelMovement(widget.workspace.id, movement.id);
      cancelled = true;
      Haptics.cancelled();
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _writing = false);
    }
    widget.onDataChanged?.call();
    if (cancelled && mounted) _offerUndo(movement);
    // Refresh even after an uncertain response, but keep its warning visible.
    if (mounted) {
      final warning = _error;
      await _load(silent: true);
      if (mounted && warning != null) setState(() => _error = warning);
    }
  }

  void _offerUndo(Movement movement) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Movimiento anulado'),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () => _restore(movement),
          ),
        ),
      );
  }

  /// Deshace una anulación (desde «Deshacer» o desde el detalle). Es idempotente:
  /// tras una respuesta incierta basta con mirar la lista, que se vuelve a leer.
  Future<void> _restore(Movement movement) async {
    if (!widget.workspace.canWrite || _writing) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _writing = true);
    String? failure;
    try {
      await widget.repository.restoreMovement(widget.workspace.id, movement.id);
      _restored.add(movement.id);
      Haptics.saved();
    } catch (error) {
      failure = error is ApiException && error.status == 400
          ? 'No se pudo restaurar: la cuenta del movimiento está archivada. Restáurala desde Cuentas.'
          : 'No pudimos deshacer la anulación. Revisa la lista antes de reintentar.';
    } finally {
      if (mounted) setState(() => _writing = false);
    }
    widget.onDataChanged?.call();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(failure ?? 'Movimiento restaurado')),
      );
    if (mounted) await _load(silent: true);
  }

  Future<void> _revisions(Movement movement) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Historial de cambios'),
        content: SizedBox(
          width: 440,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: widget.repository.revisions(
              widget.workspace.id,
              movement.id,
            ),
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text(_message(snapshot.error!));
              if (!snapshot.hasData) {
                return const SizedBox(
                  height: 60,
                  child: Center(child: PistoLoader()),
                );
              }
              final revisions = snapshot.data!;
              if (revisions.isEmpty) {
                return const Text('Sin correcciones ni anulaciones.');
              }
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: revisions.map((revision) {
                    final data = revision['snapshot'] as Map<String, dynamic>;
                    return ListTile(
                      title: Text(switch (revision['action']) {
                        'cancel' => 'Anulación',
                        'restore' => 'Restauración',
                        _ => 'Corrección',
                      }),
                      subtitle: Text(
                        '${formatDateTime(DateTime.parse(revision['created_at'] as String).toLocal())}\nFecha anterior: ${formatDateTime(DateTime.parse(data['occurred_at'] as String).toLocal())}\n${data['note'] ?? ''}\n${(data['entries'] as List).map((entry) => PrivacyScope.of(context).amount(BigInt.parse(entry['amount_minor'].toString()), entry['currency'] as String)).join(' · ')}',
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  void _onSearchChanged(String text) {
    setState(() {}); // El icono de borrar aparece o desaparece.
    _searchTimer?.cancel();
    _searchTimer = Timer(
      const Duration(milliseconds: 350),
      () => _applySearch(text),
    );
  }

  void _applySearch(String text) {
    final query = text.trim();
    if (!mounted || query == _query) return;
    setState(() => _query = query);
    _load();
  }

  void _clearSearch() {
    _searchTimer?.cancel();
    _searchField.clear();
    _applySearch('');
    setState(() {});
  }

  void _setKind(String? kind) {
    setState(() => _kind = kind);
    _load();
  }

  void _selectWalletAccount(String? id) {
    if (_writing || id == _account) return;
    _walletLearned();
    setState(() {
      _account = id;
      _items = [];
      _summary = [];
      _total = 0;
      _restored.clear();
    });
    _load();
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<_FilterValues>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FiltersSheet(
        accounts: _accounts,
        categories: _categories,
        values: _FilterValues(
          account: _account,
          category: _category,
          from: _from,
          to: _to,
          cancelled: _cancelled,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _account = result.account;
      _category = result.category;
      _from = result.from;
      _to = result.to;
      _cancelled = result.cancelled;
    });
    await _load();
  }

  void _showDetail(Movement movement, Category? category) {
    final from = FlightAnchor.rectOf('movement:${movement.id}');
    // Si va a volar, el icono del recibo empieza oculto: lo trae el vuelo.
    final flying = ValueNotifier(from != null && !reduceMotion(context));
    final target = GlobalKey();
    if (flying.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        flyBetween(
          context: context,
          from: from!,
          target: target,
          flying: flying,
          child: movementLeading(context, movement, category),
        );
      });
    }
    showModalBottomSheet<void>(
      sheetAnimationStyle: AnimationStyle(
        duration: motionDuration(context, const Duration(milliseconds: 200)),
        reverseDuration: motionDuration(
          context,
          const Duration(milliseconds: 180),
        ),
      ),
      context: context,
      isScrollControlled: true,
      // El tirador va dentro del encabezado teñido; el recorte redondea sus
      // esquinas con las de la hoja.
      showDragHandle: false,
      clipBehavior: Clip.antiAlias,
      builder: (sheet) => _MovementDetail(
        movement: movement,
        category: category,
        accounts: {for (final account in _accounts) account.id: account},
        flying: flying,
        iconKey: target,
        canEdit:
            widget.workspace.canWrite &&
            !movement.cancelled &&
            movement.kind != 'opening_balance',
        canRestore:
            widget.workspace.canWrite &&
            movement.cancelled &&
            movement.kind != 'opening_balance',
        onRestore: () {
          Navigator.pop(sheet);
          _restore(movement);
        },
        onCorrect: () {
          Navigator.pop(sheet);
          _form(movement);
        },
        onCancel: () {
          Navigator.pop(sheet);
          _cancel(movement);
        },
        onChanges: () {
          Navigator.pop(sheet);
          _revisions(movement);
        },
      ),
    );
  }

  Widget _intro(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _loading || _writing;
    final colors = PistoColors.of(context);
    final privacy = PrivacyScope.of(context);
    final balances = _totals;
    final filtersOn = _activeFilters > 0;
    // Selección única: la píldora de tinta basta, sin la palomita.
    Widget chip(String? value, String label) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        showCheckmark: false,
        selected: _kind == value,
        onSelected: busy ? null : (_) => _setKind(value),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ScreenTitle('Movimientos'),
        const SizedBox(height: 16),
        if (_accounts.isNotEmpty) ...[
          AccountWalletSelector(
            accounts: _accounts
                .where((a) => !a.archived || a.id == _account)
                .toList(),
            selected: _account,
            enabled: !_writing,
            onSelected: _selectWalletAccount,
            totals: balances,
            hint: _walletHint,
            onHintPlayed: _walletHintPlayed,
          ),
          const SizedBox(height: 16),
        ],
        if (widget.workspace.canWrite && widget.showCreateButton)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FilledButton.icon(
              onPressed: busy ? null : () => _form(),
              icon: const Icon(LucideIcons.plus),
              label: const Text('Nuevo movimiento'),
            ),
          ),
        // Búsqueda y filtros en la misma fila: la fila de chips de abajo queda
        // solo para el tipo de movimiento.
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchField,
                textInputAction: TextInputAction.search,
                onChanged: _onSearchChanged,
                onSubmitted: (text) {
                  _searchTimer?.cancel();
                  _applySearch(text);
                },
                decoration: InputDecoration(
                  isDense: true,
                  // Una píldora blanca sobre el papel, como las tarjetas.
                  fillColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerLowest,
                  border: _searchBorder(),
                  enabledBorder: _searchBorder(),
                  focusedBorder: _searchBorder(
                    Theme.of(context).colorScheme.onSurface,
                  ),
                  // Corto para caber junto al botón de filtros; qué se busca lo
                  // explica el aviso de «sin resultados».
                  hintText: 'Buscar movimientos',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  prefixIcon: const Icon(LucideIcons.search),
                  suffixIcon: _searchField.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Borrar búsqueda',
                          onPressed: _clearSearch,
                          icon: const Icon(LucideIcons.x),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _FiltersButton(
              count: filtersOn ? _activeFilters : 0,
              onPressed: busy ? null : _openFilters,
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              chip(null, 'Todos'),
              chip('expense', 'Gastos'),
              chip('income', 'Ingresos'),
              chip('transfer', 'Transferencias'),
            ],
          ),
        ),
        if (_loading && _items.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                TextButton(
                  onPressed: busy ? null : _load,
                  child: const Text('Actualizar'),
                ),
              ],
            ),
          ),
        // Lo que suman los movimientos de la lista: dos pastillas, ingresos
        // en verde y gastos en tinta. El saldo ya lo dice la tarjeta.
        if (_summary.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (index, total) in _summary.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: _TotalPill(
                            icon: LucideIcons.arrowDownLeft,
                            text:
                                'Ingresos ${privacy.summary(BigInt.parse(total['income_minor'].toString()), total['currency'] as String)}',
                            color: colors.income,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _TotalPill(
                            icon: LucideIcons.arrowUpRight,
                            text:
                                'Gastos ${privacy.summary(BigInt.parse(total['expense_minor'].toString()), total['currency'] as String)}',
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        // La aclaración, una sola vez y a un toque.
                        if (index == 0) const _TotalsNote(),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (_loading && _items.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: MovementSkeleton(),
          ),
        if (!_loading && _items.isEmpty && _error == null)
          _query.isNotEmpty && _activeFilters == 0 && _kind == null
              ? EmptyState(
                  compact: true,
                  title: 'No encontramos movimientos con «$_query».',
                  message: 'Prueba con otra palabra: se busca en la nota, la categoría y la cuenta.',
                  actionLabel: 'Borrar búsqueda',
                  onAction: _clearSearch,
                )
              : _filtering
              ? EmptyState(
                  compact: true,
                  title: 'No hay movimientos para estos filtros.',
                  message: 'Prueba con otro tipo, cuenta o rango de fechas.',
                  actionLabel: 'Limpiar filtros',
                  onAction: () {
                    _searchTimer?.cancel();
                    _searchField.clear();
                    setState(() {
                      _query = '';
                      _kind = _account = _category = null;
                      _from = _to = null;
                      _cancelled = false;
                    });
                    _load();
                  },
                )
              : EmptyState(
                  title: 'Aún no hay movimientos',
                  message: widget.workspace.canWrite
                      ? 'Registra tu primer gasto o ingreso con el botón «+». Aquí aparecerán agrupados por día.'
                      : 'Cuando alguien registre movimientos en este espacio, aparecerán aquí agrupados por día.',
                ),
      ],
    );
  }

  /// Quien puede escribir anula con un deslizamiento; la apertura de saldo y lo
  /// ya anulado no se deslizan (tienen su propio camino en el detalle).
  bool _canSwipe(Movement movement) =>
      widget.workspace.canWrite &&
      !_writing &&
      !movement.cancelled &&
      movement.kind != 'opening_balance';

  @override
  Widget build(BuildContext context) {
    final byId = {for (final c in _categories) c.id: c};
    final groups = groupByDay(_items);
    final entries = <Object>[
      const _Intro(),
      for (final group in groups) ...[group, ...group.items],
      const _Footer(),
    ];
    // Cada día es una tarjeta blanca: su encabezado abre la tarjeta y su último
    // movimiento la cierra. La lista sigue construyéndose fila por fila.
    final lastOfDay = {for (final group in groups) group.items.last.id};
    final selected = _accounts.where((a) => a.id == _account).firstOrNull;
    return Stack(
      children: [
        PistoRefresh(
          onRefresh: () async {
            if (!_writing) await _load();
          },
          child: ListView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              if (entry is _Intro) return _intro(context);
              if (entry is DayGroup) {
                return StaggeredEntry(
                  key: ValueKey('day:$index'),
                  index: index,
                  enabled: _entering,
                  child: DayCard(
                    top: true,
                    child: DayHeader(group: entry, inCard: true),
                  ),
                );
              }
              if (entry is Movement) {
                final category = movementCategory(entry, byId);
                final row = ContentTransition(
                  changeKey: (entry.id, entry.cancelled),
                  animateOnMount: _restored.remove(entry.id),
                  child: MovementRow(
                    movement: entry,
                    category: category,
                    flightId: 'movement:${entry.id}',
                    inset: 14,
                    onTap: () => _showDetail(entry, category),
                  ),
                );
                final first = entries[index - 1] is DayGroup;
                return StaggeredEntry(
                  key: ValueKey('${entry.id}:$index'),
                  index: index,
                  enabled: _entering,
                  child: DayCard(
                    bottom: lastOfDay.contains(entry.id),
                    divider: !first,
                    child: _canSwipe(entry)
                        ? Dismissible(
                            key: ValueKey('swipe:${entry.id}'),
                            movementDuration: motionDuration(
                              context,
                              const Duration(milliseconds: 200),
                            ),
                            resizeDuration: motionDuration(
                              context,
                              const Duration(milliseconds: 180),
                            ),
                            direction: DismissDirection.endToStart,
                            background: const _SwipeBackground(),
                            onDismissed: (_) => _swipeCancel(entry),
                            child: row,
                          )
                        : row,
                  ),
                );
              }
              if (_loadingMore) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: PistoLoader()),
                );
              }
              if (_items.isNotEmpty && _items.length >= _total) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      _total == 1
                          ? 'Un movimiento en total'
                          : '$_total movimientos en total',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ),
        // La cuenta que se está mirando, fija arriba cuando su tarjeta ya se
        // fue con el desplazamiento. Tocarla vuelve arriba.
        if (_accounts.isNotEmpty)
          Positioned(
            top: 4,
            left: 16,
            right: 16,
            child: IgnorePointer(
              ignoring: !_strip,
              child: AnimatedSlide(
                offset: _strip ? Offset.zero : const Offset(0, -1.2),
                duration: motionDuration(context, PistoMotion.springDuration),
                curve: PistoMotion.spring,
                child: AnimatedOpacity(
                  opacity: _strip ? 1 : 0,
                  duration: motionDuration(context, PistoMotion.fast),
                  child: _WalletStrip(
                    account: selected,
                    totals: _totals,
                    count: _accounts.where((a) => !a.archived).length,
                    onTap: () => _scroll.animateTo(
                      0,
                      duration: motionDuration(
                        context,
                        const Duration(milliseconds: 420),
                      ),
                      curve: PistoMotion.curve,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Un total de la lista (ingresos o gastos) en una pastilla tonal.
class _TotalPill extends StatelessWidget {
  const _TotalPill({
    required this.icon,
    required this.text,
    required this.color,
  });
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          color.withValues(alpha: .08),
          theme.colorScheme.surfaceContainerLowest,
        ),
        borderRadius: BorderRadius.circular(PistoTokens.radiusPill),
        border: Border.all(color: color.withValues(alpha: .16)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 7, 14, 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            // Si no cabe, el texto se encoge un poco en vez de cortarse.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  text,
                  maxLines: 1,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo que se ve debajo de la fila al deslizarla hacia la izquierda.
class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground();
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 20),
      color: scheme.errorContainer,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Anular',
            style: TextStyle(
              color: scheme.onErrorContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Icon(LucideIcons.ban, color: scheme.onErrorContainer),
        ],
      ),
    );
  }
}

@immutable
class _FilterValues {
  const _FilterValues({
    this.account,
    this.category,
    this.from,
    this.to,
    this.cancelled = false,
  });
  final String? account, category;
  final DateTime? from, to;
  final bool cancelled;
}

class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({
    required this.accounts,
    required this.categories,
    required this.values,
  });
  final List<Account> accounts;
  final List<Category> categories;
  final _FilterValues values;
  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

const filtersButtonKey = ValueKey<String>('movements-filters-button');

/// El botón de filtros, junto a la búsqueda y del mismo alto que el campo. Con
/// filtros puestos se llena de tinta y cuenta cuántos hay, para verlo sin abrir
/// la hoja (la misma selección en tinta que los chips y la barra inferior).
class _FiltersButton extends StatelessWidget {
  const _FiltersButton({required this.count, required this.onPressed});
  final int count;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = count > 0;
    final label = on ? 'Filtros · $count' : 'Filtros';
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          key: filtersButtonKey,
          // Sin filtros, blanco como el campo de búsqueda.
          color: on ? scheme.onSurface : scheme.surfaceContainerLowest,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    LucideIcons.slidersHorizontal,
                    size: 22,
                    color: on ? scheme.surface : scheme.onSurface,
                  ),
                  if (on)
                    Positioned(
                      top: 7,
                      right: 7,
                      child: Container(
                        width: 16,
                        height: 16,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 10,
                            height: 1,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Qué dejan fuera los totales de arriba: se lee tocando la «i», para que no
/// ocupe una línea fija de la pantalla.
class _TotalsNote extends StatelessWidget {
  const _TotalsNote();
  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Totales de movimientos activos filtrados; excluyen apertura y transferencias.',
    triggerMode: TooltipTriggerMode.tap,
    showDuration: const Duration(seconds: 5),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Icon(
        LucideIcons.info,
        size: 18,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late String? _account = widget.values.account;
  late String? _category = widget.values.category;
  late DateTime? _from = widget.values.from, _to = widget.values.to;
  late bool _cancelled = widget.values.cancelled;

  static DateTime _day(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Rangos que se piden casi siempre, para no abrir el calendario.
  List<(String, DateTime, DateTime)> get _quick {
    final today = _day(DateTime.now());
    return [
      ('Hoy', today, today),
      (
        'Esta semana',
        DateTime(today.year, today.month, today.day - (today.weekday - 1)),
        today,
      ),
      ('Este mes', DateTime(today.year, today.month), today),
      ('30 días', DateTime(today.year, today.month, today.day - 29), today),
    ];
  }

  bool _is(DateTime from, DateTime to) =>
      _from != null && _to != null && _day(_from!) == from && _day(_to!) == to;

  Future<void> _pickRange() async {
    final today = _day(DateTime.now());
    var start = _from ?? _to ?? today, end = _to ?? _from ?? today;
    if (start.isAfter(end)) (start, end) = (end, start);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: DateTimeRange(start: start, end: end),
    );
    if (picked != null && mounted) {
      setState(() {
        _from = picked.start;
        _to = picked.end;
      });
    }
  }

  /// Una fila tocable (etiqueta, valor y flecha) que abre un menú, en lugar de
  /// un campo con contorno y etiqueta flotante. «Todos» quita el filtro.
  Widget _pickerRow(
    String label,
    String? value,
    List<(String, String)> items,
    ValueChanged<String?> changed,
  ) {
    final theme = Theme.of(context);
    final current = items.where((item) => item.$1 == value).firstOrNull;
    return PopupMenuButton<String>(
      key: ValueKey('filter:$label'),
      tooltip: label,
      initialValue: current?.$1 ?? '',
      onSelected: (picked) =>
          setState(() => changed(picked.isEmpty ? null : picked)),
      itemBuilder: (_) => [
        const PopupMenuItem<String>(value: '', child: Text('Todos')),
        for (final item in items)
          PopupMenuItem<String>(
            value: item.$1,
            child: Text(item.$2, overflow: TextOverflow.ellipsis),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Text(label, style: theme.textTheme.bodyLarge),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                current?.$2 ?? 'Todos',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              LucideIcons.chevronDown,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quick = _quick;
    final custom =
        (_from != null || _to != null) && !quick.any((q) => _is(q.$2, q.$3));
    // El rango propio se nombra solo cuando es el elegido; si no, invita a elegirlo.
    final customLabel = !custom
        ? 'Otro rango…'
        : _from != null && _to != null
        ? formatRange(_from!, _to!)
        : _from != null
        ? 'Desde ${formatDay(_from!)}'
        : 'Hasta ${formatDay(_to!)}';
    Widget rangeChip(String label, bool selected, VoidCallback onTap) =>
        ChoiceChip(
          label: Text(label),
          showCheckmark: false,
          selected: selected,
          onSelected: (_) => onTap(),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Filtros', style: theme.textTheme.titleMedium),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, const _FilterValues()),
                  child: const Text('Limpiar filtros'),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text('Fecha', style: theme.textTheme.labelLarge),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    rangeChip(
                      'Todas',
                      _from == null && _to == null,
                      () => setState(() => _from = _to = null),
                    ),
                    for (final (label, from, to) in quick)
                      rangeChip(label, _is(from, to), () {
                        setState(() {
                          _from = from;
                          _to = to;
                        });
                      }),
                    rangeChip(customLabel, custom, _pickRange),
                  ],
                ),
              ],
            ),
            // Cuenta, categoría y anulados: filas con una línea fina, sin cajas.
            Column(
              children: [
                const Divider(height: 1),
                _pickerRow(
                  'Cuenta',
                  _account,
                  widget.accounts
                      .map(
                        (a) => (
                          a.id,
                          '${a.name}${a.archived ? ' (archivada)' : ''}',
                        ),
                      )
                      .toList(),
                  (value) => _account = value,
                ),
                const Divider(height: 1),
                _pickerRow(
                  'Categoría',
                  _category,
                  widget.categories
                      .map(
                        (c) => (
                          c.id,
                          '${c.name}${c.archived ? ' (archivada)' : ''}',
                        ),
                      )
                      .toList(),
                  (value) => _category = value,
                ),
                const Divider(height: 1),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mostrar anulados'),
              value: _cancelled,
              onChanged: (value) => setState(() => _cancelled = value),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                _FilterValues(
                  account: _account,
                  category: _category,
                  from: _from,
                  to: _to,
                  cancelled: _cancelled,
                ),
              ),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// El detalle de un movimiento, como un recibo: arriba, sobre un tinte del color
/// de su categoría, el icono, el importe grande y qué fue; una línea punteada; y
/// debajo los datos, con la cuenta en su color de tarjeta. Al abrirse, el icono
/// aparece con un pequeño rebote y el importe cuenta hasta su valor.
class _MovementDetail extends StatelessWidget {
  const _MovementDetail({
    required this.movement,
    required this.category,
    required this.accounts,
    required this.flying,
    required this.iconKey,
    required this.canEdit,
    required this.canRestore,
    required this.onCorrect,
    required this.onCancel,
    required this.onRestore,
    required this.onChanges,
  });
  final Movement movement;
  final Category? category;
  final Map<String, Account> accounts;

  /// Mientras el icono vuela desde la fila, el del recibo no se dibuja.
  final ValueListenable<bool> flying;

  /// Dónde aterriza el vuelo.
  final GlobalKey iconKey;
  final bool canEdit, canRestore;
  final VoidCallback onCorrect, onCancel, onRestore, onChanges;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final colors = PistoColors.of(context);
    final entries = movement.entries;
    Map<String, dynamic>? entry(bool negative) => entries.isEmpty
        ? null
        : entries.firstWhere(
            (e) =>
                BigInt.parse(e['amount_minor'].toString()).isNegative ==
                negative,
            orElse: () => entries.first,
          );
    Widget accountValue(Map<String, dynamic>? source) {
      final name = (source?['account_name'] ?? '').toString();
      final account = accounts[source?['account_id']];
      if (account == null) return Text(name);
      return Row(
        children: [
          // La cuenta en miniatura, con el color de su tarjeta.
          Container(
            width: 22,
            height: 15,
            decoration: BoxDecoration(
              color: accountDisplayColor(account.kind, account.color),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(child: Text(name)),
        ],
      );
    }

    Widget line(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: TextStyle(color: muted)),
          ),
          Expanded(child: value),
        ],
      ),
    );
    final lines = <Widget>[
      line('Tipo', Text(movementNames[movement.kind] ?? movement.kind)),
      if (movement.data['category_name'] != null)
        line(
          'Categoría',
          Row(
            children: [
              CategoryDot(category: category, size: 20),
              const SizedBox(width: 8),
              Flexible(child: Text(movement.data['category_name'] as String)),
            ],
          ),
        ),
      if (movement.kind == 'transfer') ...[
        line('Origen', accountValue(entry(true))),
        line('Destino', accountValue(entry(false))),
      ] else if (entries.isNotEmpty)
        line('Cuenta', accountValue(entry(true))),
      line('Fecha', Text(formatDateTime(movement.occurred))),
      // Si la nota ya es el título de arriba, no se repite aquí.
      if (movement.note.trim().isNotEmpty &&
          movement.note.trim() != movementTitle(movement))
        line('Nota', Text(movement.note)),
      if (movement.cancelled) line('Estado', const Text('Anulado')),
    ];
    // El importe lleva el color de su signo: verde si entra, tinta si sale.
    final amountColor = movement.cancelled
        ? muted
        : movement.kind == 'income'
        ? colors.income
        : scheme.onSurface;
    final money = movementMoney(movement);
    final tone = movement.cancelled || category == null
        ? scheme.outline
        : categoryColor(category!.color);
    final tint = Color.alphaBlend(
      tone.withValues(alpha: theme.brightness == Brightness.dark ? .16 : .10),
      scheme.surface,
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: tint,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
                child: Column(
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.outline.withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _PopIn(
                      flying: flying,
                      landingKey: iconKey,
                      child:
                          movement.kind == 'income' ||
                              movement.kind == 'expense'
                          ? CategoryDot(category: category, size: 56)
                          : Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                movement.kind == 'transfer'
                                    ? LucideIcons.arrowLeftRight
                                    : LucideIcons.flag,
                                color: muted,
                              ),
                            ),
                    ),
                    const SizedBox(height: 14),
                    if (money != null)
                      MoneyText(
                        money.$1,
                        money.$2,
                        signed: money.$3,
                        size: 40,
                        weight: FontWeight.w800,
                        color: amountColor,
                        hidden: PrivacyScope.of(context).hideAmounts,
                        countOnAppear: true,
                        alignment: Alignment.center,
                        decoration: movement.cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    const SizedBox(height: 4),
                    Text(
                      movementTitle(movement),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
            // El corte del recibo.
            SizedBox(
              height: 1,
              child: CustomPaint(painter: _DashedLine(scheme.outlineVariant)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, item) in lines.indexed) ...[
                    if (index > 0) const Divider(height: 1),
                    item,
                  ],
                  const SizedBox(height: 16),
                  // Una acción principal; anular y el historial, más discretos.
                  if (canEdit)
                    FilledButton(
                      onPressed: onCorrect,
                      child: const Text('Corregir'),
                    ),
                  if (canRestore)
                    FilledButton(
                      onPressed: onRestore,
                      child: const Text('Restaurar'),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (canEdit)
                        Expanded(
                          child: TextButton(
                            onPressed: onCancel,
                            style: TextButton.styleFrom(
                              foregroundColor: scheme.error,
                            ),
                            child: const Text('Anular'),
                          ),
                        ),
                      if (canEdit) const SizedBox(width: 8),
                      Expanded(
                        child: TextButton(
                          onPressed: onChanges,
                          child: const Text('Cambios'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El icono del recibo. Si llega volando desde la fila, se oculta hasta que el
/// vuelo aterriza; si no, aparece creciendo con el resorte de la app.
class _PopIn extends StatelessWidget {
  const _PopIn({
    required this.child,
    required this.flying,
    required this.landingKey,
  });
  final Widget child;
  final ValueListenable<bool> flying;
  final GlobalKey landingKey;

  @override
  Widget build(BuildContext context) {
    final arriving = flying.value;
    return KeyedSubtree(
      key: landingKey,
      child: ValueListenableBuilder<bool>(
        valueListenable: flying,
        builder: (context, inFlight, child) =>
            Opacity(opacity: inFlight ? 0 : 1, child: child),
        child: arriving
            ? child
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: reduceMotion(context) ? 1 : .6, end: 1),
                duration: motionDuration(context, PistoMotion.springDuration),
                curve: PistoMotion.spring,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: child,
              ),
      ),
    );
  }
}

/// Línea punteada horizontal: el corte del recibo.
class _DashedLine extends CustomPainter {
  const _DashedLine(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (double x = 4; x < size.width; x += 9) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + 4, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedLine oldDelegate) => color != oldDelegate.color;
}

/// La franja fija de la cuenta elegida (o de todas): su color, su nombre y su
/// saldo, en pequeño. Es la tarjeta de arriba, recogida.
class _WalletStrip extends StatelessWidget {
  const _WalletStrip({
    required this.account,
    required this.totals,
    required this.count,
    required this.onTap,
  });
  final Account? account;
  final Map<String, BigInt> totals;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final value = account;
    final base = value == null
        ? Theme.of(context).colorScheme.inverseSurface
        : accountDisplayColor(value.kind, value.color);
    final ink =
        1.05 / (base.computeLuminance() + .05) >=
            (base.computeLuminance() + .05) / .05
        ? Colors.white
        : Colors.black;
    final money = value == null
        ? (totals.isEmpty ? null : (totals.values.first, totals.keys.first))
        : (value.balance, value.currency);
    return Semantics(
      button: true,
      label: 'Volver arriba: ${value?.name ?? 'Todas las cuentas'}',
      excludeSemantics: true,
      child: Material(
        color: base,
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: .3),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            child: Row(
              children: [
                Icon(
                  value == null
                      ? LucideIcons.layers
                      : accountDisplayIcon(value.kind, value.icon),
                  size: 18,
                  color: ink,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    value?.name ?? 'Todas las cuentas · $count',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (money != null)
                  MoneyText(
                    money.$1,
                    money.$2,
                    size: 16,
                    weight: FontWeight.w700,
                    color: ink,
                    softColor: ink.withValues(alpha: .7),
                    hidden: PrivacyScope.of(context).hideTotals,
                    alignment: Alignment.centerRight,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
