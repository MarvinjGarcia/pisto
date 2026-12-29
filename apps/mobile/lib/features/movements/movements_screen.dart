import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/pisto_nav_bar.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/format.dart';
import '../../core/usage_store.dart';

import '../../core/motion/row_motion.dart';
import '../../core/motion/flight.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/content_transition.dart';
import '../../core/motion/staggered_entry.dart';
import '../categories/category.dart';
import '../workspaces/finance_repository.dart';
import '../accounts/account_style.dart';
import 'movement_detail.dart';
import 'movement_filters.dart';
import 'movement_groups.dart';
import 'movement_repository.dart';
import 'movement_saved.dart';
import 'movement_totals.dart';
import 'quick_add_sheet.dart';
import 'batch/batch_add_sheet.dart';
import '../../core/mascot/mascot.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/title_bar.dart';
import 'movement_row.dart';
import 'movements_preset.dart';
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
    this.onRecorded,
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

  /// Se avisa tras registrar algo nuevo desde aquí: cuenta para la racha.
  final VoidCallback? onRecorded;
  @override
  State<MovementsScreen> createState() => _MovementsScreenState();
}

/// Lo que se dibuja en la lista además de los días y sus filas.
enum _Edge { intro, footer }

/// Una fila de la tarjeta de un día: un movimiento o sus ajustes juntos.
class _Row {
  const _Row(
    this.item, {
    required this.first,
    required this.last,
    this.nested = false,
  });
  final Object item;
  final bool first, last;

  /// Un ajuste dentro de su grupo abierto.
  final bool nested;
}

OutlineInputBorder _searchBorder([Color? focus]) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(999),
  borderSide: focus == null
      ? BorderSide.none
      : BorderSide(color: focus, width: 1.5),
);

/// Cuántos movimientos trae una página, y cuántos da el servidor como máximo.
const _pageSize = 25, _maxPageSize = 100;

class _MovementsScreenState extends State<MovementsScreen> {
  final _scroll = ScrollController();

  /// El final de la lista: solo existe cuando está cerca de verse.
  final _footerKey = GlobalKey();

  /// El color de cada cuenta, para la marca bajo el importe de cada fila.
  Map<String, Color> get _accountColors => {
    for (final account in _accounts)
      account.id: accountDisplayColor(account.kind, account.color),
  };

  final _searchField = TextEditingController();
  final _searchFocus = FocusNode();

  /// El campo de búsqueda está abierto. Con algo buscado, siempre.
  bool _searching = false;
  Timer? _searchTimer;
  List<Movement> _items = [];
  final _restored = <String>{};

  /// Los movimientos que ya se vieron con estos filtros: los que lleguen
  /// después (uno recién guardado) entran abriéndose en la lista.
  final _known = <String>{};
  final _fresh = <String>{};

  /// Los que se están anulando desde el detalle: su fila se cierra antes de
  /// quitarla.
  final _leaving = <String, Completer<void>>{};
  List<Account> _accounts = [];
  List<Category> _categories = [];

  /// Vuelve a leer la lista cuando ya no quedan cambios en marcha. Se lee también
  /// tras una respuesta incierta, con su aviso a la vista.
  Future<void> _reloadAfterWrite() async {
    if (!mounted || _writes > 0) return;
    final warning = _writeWarning;
    _writeWarning = null;
    await _load(silent: true);
    if (mounted && warning != null) setState(() => _error = warning);
  }

  /// Cuentas y categorías cambian poco: se piden al abrir y al actualizar, no en
  /// cada filtro.
  bool _catalogReady = false;
  int _catalogSerial = 0;
  int _total = 0;
  List<Map<String, dynamic>> _summary = const [];

  /// Los totales del mes, para la franja de la lista sin filtrar.
  MovementPage? _month;
  bool _monthLoading = false;
  int _monthSerial = 0;
  String? _error;

  late MovementFilters _filters = widget.preset == null
      ? const MovementFilters()
      : MovementFilters.preset(widget.preset!);

  /// Los filtros con los que llegaron las filas que se ven. Si no son los
  /// elegidos, esas filas no responden a lo que se pidió: van atenuadas mientras
  /// llega la respuesta y desaparecen si no llega.
  MovementFilters? _shownFor;

  /// Con qué frecuencia sale cada categoría en la lista sin filtrar por ella.
  Map<String, int> _categoryUses = const {};

  bool _loading = true, _loadingMore = false;

  /// Falló la página siguiente: no se vuelve a pedir sola, espera un toque.
  bool _moreFailed = false;

  /// Días con sus ajustes de saldo abiertos, y los que se acaban de abrir.
  final _openAdjustments = <DateTime>{};
  final _revealed = <String>{};

  /// Las primeras filas entran escalonadas; se apaga tras el primer pintado
  /// para que lo que aparezca al desplazarse o actualizar no se anime.
  bool _entering = true;
  int _generation = 0;

  /// Anular y restaurar van de uno en uno: el segundo espera al primero en vez
  /// de perderse.
  Future<void> _lastWrite = Future.value();
  int _writes = 0;

  /// Lo que falló al anular, para contarlo cuando la lista se vuelva a leer.
  String? _writeWarning;

  Future<void> _write(Future<void> Function() action) {
    _writes++;
    // Lo que se estuviera leyendo es de antes de este cambio: no debe llegar
    // después y devolver a la lista lo que se acaba de quitar.
    if (mounted && _loading && _current) {
      _generation++;
      setState(() => _loading = false);
    }
    return _lastWrite = _lastWrite
        .then((_) => action())
        .whenComplete(() => _writes--);
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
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
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Las filas que se ven responden a los filtros elegidos.
  bool get _current => _shownFor == _filters;

  void _onRefresh() {
    // Con una anulación en marcha no hace falta: al acabar se vuelve a leer.
    if (mounted && _writes == 0) _load(silent: true);
  }

  Future<void> _fetchCatalog() async {
    final serial = ++_catalogSerial;
    final id = widget.workspace.id;
    final results = await Future.wait<Object>([
      widget.finance.accounts(id),
      widget.finance.categories(id),
    ]);
    if (!mounted || serial != _catalogSerial) return;
    setState(() {
      _accounts = results[0] as List<Account>;
      _categories = results[1] as List<Category>;
      _catalogReady = true;
    });
  }

  /// Antes de elegir cuenta o categoría: espera a que estén, o las pide otra vez.
  Future<bool> _ensureCatalog() async {
    if (_catalogReady) return true;
    try {
      await _fetchCatalog();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('No pudimos cargar tus cuentas y categorías.'),
            ),
          );
      }
    }
    return mounted && _catalogReady;
  }

  /// Cuánto salió y entró este mes. Si falla, la franja no aparece: no es
  /// imprescindible.
  Future<void> _fetchMonth() async {
    final serial = ++_monthSerial;
    final now = DateTime.now();
    final month = MovementFilters(
      from: DateTime(now.year, now.month),
      to: DateTime(now.year, now.month, now.day),
    );
    _monthLoading = true;
    MovementPage? page;
    try {
      page = await widget.repository.movements(widget.workspace.id, {
        ...month.toQuery(0),
        'limit': '1',
      });
    } catch (_) {
      page = null;
    }
    if (!mounted || serial != _monthSerial) return;
    setState(() {
      _month = page;
      _monthLoading = false;
    });
  }

  /// Los primeros [count] movimientos, en las páginas que hagan falta: al
  /// actualizar se piden todos los que ya se habían cargado, para no acortar la
  /// lista bajo el dedo.
  Future<MovementPage> _fetch(MovementFilters filters, int count) async {
    final id = widget.workspace.id;
    if (count <= _pageSize) {
      return widget.repository.movements(id, filters.toQuery(0));
    }
    final pages = await Future.wait([
      for (var offset = 0; offset < count; offset += _maxPageSize)
        widget.repository.movements(id, {
          ...filters.toQuery(offset),
          'limit': '${math.min(_maxPageSize, count - offset)}',
        }),
    ]);
    final seen = <String>{};
    return MovementPage.of(
      items: [
        for (final page in pages)
          for (final item in page.items)
            if (seen.add(item.id)) item,
      ],
      total: pages.first.total,
      summary: pages.first.summary,
    );
  }

  /// [silent]: actualización en segundo plano; si falla se conserva la lista.
  /// [reload] vuelve a pedir también cuentas, categorías y totales del mes.
  Future<void> _load({bool silent = false, bool reload = false}) async {
    final generation = ++_generation;
    final filters = _filters;
    final again = silent || reload;
    // Con otros filtros puestos los totales del mes no se ven: se pedirán al
    // quitarlos.
    if (again && filters.any) {
      _month = null;
      _monthSerial++; // Y lo que esté en camino ya no vale.
      _monthLoading = false;
    }
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    if (!filters.any && (again || _month == null)) unawaited(_fetchMonth());
    var loaded = false;
    try {
      final results = await Future.wait<Object?>([
        _fetch(filters, silent && _current ? _items.length : _pageSize),
        if (again || !_catalogReady) _fetchCatalog(),
      ]);
      if (!mounted || generation != _generation) return;
      final page = results.first as MovementPage;
      loaded = true;
      if (!_current) _known.clear();
      final arrived = page.items.map((item) => item.id);
      setState(() {
        _shownFor = filters;
        _items = page.items;
        _total = page.total;
        _summary = page.summary;
        _moreFailed = false;
        _fresh
          ..clear()
          ..addAll(
            _known.isEmpty
                ? const []
                : arrived.where((id) => !_known.contains(id)),
          );
        if (filters.category == null) _categoryUses = _countCategories();
      });
      _known.addAll(arrived);
    } catch (error) {
      if (mounted &&
          generation == _generation &&
          !(silent && _current && _items.isNotEmpty)) {
        setState(() {
          _error = movementErrorText(error);
          if (_current) return;
          // Lo que se veía era de otros filtros: no se deja bajo estos.
          _items = [];
          _total = 0;
          _shownFor = null;
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _fresh.clear();
          // Si la primera página no llena la pantalla, se pide la siguiente.
          if (loaded) _fillScreen();
          if (_items.isNotEmpty) _entering = false;
        });
      }
    }
  }

  Map<String, int> _countCategories() {
    final uses = <String, int>{};
    for (final movement in _items) {
      final id = movement.data['category_id'] as String?;
      if (id != null && !movement.cancelled) uses[id] = (uses[id] ?? 0) + 1;
    }
    return uses;
  }

  /// Tras llegar una página, pide otra solo si el final de la lista ya está a la
  /// vista (o casi). No vale con medir lo que falta por deslizar: si lo nuevo
  /// queda fuera de la pantalla la lista no se vuelve a medir, y con la medida
  /// vieja se pedirían todas las páginas seguidas.
  void _fillScreen() {
    if (_footerKey.currentContext != null) _maybeLoadMore();
  }

  void _maybeLoadMore() {
    if (!mounted || !_scroll.hasClients) return;
    if (_loading || _loadingMore || _moreFailed || !_current) return;
    if (_items.length < _total && _scroll.position.extentAfter < 600) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    final generation = _generation;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final page = await widget.repository.movements(
        widget.workspace.id,
        _filters.toQuery(_items.length),
      );
      if (!mounted || generation != _generation) return;
      // Si algo se guardó entre tanto, la página repite los últimos.
      final shown = {for (final item in _items) item.id};
      final more = page.items.where((item) => shown.add(item.id)).toList();
      _known.addAll(more.map((item) => item.id));
      setState(() {
        _items = [..._items, ...more];
        // Una página sin nada nuevo con total mayor es una carrera: se deja de
        // pedir.
        _total = more.isEmpty ? _items.length : page.total;
        _summary = page.summary;
        _loadingMore = false;
        if (_filters.category == null) _categoryUses = _countCategories();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fillScreen());
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _loadingMore = false;
          _moreFailed = true;
        });
      }
    }
  }

  /// Registra uno nuevo, corrige [movement] o repite [template] con fecha de hoy.
  Future<void> _form({Movement? movement, Movement? template}) async {
    if (!widget.workspace.canWrite) return;
    var batch = false;
    SavedMovement? saved;
    await showQuickAdd(
      context,
      workspace: widget.workspace,
      finance: widget.finance,
      repository: widget.repository,
      usage: widget.usage,
      movement: movement,
      template: template,
      onSaved: (summary) => saved = summary,
      onBatch: movement == null && template == null ? () => batch = true : null,
    );
    if (batch && mounted) {
      final count = await showBatchAdd(
        context,
        workspace: widget.workspace,
        finance: widget.finance,
        repository: widget.repository,
        usage: widget.usage,
      );
      if (count > 0) saved = SavedMovement(savedMovementsText(count));
    }
    // Se refresca siempre: tras una respuesta incierta el servidor pudo guardar.
    widget.onDataChanged?.call();
    if (!mounted) return;
    if (saved case final saved?) {
      widget.onRecorded?.call();
      showMovementSaved(
        context,
        saved,
        repository: widget.repository,
        workspaceId: widget.workspace.id,
        onUndone: () {
          widget.onDataChanged?.call();
          if (mounted) _load(silent: true);
        },
      );
    }
    await _load(silent: true);
  }

  /// Quita una fila de la lista antes de que el servidor lo confirme.
  void _drop(Movement movement) => setState(() {
    _leaving.remove(movement.id);
    _items = _items.where((item) => item.id != movement.id).toList();
    if (_total > 0) _total--;
  });

  /// Anular desde el detalle: pide confirmación (y ofrece «Deshacer» después).
  Future<void> _cancel(Movement movement) async {
    if (!widget.workspace.canWrite) return;
    final confirmed = await confirmCancelMovement(context);
    if (!confirmed || !mounted) return;
    if (!_filters.cancelled && !reduceMotion(context)) {
      // La fila se cierra y luego sale de la lista (sin «anulados» a la vista
      // ya no aparecería). Solo si se ve: dentro de un grupo cerrado no hay
      // fila que cerrar.
      if (_onScreen(movement)) {
        final closed = Completer<void>();
        setState(() => _leaving[movement.id] = closed);
        await closed.future;
        if (!mounted) return;
      }
      _drop(movement);
    }
    await _applyCancel(movement);
  }

  bool _onScreen(Movement movement) =>
      _items.any((item) => item.id == movement.id) &&
      FlightAnchor.rectOf('movement:${movement.id}') != null;

  /// Deslizar para anular: la fila ya salió (la quita `Dismissible`), no se pide
  /// confirmación porque «Deshacer» lo revierte.
  Future<void> _swipeCancel(Movement movement) async {
    _drop(movement);
    // `Dismissible` exige que la fila salga del árbol en este mismo cuadro: se
    // espera a que se pinte antes de seguir, por si el servidor falla enseguida
    // y la lista vuelve a incluirla.
    await WidgetsBinding.instance.endOfFrame;
    await _applyCancel(movement);
  }

  Future<void> _applyCancel(Movement movement) async {
    var cancelled = false;
    await _write(() async {
      try {
        await widget.repository.cancelMovement(
          widget.workspace.id,
          movement.id,
        );
        cancelled = true;
        Haptics.cancelled();
      } catch (error) {
        _writeWarning = movementErrorText(error);
      }
    });
    widget.onDataChanged?.call();
    if (!mounted) return;
    if (cancelled) _offerUndo(movement);
    await _reloadAfterWrite();
  }

  void _offerUndo(Movement movement) =>
      offerMovementUndo(context, () => _restore(movement));

  /// Deshace una anulación (desde «Deshacer» o desde el detalle). Es idempotente:
  /// tras una respuesta incierta basta con mirar la lista, que se vuelve a leer.
  Future<void> _restore(Movement movement) async {
    if (!widget.workspace.canWrite) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    String? failure;
    await _write(() async {
      try {
        await widget.repository.restoreMovement(
          widget.workspace.id,
          movement.id,
        );
        _restored.add(movement.id);
        Haptics.saved();
      } catch (error) {
        failure = restoreFailure(error);
      }
    });
    widget.onDataChanged?.call();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(failure ?? 'Movimiento restaurado')),
      );
    await _reloadAfterWrite();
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
    if (mounted) _apply(_filters.withQuery(text.trim()));
  }

  /// Abre la búsqueda con el teclado listo, o la cierra y quita lo buscado.
  void _toggleSearch() {
    Haptics.selection();
    if (_searching) {
      _searchFocus.unfocus();
      _clearSearch();
      setState(() => _searching = false);
      return;
    }
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searching) _searchFocus.requestFocus();
    });
  }

  void _clearSearch() {
    _searchTimer?.cancel();
    _searchField.clear();
    _applySearch('');
    setState(() {});
  }

  /// Pone otros filtros y pide sus movimientos. Lo que se ve queda atenuado
  /// hasta que llegan.
  void _apply(MovementFilters next) {
    if (next == _filters) return;
    setState(() {
      _filters = next;
      _restored.clear();
    });
    // Desde el recibo se puede filtrar con la lista muy abajo: se sube a donde
    // se ven los filtros puestos.
    if (_scroll.hasClients && _scroll.offset > 160) _scroll.jumpTo(0);
    _load();
  }

  void _clearFilters() {
    _searchTimer?.cancel();
    _searchField.clear();
    _searchFocus.unfocus();
    _searching = false;
    _apply(const MovementFilters());
  }

  void _showDetail(Movement movement, Category? category) {
    final categoryId = movement.data['category_id'] as String?;
    showMovementDetail(
      context,
      movement: movement,
      category: category,
      accounts: _accounts,
      canWrite: widget.workspace.canWrite,
      flightId: 'movement:${movement.id}',
      onCorrect: () => _form(movement: movement),
      onRepeat: () => _form(template: movement),
      onCancel: () => _cancel(movement),
      onRestore: () => _restore(movement),
      onChanges: () => showMovementRevisions(
        context,
        repository: widget.repository,
        workspaceId: widget.workspace.id,
        movement: movement,
      ),
      onCategory: categoryId == null || categoryId == _filters.category
          ? null
          : () => _apply(_filters.withCategory(categoryId)),
      onAccount: (id) => _apply(_filters.withAccount(id)),
      filteredAccount: _filters.account,
    );
  }

  void _toggleAdjustments(AdjustmentGroup group) => setState(() {
    _revealed.clear();
    if (_openAdjustments.remove(group.day)) return;
    _openAdjustments.add(group.day);
    // Los que salen ahora se abren; al volver a pasar por ellos, ya están.
    _revealed.addAll(group.items.map((item) => item.id));
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealed.clear());
  });

  /// La franja de totales: los del mes con la lista entera, los de lo filtrado
  /// con algún filtro puesto.
  Widget? _totals() {
    if (_filters.any) {
      if (!_current) return _loading ? MovementTotals.skeleton() : null;
      if (_items.isEmpty) return null;
      return MovementTotals(
        count: _total,
        summary: _summary,
        currency: widget.workspace.currency,
        onClear: _filters.chips ? _clearFilters : null,
      );
    }
    final month = _month;
    if (_current && _items.isEmpty) return null;
    if (month == null) return _monthLoading ? MovementTotals.skeleton() : null;
    final now = DateTime.now();
    return MovementTotals(
      title: capitalized(formatMonthYear(now)),
      count: month.total,
      summary: month.summary,
      currency: widget.workspace.currency,
      onTap: () => _apply(
        _filters.withDates(
          DateTime(now.year, now.month),
          DateTime(now.year, now.month, now.day),
        ),
      ),
    );
  }

  Widget _searchBox(ColorScheme scheme) => TextField(
    controller: _searchField,
    focusNode: _searchFocus,
    textInputAction: TextInputAction.search,
    onChanged: _onSearchChanged,
    onSubmitted: (text) {
      _searchTimer?.cancel();
      _applySearch(text);
    },
    decoration: InputDecoration(
      isDense: true,
      // Una píldora blanca sobre el papel, como las tarjetas.
      fillColor: scheme.surfaceContainerLowest,
      border: _searchBorder(),
      enabledBorder: _searchBorder(),
      focusedBorder: _searchBorder(scheme.onSurface),
      hintText: 'Buscar: farmacia, salario…',
      contentPadding: const EdgeInsets.fromLTRB(18, 13, 12, 13),
      suffixIcon: _searchField.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Borrar búsqueda',
              onPressed: _clearSearch,
              icon: const Icon(LucideIcons.x),
            ),
    ),
  );

  Widget _intro(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totals = _totals();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ScreenTitle('Movimientos'),
        // Con el título en la barra de arriba no hay nada de lo que separarse.
        SizedBox(height: ScreenTitleHost.hosts(context) ? 4 : 12),
        if (widget.workspace.canWrite && widget.showCreateButton)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => _form(),
                icon: const Icon(LucideIcons.plus),
                label: const Text('Nuevo movimiento'),
              ),
            ),
          ),
        MovementFilterBar(
          filters: _filters,
          accounts: _accounts,
          categories: _categories,
          frequentCategories: _categoryUses,
          catalogReady: _ensureCatalog,
          onChanged: _apply,
          searching: _searching,
          onSearch: _toggleSearch,
        ),
        // La búsqueda solo ocupa sitio mientras se usa.
        ContentResize(
          child: _searching
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _searchBox(scheme),
                )
              : const SizedBox(width: double.infinity),
        ),
        if (totals != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: totals),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(_error!, style: TextStyle(color: scheme.error)),
                ),
                TextButton(
                  onPressed: () => _load(reload: true),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        if (_loading && _items.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: MovementSkeleton(),
          ),
        if (!_loading && _current && _items.isEmpty && _error == null)
          _filters.query.isNotEmpty && !_filters.chips
              ? EmptyState(
                  compact: true,
                  title: 'No encontramos movimientos con «${_filters.query}».',
                  message: 'Prueba con otra palabra: se busca en la nota, la categoría y la cuenta.',
                  actionLabel: 'Borrar búsqueda',
                  onAction: _clearSearch,
                )
              : _filters.any
              ? EmptyState(
                  compact: true,
                  title: 'No hay movimientos para estos filtros.',
                  message: 'Prueba con otro tipo, cuenta o rango de fechas.',
                  actionLabel: 'Quitar filtros',
                  onAction: _clearFilters,
                )
              : EmptyState(
                  mascot: MascotPose.hello,
                  title: 'Aún no hay movimientos',
                  message: widget.workspace.canWrite
                      ? 'Registra tu primer gasto o ingreso con el botón «+». Aquí aparecerán agrupados por día.'
                      : 'Cuando alguien registre movimientos en este espacio, aparecerán aquí agrupados por día.',
                ),
      ],
    );
  }

  /// Lo que se ve de los filtros anteriores mientras llega lo nuevo: atenuado y
  /// sin responder a los toques.
  Widget _stale(Widget child) => IgnorePointer(
    ignoring: !_current,
    child: AnimatedOpacity(
      opacity: _current ? 1 : .4,
      duration: motionDuration(context, PistoMotion.fast),
      child: child,
    ),
  );

  /// Quien puede escribir anula con un deslizamiento; la apertura de saldo y lo
  /// ya anulado no se deslizan (tienen su propio camino en el detalle).
  bool _canSwipe(Movement movement) =>
      widget.workspace.canWrite &&
      !movement.cancelled &&
      movement.kind != 'opening_balance';

  List<_Row> _rowsOf(DayGroup group) {
    final items = [
      for (final entry in dayEntries(group)) ...[
        (entry, false),
        if (entry is AdjustmentGroup && _openAdjustments.contains(entry.day))
          for (final movement in entry.items) (movement as Object, true),
      ],
    ];
    return [
      for (final (index, (item, nested)) in items.indexed)
        _Row(
          item,
          first: index == 0,
          last: index == items.length - 1,
          nested: nested,
        ),
    ];
  }

  Widget _movement(_Row row, Map<String, Category> byId) {
    final entry = row.item as Movement;
    final category = movementCategory(entry, byId);
    final content = RowMotion(
      key: ValueKey('motion:${entry.id}'),
      entering:
          _fresh.contains(entry.id) ||
          _restored.contains(entry.id) ||
          _revealed.contains(entry.id),
      leaving: _leaving[entry.id],
      child: ContentTransition(
        changeKey: (entry.id, entry.cancelled),
        animateOnMount: _restored.remove(entry.id),
        child: MovementRow(
          movement: entry,
          category: category,
          flightId: 'movement:${entry.id}',
          inset: row.nested ? 24 : 14,
          accountColors: _accountColors,
          onTap: () => _showDetail(entry, category),
        ),
      ),
    );
    if (!_canSwipe(entry)) return content;
    return Dismissible(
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
      child: content,
    );
  }

  Widget _footer(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: PistoLoader()),
      );
    }
    if (_moreFailed) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
        child: Column(
          children: [
            Text('No pudimos cargar más movimientos.', style: soft),
            TextButton(onPressed: _loadMore, child: const Text('Reintentar')),
          ],
        ),
      );
    }
    if (_items.isEmpty || !_current || _items.length < _total) {
      return const SizedBox.shrink();
    }
    // Al final de la lista la mascota se echa a dormir: no hay más.
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 16),
      child: Column(
        children: [
          const PistoMascot(pose: MascotPose.sleep, size: 72),
          const SizedBox(height: 4),
          Text(
            _total == 1
                ? 'Un movimiento en total'
                : '${formatCount(_total)} movimientos en total',
            style: soft,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final c in _categories) c.id: c};
    final groups = groupByDay(_items);
    // Cada día es una tarjeta blanca: su encabezado abre la tarjeta y su última
    // fila la cierra. La lista sigue construyéndose fila por fila.
    final entries = <Object>[
      _Edge.intro,
      for (final group in groups) ...[group, ..._rowsOf(group)],
      _Edge.footer,
    ];
    final partial = _items.length < _total ? groups.lastOrNull : null;
    return Stack(
      children: [
        PistoRefresh(
          onRefresh: () => _load(reload: true),
          child: ListView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(20, 8, 20, navBarClearance(context)),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              if (entry == _Edge.intro) return _intro(context);
              if (entry == _Edge.footer) {
                return KeyedSubtree(key: _footerKey, child: _footer(context));
              }
              if (entry is DayGroup) {
                return StaggeredEntry(
                  key: ValueKey('day:$index'),
                  index: index,
                  enabled: _entering,
                  child: DayCard(
                    top: true,
                    child: _stale(
                      DayHeader(
                        group: entry,
                        inCard: true,
                        complete: entry != partial,
                      ),
                    ),
                  ),
                );
              }
              final row = entry as _Row;
              final item = row.item;
              return StaggeredEntry(
                key: ValueKey(
                  item is Movement ? '${item.id}:$index' : 'adjustments:$index',
                ),
                index: index,
                enabled: _entering,
                child: DayCard(
                  bottom: row.last,
                  divider: !row.first,
                  child: _stale(
                    item is AdjustmentGroup
                        ? AdjustmentsRow(
                            group: item,
                            open: _openAdjustments.contains(item.day),
                            inset: 14,
                            onTap: () => _toggleAdjustments(item),
                          )
                        : _movement(row, byId),
                  ),
                ),
              );
            },
          ),
        ),
        // Mientras llega lo filtrado, una línea sobre la lista, que no la
        // empuja. Las actualizaciones de fondo no se anuncian.
        if (_loading && !_current && _items.isNotEmpty)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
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
