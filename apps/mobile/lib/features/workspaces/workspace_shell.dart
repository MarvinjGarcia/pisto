import 'package:flutter/material.dart';

import '../../core/auth/session_controller.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/error_panel.dart';
import '../summary/summary_screen.dart';
import '../accounts/accounts_screen.dart';
import '../categories/categories_screen.dart';
import '../settings/appearance_screen.dart';
import 'finance_repository.dart';
import '../movements/movement_repository.dart';
import '../movements/movements_screen.dart';
import '../statistics/statistics_repository.dart';
import '../statistics/statistics_screen.dart';
import '../settings/settings_repository.dart';
import '../settings/settings_screen.dart';

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.repository,
    required this.auth,
    required this.theme,
    this.movements,
    this.statistics,
    this.settings,
  });
  final FinanceRepository repository;
  final AuthGateway auth;
  final ThemeController theme;
  final MovementRepository? movements;
  final StatisticsRepository? statistics;
  final SettingsRepository? settings;
  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  List<Workspace> _spaces = [];
  String? _selected, _error;
  bool _loading = true, _signingOut = false;
  int _module = 0;
  @override
  void initState() {
    super.initState();
    _load();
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
      if (mounted) setState(() => _error = error.toString());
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

  @override
  Widget build(BuildContext context) {
    final workspace = _spaces
        .where((space) => space.id == _selected)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Money Manager'),
        actions: [
          IconButton(
            tooltip: 'Actualizar espacios',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Mi espacio', style: TextStyle(fontSize: 24)),
              ),
              for (final (index, title, icon) in [
                (0, 'Resumen', Icons.dashboard_outlined),
                (1, 'Cuentas', Icons.account_balance_wallet_outlined),
                (2, 'Categorías', Icons.sell_outlined),
                if (widget.movements != null)
                  (4, 'Movimientos', Icons.swap_horiz),
                (
                  3,
                  widget.settings == null ? 'Apariencia' : 'Configuración',
                  Icons.settings_outlined,
                ),
                if (widget.statistics != null)
                  (5, 'Estadísticas', Icons.bar_chart),
              ])
                ListTile(
                  selected: _module == index,
                  leading: Icon(icon),
                  title: Text(title),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _module = index);
                  },
                ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(_signingOut ? 'Cerrando sesión…' : 'Cerrar sesión'),
                enabled: !_signingOut,
                onTap: () {
                  Navigator.pop(context);
                  _signOut();
                },
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: ErrorPanel(message: _error!, retry: _load),
              )
            : Column(
                children: [
                  if (_spaces.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(_selected),
                        initialValue: _selected,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Espacio financiero',
                        ),
                        items: _spaces
                            .map(
                              (space) => DropdownMenuItem(
                                value: space.id,
                                child: Text(
                                  '${space.name} · ${space.currency}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) => setState(() => _selected = value),
                      ),
                    ),
                  Expanded(
                    child:
                        _module == 3 &&
                            widget.settings != null &&
                            workspace != null
                        ? SettingsScreen(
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
                          )
                        : _module == 3
                        ? AppearanceScreen(theme: widget.theme)
                        : workspace == null
                        ? const Center(
                            child: Text(
                              'No tienes espacios financieros asignados.',
                            ),
                          )
                        : _module == 4 && widget.movements != null
                        ? MovementsScreen(
                            key: ValueKey('${workspace.id}:movements'),
                            workspace: workspace,
                            finance: widget.repository,
                            repository: widget.movements!,
                          )
                        : _module == 5 && widget.statistics != null
                        ? StatisticsScreen(
                            key: ValueKey('${workspace.id}:statistics'),
                            workspace: workspace,
                            finance: widget.repository,
                            repository: widget.statistics!,
                          )
                        : _module == 2
                        ? CategoriesScreen(
                            key: ValueKey('${workspace.id}:categories'),
                            workspace: workspace,
                            repository: widget.repository,
                          )
                        : _module == 1
                        ? AccountsScreen(
                            key: ValueKey('${workspace.id}:accounts'),
                            workspace: workspace,
                            repository: widget.repository,
                          )
                        : SummaryScreen(
                            key: ValueKey('${workspace.id}:$_module'),
                            workspace: workspace,
                            repository: widget.repository,
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}
