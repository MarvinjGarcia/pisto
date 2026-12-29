import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/api/response_snapshot.dart';
import 'core/auth/session_controller.dart';
import 'core/auth/biometric_lock.dart';
import 'core/auth/biometric_gate.dart';
import 'core/auth/recents_cover.dart';
import 'core/auth/workspace_protection.dart';
import 'core/auth/workspace_protection_gate.dart';
import 'core/format.dart';
import 'core/privacy.dart';
import 'core/shortcuts/app_shortcuts.dart';
import 'core/usage_store.dart';
import 'core/theme/pisto_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/new_password_screen.dart';
import 'features/workspaces/finance_repository.dart';
import 'features/workspaces/space_style.dart';
import 'features/workspaces/workspace_shell.dart';
import 'features/workspaces/workspace_repository.dart';
import 'features/workspaces/workspace_selection.dart';
import 'features/inbox/inbox_repository.dart';
import 'features/movements/movement_repository.dart';
import 'features/statistics/statistics_repository.dart';
import 'features/settings/settings_repository.dart';
import 'features/backups/backup_repository.dart';
import 'features/backups/backup_files.dart';
import 'core/brand/boot_curtain.dart';
import 'core/brand/pisto_loading.dart';
import 'core/motion/space_deck.dart';

class MoneyManagerApp extends StatefulWidget {
  const MoneyManagerApp({
    super.key,
    required this.session,
    required this.repository,
    required this.theme,
    this.movements,
    this.inbox,
    this.statistics,
    this.settings,
    this.usage,
    this.privacy,
    this.shortcuts,
    this.clock,
    this.biometricLock,
    this.recents,
    this.backups,
    this.backupFiles,
    this.workspaces,
    this.workspaceSelection,
    this.workspaceProtection,
    this.snapshot,
  });
  final SessionController session;
  final FinanceRepository repository;
  final ThemeController theme;
  final MovementRepository? movements;

  /// Los avisos del banco «Por confirmar»; sin él no se ofrece.
  final InboxRepository? inbox;
  final StatisticsRepository? statistics;
  final SettingsRepository? settings;
  final UsageStore? usage;

  /// Qué importes se ocultan (preferencias de este dispositivo). Por omisión se
  /// crea uno que guarda en [usage].
  final PrivacyController? privacy;

  /// Accesos directos del icono y reloj de la caducidad de las pestañas; solo
  /// las pruebas necesitan darles otro valor.
  final AppShortcuts? shortcuts;
  final DateTime Function()? clock;
  final BiometricLock? biometricLock;

  /// Lo que se ve de la app en las recientes; sin él no se ofrece taparla.
  final RecentsCover? recents;
  final BackupRepository? backups;
  final BackupFiles? backupFiles;
  final WorkspaceRepository? workspaces;
  final WorkspaceSelection? workspaceSelection;
  final WorkspaceProtection? workspaceProtection;

  /// La copia local de lo último visto; se borra al cerrar sesión.
  final ResponseSnapshot? snapshot;
  @override
  State<MoneyManagerApp> createState() => _MoneyManagerAppState();
}

class _MoneyManagerAppState extends State<MoneyManagerApp> {
  late final PrivacyController _privacy =
      widget.privacy ?? PrivacyController(widget.usage);

  /// Los comparten la app y la pantalla de bloqueo, que va por encima.
  late final _spaceStyles = SpaceStyles(widget.usage ?? MemoryUsageStore());

  @override
  void initState() {
    super.initState();
    _privacy.load();
    widget.session.addListener(_syncBiometricUser);
    _syncBiometricUser();
  }

  /// De quién es la app que se ve. Al iniciar sesión va un paso por detrás de
  /// la sesión: el formulario se desvanece antes de dar paso a la entrada.
  late String? _shown = widget.session.userId;
  bool _leavingLogin = false;

  void _followSession() {
    final user = widget.session.userId;
    if (_shown == null && user != null && !widget.session.recovering) {
      _leavingLogin = true;
    } else {
      _shown = user;
      _leavingLogin = false;
    }
  }

  void _loginLeft() {
    if (!mounted || !_leavingLogin) return;
    // La app se abre como recién lanzada: con su entrada y su cortina.
    PistoBrandIntro.restart();
    BootCurtain.again();
    setState(() {
      _shown = widget.session.userId;
      _leavingLogin = false;
    });
  }

  void _syncBiometricUser() {
    _followSession();
    final lock = widget.biometricLock;
    if (lock != null && lock.user != widget.session.userId) {
      lock.bind(widget.session.userId);
    }
    widget.workspaceProtection?.bind(widget.session.userId);
    widget.snapshot?.bind(widget.session.userId);
  }

  @override
  void dispose() {
    widget.session.removeListener(_syncBiometricUser);
    if (widget.privacy == null) _privacy.dispose();
    _spaceStyles.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.session, widget.theme]),
    builder: (context, _) => MaterialApp(
      key: ValueKey('session:$_shown'),
      debugShowCheckedModeBanner: false,
      title: 'Pisto',
      locale: const Locale(appLocale),
      supportedLocales: const [Locale(appLocale)],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // El tema de color elegido, con la temporada encima si toca.
      theme: pistoTheme(
        Brightness.light,
        palette: widget.theme.paletteFor(Brightness.light),
        inverse: widget.theme.inverseFor(Brightness.light),
        season: widget.theme.season?.id,
      ),
      darkTheme: pistoTheme(
        Brightness.dark,
        palette: widget.theme.paletteFor(Brightness.dark),
        inverse: widget.theme.inverseFor(Brightness.dark),
        season: widget.theme.season?.id,
      ),
      themeMode: widget.theme.mode,
      // Por encima del navegador: llega también a las hojas y los diálogos.
      builder: (context, child) => ColoredBox(
        // El eje compartido desvanece ambas rutas. El fondo del navegador
        // debe seguir el tema para que no asome blanco entre pantallas.
        color: Theme.of(context).scaffoldBackgroundColor,
        child: PrivacyScope(
          controller: _privacy,
          child: _coverRecents(
            widget.biometricLock == null
                ? _protectWorkspaces(SpaceDeckStage(child: child!))
                : BiometricGate(
                    lock: widget.biometricLock!,
                    session: widget.session,
                    child: _protectWorkspaces(SpaceDeckStage(child: child!)),
                  ),
          ),
        ),
      ),
      home: _shown == null
          ? LoginScreen(
              leaving: _leavingLogin,
              onLeft: _loginLeft,
              auth: widget.session.gateway,
              onAuthenticated: () => widget.biometricLock?.bind(
                widget.session.gateway.userId,
                authenticated:
                    WidgetsBinding.instance.lifecycleState == null ||
                    WidgetsBinding.instance.lifecycleState ==
                        AppLifecycleState.resumed,
              ),
            )
          : widget.session.recovering
          ? NewPasswordScreen(
              auth: widget.session.gateway,
              onDone: widget.session.finishRecovery,
            )
          : WorkspaceShell(
              key: ValueKey(_shown),
              repository: widget.repository,
              auth: widget.session.gateway,
              theme: widget.theme,
              movements: widget.movements,
              inbox: widget.inbox,
              statistics: widget.statistics,
              settings: widget.settings,
              backups: widget.backups,
              backupFiles: widget.backupFiles,
              workspaces: widget.workspaces,
              workspaceSelection: widget.workspaceSelection,
              protection: widget.workspaceProtection,
              privacy: _privacy,
              styles: _spaceStyles,
              usage: widget.usage,
              shortcuts: widget.shortcuts,
              clock: widget.clock,
            ),
    ),
  );

  Widget _coverRecents(Widget child) => widget.recents == null
      ? child
      : RecentsScope(controller: widget.recents!, child: child);

  Widget _protectWorkspaces(Widget child) => widget.workspaceProtection == null
      ? child
      : WorkspaceProtectionGate(
          controller: widget.workspaceProtection!,
          session: widget.session,
          spaceIcon: (id, name, size) => ListenableBuilder(
            listenable: _spaceStyles,
            builder: (context, _) =>
                SpaceTile(_spaceStyles.look(id, name), size: size),
          ),
          child: child,
        );
}
