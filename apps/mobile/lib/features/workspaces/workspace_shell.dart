import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session_controller.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/pisto_nav_bar.dart';
import '../accounts/accounts_screen.dart';
import '../categories/categories_screen.dart';
import '../movements/movement_repository.dart';
import '../movements/movements_screen.dart';
import '../movements/quick_add_sheet.dart';
import '../settings/appearance_screen.dart';
import '../settings/settings_repository.dart';
import '../settings/settings_screen.dart';
import '../statistics/statistics_repository.dart';
import '../statistics/statistics_screen.dart';
import '../summary/summary_screen.dart';
import 'finance_repository.dart';
import 'more_screen.dart';
import 'profile_sheet.dart';

enum _Tab { home, movements, statistics, more }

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
  });
  final FinanceRepository repository;
  final AuthGateway auth;
  final ThemeController theme;
  final MovementRepository? movements;
  final StatisticsRepository? statistics;
  final SettingsRepository? settings;

  /// Recuerda la última cuenta usada; sin él solo dura mientras la app esté abierta.
  final UsageStore? usage;
  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  List<Workspace> _spaces = [];
  String? _selected, _error, _name;
  bool _loading = true, _signingOut = false;
  late final UsageStore _usage = widget.usage ?? MemoryUsageStore();
  _Tab _tab = _Tab.home;

  /// Cambia cada vez que algo pudo modificar los datos o se vuelve a tocar la
  /// pestaña actual: las pantallas se reconstruyen y consultan datos nuevos.
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _loadName();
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
    setState(() {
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
          () => _error = error is ApiException
              ? error.message
              : 'No pudimos cargar tus espacios. Revisa tu conexión e inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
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

  void _select(_Tab tab) => setState(() {
    // Tocar la pestaña actual la refresca; cambiar de pestaña abre datos nuevos.
    _tab = tab;
    _version++;
  });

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
    if (mounted) setState(() => _version++);
  }

  Future<void> _newMovement(Workspace workspace) async {
    final repository = widget.movements;
    if (repository == null) return;
    await showQuickAdd(
      context,
      workspace: workspace,
      finance: widget.repository,
      repository: repository,
      usage: _usage,
    );
    // Se refresca siempre: tras una respuesta incierta el servidor pudo haber
    // guardado el movimiento aunque la hoja se cierre sin confirmación.
    if (mounted) setState(() => _version++);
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
      onSelected: (value) => setState(() {
        _selected = value;
        _version++;
      }),
      onSignOut: _signOut,
    ),
  );

  Widget _page(Workspace workspace) {
    final scope = '${workspace.id}:$_version';
    return switch (_tab) {
      _Tab.home => SummaryScreen(
        key: ValueKey('$scope:home'),
        workspace: workspace,
        repository: widget.repository,
      ),
      _Tab.movements => MovementsScreen(
        key: ValueKey('$scope:movements'),
        workspace: workspace,
        finance: widget.repository,
        repository: widget.movements!,
        showCreateButton: false,
      ),
      _Tab.statistics => StatisticsScreen(
        key: ValueKey('$scope:statistics'),
        workspace: workspace,
        finance: widget.repository,
        repository: widget.statistics!,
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
        ],
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final workspace = _spaces
        .where((space) => space.id == _selected)
        .firstOrNull;
    final tabs = _tabs;
    final showBar = !_loading && _error == null && workspace != null;
    final showFab =
        showBar && widget.movements != null && workspace.canWrite;
    return PopScope(
      // Atrás vuelve a Inicio desde cualquier otra pestaña; solo desde Inicio
      // se sale de la app.
      canPop: _tab == _Tab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = _Tab.home);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pisto'),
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
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: ErrorPanel(message: _error!, retry: _load),
                )
              : workspace == null
              ? const Center(
                  child: Text('No tienes espacios financieros asignados.'),
                )
              : _page(workspace),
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
