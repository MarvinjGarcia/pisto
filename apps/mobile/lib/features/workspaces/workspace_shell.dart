import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session_controller.dart';
import '../../core/brand/pisto_logo.dart';
import '../../core/motion/celebration.dart';
import '../../core/motion/page_transitions.dart';
import '../../core/shortcuts/app_shortcuts.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/pisto_nav_bar.dart';
import '../about/about_screen.dart';
import '../accounts/accounts_screen.dart';
import '../categories/categories_screen.dart';
import '../home/home_screen.dart';
import '../movements/movement_repository.dart';
import '../movements/movements_preset.dart';
import '../movements/movements_screen.dart';
import '../movements/quick_add_sheet.dart';
import '../settings/appearance_screen.dart';
import '../settings/settings_repository.dart';
import '../settings/settings_screen.dart';
import '../statistics/statistics_repository.dart';
import '../statistics/statistics_screen.dart';
import 'finance_repository.dart';
import 'more_screen.dart';
import 'profile_sheet.dart';

enum _Tab { home, movements, statistics, more }

/// Aviso a una pestaña de que sus datos pudieron cambiar. La pantalla se
/// actualiza sin vaciarse ni perder el filtro, el periodo o la posición.
class _RefreshSignal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Tiempo tras el cual una pestaña que no se ha tocado vuelve a consultar sus
/// datos al mostrarse.
const _staleAfter = Duration(minutes: 5);

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.repository,
    required this.auth,
    required this.theme,
    this.movements,
    this.statistics,
    this.settings,
    this.usage,
    this.shortcuts,
    this.clock,
  });
  final FinanceRepository repository;
  final AuthGateway auth;
  final ThemeController theme;
  final MovementRepository? movements;
  final StatisticsRepository? statistics;
  final SettingsRepository? settings;

  /// Recuerda la última cuenta usada; sin él solo dura mientras la app esté abierta.
  final UsageStore? usage;

  /// Accesos directos del icono; por defecto los del sistema.
  final AppShortcuts? shortcuts;

  /// Reloj inyectable para las pruebas (caducidad de las pestañas).
  final DateTime Function()? clock;
  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  List<Workspace> _spaces = [];
  String? _selected, _error, _name;
  bool _loading = true, _signingOut = false;
  bool _slowConnection = false;
  Timer? _connectionNotice;
  late final UsageStore _usage = widget.usage ?? MemoryUsageStore();
  late final AppShortcuts _shortcuts =
      widget.shortcuts ?? const PlatformShortcuts();
  _Tab _tab = _Tab.home;

  /// Las pestañas se construyen al abrirlas por primera vez y después se
  /// mantienen vivas (conservan su posición, filtros y datos al volver).
  final _opened = <_Tab>{_Tab.home};

  /// Pestañas abiertas que no se están viendo y cuyos datos pudieron cambiar:
  /// se refrescan cuando se vuelven a mostrar.
  final _stale = <_Tab>{};
  final _loadedAt = <_Tab, DateTime>{};
  final _signals = {for (final tab in _Tab.values) tab: _RefreshSignal()};

  /// Filtros con los que se abrió Movimientos desde una gráfica; se descartan
  /// al volver a elegir la pestaña a mano.
  MovementsPreset? _preset;

  /// Cambia con cada filtro nuevo para que Movimientos se reconstruya con él.
  int _presetSerial = 0;

  /// Hay una hoja de registro abierta (el botón «+» y el acceso directo del
  /// icono no deben abrir dos).
  bool _adding = false;
  String? _pendingShortcut;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadedAt[_Tab.home] = _now;
    _shortcuts.listen(_onShortcut);
    _load();
    _loadName();
  }

  @override
  void dispose() {
    _connectionNotice?.cancel();
    for (final signal in _signals.values) {
      signal.dispose();
    }
    super.dispose();
  }

  Workspace? get _workspace =>
      _spaces.where((space) => space.id == _selected).firstOrNull;

  /// Muestra «Registrar gasto» en el icono solo a quien puede registrar.
  void _syncShortcuts() => _shortcuts.setAvailable(
    widget.movements != null && (_workspace?.canWrite ?? false),
  );

  void _onShortcut(String type) {
    if (type != AppShortcuts.addExpense || !mounted) return;
    _pendingShortcut = type;
    _runShortcut();
  }

  /// Si la app se abrió desde el acceso directo, el espacio aún puede estar
  /// cargándose: el registro se abre en cuanto haya uno.
  void _runShortcut() {
    final workspace = _workspace;
    if (_pendingShortcut == null || _loading || workspace == null) return;
    _pendingShortcut = null;
    if (widget.movements != null && workspace.canWrite) _newMovement(workspace);
  }

  /// Nombre del perfil para el avatar; si falla se usa el correo.
  Future<void> _loadName() async {
    try {
      final profile = await widget.settings?.profile();
      if (mounted && profile != null && profile.displayName.isNotEmpty) {
        setState(() => _name = profile.displayName);
      }
    } catch (_) {
      /* El avatar usa el correo como respaldo. */
    }
  }

  Future<void> _load() async {
    _connectionNotice?.cancel();
    _connectionNotice = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _slowConnection = true);
    });
    setState(() {
      _slowConnection = false;
      _loading = true;
      _error = null;
    });
    try {
      final spaces = await widget.repository.workspaces();
      if (!mounted) return;
      setState(() {
        _spaces = spaces;
        if (!spaces.any((space) => space.id == _selected)) {
          _selected = spaces.firstOrNull?.id;
        }
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is ApiException ? error.message : 'No pudimos cargar tus espacios. Revisa tu conexión e inténtalo de nuevo.',
        );
      }
    } finally {
      _connectionNotice?.cancel();
      if (mounted) {
        setState(() => _loading = false);
        _syncShortcuts();
        _runShortcut();
      }
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.auth.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No pudimos cerrar sesión. Intenta nuevamente.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  List<_Tab> get _tabs => [
    _Tab.home,
    if (widget.movements != null) _Tab.movements,
    if (widget.statistics != null) _Tab.statistics,
    _Tab.more,
  ];

  NavItem _item(_Tab tab) => switch (tab) {
    _Tab.home => const NavItem(
      label: 'Inicio',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home,
    ),
    _Tab.movements => const NavItem(
      label: 'Movimientos',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
    ),
    _Tab.statistics => const NavItem(
      label: 'Estadísticas',
      icon: Icons.bar_chart_outlined,
      selectedIcon: Icons.bar_chart,
    ),
    _Tab.more => const NavItem(
      label: 'Más',
      icon: Icons.more_horiz,
      selectedIcon: Icons.more_horiz,
    ),
  };

  bool _isOld(_Tab tab) {
    final at = _loadedAt[tab];
    return at != null && _now.difference(at) >= _staleAfter;
  }

  void _refreshTab(_Tab tab) {
    _stale.remove(tab);
    _loadedAt[tab] = _now;
    _signals[tab]!.fire();
  }

  /// Cambia de pestaña. Tocar la pestaña actual la actualiza. Las pestañas ya
  /// vistas conservan su estado y solo se actualizan si pudieron cambiar o si
  /// pasó un rato; Movimientos elegido a mano descarta el filtro de una gráfica.
  void _select(_Tab tab) {
    final dropPreset = tab == _Tab.movements && _preset != null;
    if (tab == _tab && !dropPreset) {
      _refreshTab(tab);
      return;
    }
    final first = _opened.add(tab);
    final refresh =
        !first && !dropPreset && (_stale.contains(tab) || _isOld(tab));
    setState(() {
      _tab = tab;
      if (dropPreset) {
        _preset = null;
        _presetSerial++;
      }
      if (first || dropPreset) {
        _stale.remove(tab);
        _loadedAt[tab] = _now;
      }
    });
    if (refresh) _refreshTab(tab);
  }

  /// Abre Movimientos ya filtrado (por ejemplo, al tocar una categoría).
  void _openPreset(MovementsPreset preset) => setState(() {
    _tab = _Tab.movements;
    _opened.add(_Tab.movements);
    _preset = preset;
    _presetSerial++;
    _stale.remove(_Tab.movements);
    _loadedAt[_Tab.movements] = _now;
  });

  /// Algo pudo cambiar los datos: la pestaña que se ve se actualiza ya y las
  /// demás cuando se vuelvan a mostrar.
  void _dataChanged() {
    if (!mounted) return;
    for (final tab in _opened) {
      if (tab == _tab) {
        _refreshTab(tab);
      } else {
        _stale.add(tab);
      }
    }
  }

  /// Se cambió algo desde la pestaña visible (corregir, anular, restaurar): ella ya
  /// se actualiza sola; las demás (saldos, estadísticas) lo harán al mostrarse.
  void _markOthersStale() {
    for (final tab in _opened) {
      if (tab != _tab) _stale.add(tab);
    }
  }

  /// Otro espacio: las pestañas ya vistas se descartan y se vuelven a abrir
  /// con los datos del nuevo.
  void _resetTabs() {
    _opened
      ..clear()
      ..add(_tab);
    _stale.clear();
    _loadedAt
      ..clear()
      ..[_tab] = _now;
    _preset = null;
    _presetSerial++;
  }

  /// Abre un módulo a pantalla completa. Al volver se refrescan las pestañas
  /// porque pudo cambiar algo (cuentas, categorías, ajustes).
  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(),
          body: SafeArea(child: page),
        ),
      ),
    );
    _dataChanged();
  }

  Future<void> _newMovement(Workspace workspace) async {
    final repository = widget.movements;
    if (repository == null || _adding) return;
    _adding = true;
    var first = false;
    try {
      await showQuickAdd(
        context,
        workspace: workspace,
        finance: widget.repository,
        repository: repository,
        usage: _usage,
        onFirstMovement: () => first = true,
      );
    } finally {
      _adding = false;
    }
    // Se refresca siempre: tras una respuesta incierta el servidor pudo haber
    // guardado el movimiento aunque la hoja se cierre sin confirmación.
    _dataChanged();
    if (first && mounted) {
      showCelebration(
        context,
        title: '¡Tu primer movimiento!',
        message: 'Ya empezaste a llevar tu pisto.',
      );
    }
  }

  void _openProfile() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => ProfileSheet(
      auth: widget.auth,
      settings: widget.settings,
      theme: widget.theme,
      spaces: _spaces,
      selected: _selected,
      onSelected: (value) {
        if (value == _selected) return;
        setState(() {
          _selected = value;
          _resetTabs();
        });
        _syncShortcuts();
      },
      onSignOut: _signOut,
    ),
  );

  Widget _page(_Tab tab, Workspace workspace) {
    final scope = workspace.id;
    return switch (tab) {
      _Tab.home => HomeScreen(
        key: ValueKey('$scope:home'),
        refresh: _signals[_Tab.home],
        workspace: workspace,
        finance: widget.repository,
        statistics: widget.statistics,
        movements: widget.movements,
        usage: _usage,
        greeting: _name?.trim().split(RegExp(r'\s+')).first,
        onOpenMovements: widget.movements == null
            ? null
            : () => _select(_Tab.movements),
        onOpenAccounts: () => _open(
          AccountsScreen(
            key: ValueKey('${workspace.id}:accounts'),
            workspace: workspace,
            repository: widget.repository,
          ),
        ),
        onOpenPreset: widget.movements == null ? null : _openPreset,
      ),
      _Tab.movements => MovementsScreen(
        key: ValueKey('$scope:movements:$_presetSerial'),
        refresh: _signals[_Tab.movements],
        workspace: workspace,
        finance: widget.repository,
        repository: widget.movements!,
        showCreateButton: false,
        preset: _preset,
        onDataChanged: _markOthersStale,
      ),
      _Tab.statistics => StatisticsScreen(
        key: ValueKey('$scope:statistics'),
        refresh: _signals[_Tab.statistics],
        workspace: workspace,
        finance: widget.repository,
        repository: widget.statistics!,
        onOpenMovements: widget.movements == null ? null : _openPreset,
      ),
      _Tab.more => MoreScreen(
        key: ValueKey('$scope:more'),
        entries: [
          MoreEntry(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Cuentas',
            subtitle: 'Saldos, tipos y archivado',
            onTap: () => _open(
              AccountsScreen(
                key: ValueKey('${workspace.id}:accounts'),
                workspace: workspace,
                repository: widget.repository,
              ),
            ),
          ),
          MoreEntry(
            icon: Icons.sell_outlined,
            title: 'Categorías',
            subtitle: 'Ingresos y gastos, colores e iconos',
            onTap: () => _open(
              CategoriesScreen(
                key: ValueKey('${workspace.id}:categories'),
                workspace: workspace,
                repository: widget.repository,
              ),
            ),
          ),
          MoreEntry(
            icon: Icons.settings_outlined,
            title: widget.settings == null ? 'Apariencia' : 'Configuración',
            subtitle: widget.settings == null
                ? 'Tema claro u oscuro'
                : 'Perfil, espacio y apariencia',
            onTap: () => _open(
              widget.settings == null
                  ? AppearanceScreen(theme: widget.theme)
                  : SettingsScreen(
                      key: ValueKey('${workspace.id}:settings'),
                      workspace: workspace,
                      repository: widget.settings!,
                      theme: widget.theme,
                      onWorkspaceSaved: (result) => setState(() {
                        _spaces = _spaces
                            .map(
                              (space) => space.id == workspace.id
                                  ? Workspace(
                                      id: space.id,
                                      name: result.name,
                                      currency: result.currency,
                                      role: space.role,
                                    )
                                  : space,
                            )
                            .toList();
                      }),
                    ),
            ),
          ),
          MoreEntry(
            icon: Icons.info_outline,
            title: 'Acerca de Pisto',
            subtitle: 'Versión, lema y tus datos',
            onTap: () => _open(const AboutScreen()),
          ),
        ],
      ),
    };
  }

  /// Las pestañas ya vistas siguen vivas pero ocultas (sin pintar ni animar).
  Widget _body(Workspace workspace) => TabFade(
    tabKey: _tab,
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (final tab in _tabs)
          if (_opened.contains(tab))
            Offstage(
              key: ValueKey(tab),
              offstage: tab != _tab,
              child: TickerMode(
                enabled: tab == _tab,
                child: _page(tab, workspace),
              ),
            ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final workspace = _workspace;
    final tabs = _tabs;
    final showBar = !_loading && _error == null && workspace != null;
    final showFab = showBar && widget.movements != null && workspace.canWrite;
    return PopScope(
      // Atrás vuelve a Inicio desde cualquier otra pestaña; solo desde Inicio
      // se sale de la app.
      canPop: _tab == _Tab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(_Tab.home);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const PistoLogo(height: 22),
          actions: [
            IconButton(
              tooltip: 'Mi cuenta',
              onPressed: _openProfile,
              icon: CircleAvatar(
                radius: 15,
                child: Text(
                  avatarInitial(_name ?? widget.auth.email ?? workspace?.name),
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: _loading
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 20),
                        Text(
                          _slowConnection
                              ? 'Estamos conectando con el servidor. Puede tardar hasta un minuto y medio.'
                              : 'Cargando tus espacios…',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : _error != null
              ? Center(
                  child: ErrorPanel(message: _error!, retry: _load),
                )
              : workspace == null
              ? const Center(
                  child: Text('No tienes espacios financieros asignados.'),
                )
              : _body(workspace),
        ),
        bottomNavigationBar: showBar
            ? PistoNavBar(
                items: tabs.map(_item).toList(),
                index: tabs.indexOf(_tab),
                gap: showFab,
                onSelected: (index) => _select(tabs[index]),
              )
            : null,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: showFab
            ? FloatingActionButton(
                tooltip: 'Registrar movimiento',
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                onPressed: () => _newMovement(workspace),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.add, size: 28),
              )
            : null,
      ),
    );
  }
}
