import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/api/server_warmup.dart';
import '../../core/avatar/avatar.dart';
import '../../core/mascot/achievements.dart';
import '../../core/mascot/mascot.dart';
import '../../core/brand/boot_curtain.dart';
import '../../core/api/response_snapshot.dart';
import '../../core/auth/session_controller.dart';
import '../../core/auth/workspace_protection.dart';
import '../../core/privacy.dart';
import '../../core/brand/junta_pisto.dart';
import '../../core/brand/pisto_logo.dart';
import '../../core/brand/pisto_loading.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/celebration.dart';
import '../../core/motion/page_transitions.dart';
import '../../core/shortcuts/app_shortcuts.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/pisto_nav_bar.dart';
import '../../core/widgets/title_bar.dart';
import '../../core/widgets/waking.dart';
import '../about/about_screen.dart';
import '../accounts/account_detail_screen.dart';
import '../accounts/account_form.dart';
import '../accounts/account_style.dart';
import '../accounts/accounts_screen.dart';
import '../categories/categories_screen.dart';
import '../home/home_screen.dart';
import '../home/home_wait.dart';
import '../games/games_screen.dart';
import '../movements/batch/batch_add_sheet.dart';
import '../games/puzzle_screen.dart';
import '../games/waiting_games.dart';
import '../inbox/inbox_repository.dart';
import '../inbox/pending_screen.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_saved.dart';
import '../movements/movements_preset.dart';
import '../movements/movements_screen.dart';
import '../movements/quick_add_sheet.dart';
import '../settings/appearance_screen.dart';
import '../settings/settings_repository.dart';
import '../settings/settings_screen.dart';
import '../backups/backup_repository.dart';
import '../backups/backup_files.dart';
import '../backups/import_backup_screen.dart';
import '../backups/export_backup_screen.dart';
import '../statistics/statistics_repository.dart';
import '../statistics/statistics_screen.dart';
import 'finance_repository.dart';
import 'workspace_repository.dart';
import 'workspace_selection.dart';
import 'workspaces_screen.dart';
import 'more_previews.dart';
import 'more_screen.dart';
import 'profile_sheet.dart';
import '../../core/theme/tokens.g.dart';

enum _Tab { home, movements, statistics, more }

/// Aviso a una pestaña de que sus datos pudieron cambiar. La pantalla se
/// actualiza sin vaciarse ni perder el filtro, el periodo o la posición.
class _RefreshSignal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Lo que se pidió abrir mientras el servidor dormía. [then] lo dice («te llevo a
/// Movimientos»); [tab] o [create] es la opción de la barra que queda encendida.
typedef _Queued = ({String then, VoidCallback run, _Tab? tab, bool create});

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
    this.inbox,
    this.statistics,
    this.settings,
    this.usage,
    this.shortcuts,
    this.clock,
    this.backups,
    this.backupFiles,
    this.workspaces,
    this.workspaceSelection,
    this.protection,
    this.privacy,
    this.warmup,
  });
  final FinanceRepository repository;
  final AuthGateway auth;
  final ThemeController theme;
  final MovementRepository? movements;

  /// Los avisos del banco «Por confirmar»; sin él no se ofrecen.
  final InboxRepository? inbox;
  final StatisticsRepository? statistics;
  final SettingsRepository? settings;
  final BackupRepository? backups;
  final BackupFiles? backupFiles;
  final WorkspaceRepository? workspaces;
  final WorkspaceSelection? workspaceSelection;
  final WorkspaceProtection? protection;
  final PrivacyController? privacy;

  /// Recuerda la última cuenta usada; sin él solo dura mientras la app esté abierta.
  final UsageStore? usage;

  /// Accesos directos del icono; por defecto los del sistema.
  final AppShortcuts? shortcuts;

  /// Reloj inyectable para las pruebas (caducidad de las pestañas).
  final DateTime Function()? clock;

  /// Si el servidor ya contestó; por omisión, el de la app.
  final ServerWarmup? warmup;
  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  /// El logo del encabezado de Inicio, adonde viaja el de la cortina.
  final _homeLogoKey = GlobalKey(debugLabel: 'home-logo');
  bool _curtainChecked = false, _curtain = false;

  List<Workspace> _spaces = [];
  String? _selected, _error, _name;
  late final WorkspaceSelection _selection =
      widget.workspaceSelection ?? MemoryWorkspaceSelection();
  bool _loading = true, _signingOut = false;
  bool _switching = false;
  bool _slowConnection = false;
  Timer? _connectionNotice;
  late final UsageStore _usage = widget.usage ?? MemoryUsageStore();
  late final AppShortcuts _shortcuts =
      widget.shortcuts ?? const PlatformShortcuts();
  _Tab _tab = _Tab.home;

  /// Pestañas cuyo contenido está desplazado (la barra muestra su línea fina).
  final Set<_Tab> _scrolled = {};

  /// Se bajó por la lista: la barra de abajo se encoge para dejar leer. [_drift]
  /// es lo recorrido desde el último cambio de sentido.
  bool _compactBar = false;
  double _drift = 0;

  /// El color de la cuenta que va delante en la billetera: lo toma la barra.
  Color? _frontAccount;

  /// La cuenta de delante en la billetera: con ella empieza «Registrar» ahí.
  String? _frontId;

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

  /// La cuenta con que se abre Estadísticas desde el detalle de una cuenta; el
  /// contador la vuelve a montar con ese filtro.
  String? _statsAccount;
  int _statsSerial = 0;

  /// Hay una hoja de registro abierta (el botón «+» y el acceso directo del
  /// icono no deben abrir dos).
  bool _adding = false;
  String? _pendingShortcut;

  /// Lo que la persona pidió abrir mientras el servidor dormía: se hace en
  /// cuanto conteste. Solo lo último pedido.
  _Queued? _queued;

  /// «Junta pisto» abierto desde la espera: lo pendiente aguarda a que salga
  /// del juego, para no abrir nada encima de la partida.
  bool _playing = false;

  late final ServerWarmup _warmup = widget.warmup ?? ServerWarmup.instance;

  /// Lo que cuenta la tarjeta de espera de Inicio; la barra lo mira para no
  /// repetirlo.
  late final HomeWait _wait = HomeWait(_warmup);
  bool _waitOnScreen = false;
  WaitStage _waitStage = WaitStage.none;

  /// El servidor durmió desde la última vez que contestó.
  bool _slept = false;

  /// Abierta con lo último guardado y el servidor aún sin contestar: Inicio se
  /// ve, pero no se abren otros módulos ni se registra (todo esperaría).
  bool get _asleep => _warmup.sleeping;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    AvatarStore.instance.load();
    MascotStore.instance.load();
    _loadedAt[_Tab.home] = _now;
    _shortcuts.listen(_onShortcut);
    widget.protection?.addListener(_protectionChanged);
    widget.protection?.onSelect = _switchSpace;
    widget.protection?.canSelect = _canChooseSpace;
    _warmup.addListener(_serverChanged);
    _wait.addListener(_waitChanged);
    // Puede que ya durmiera antes de entrar (el bloqueo, el login).
    _waitOnScreen = _wait.onScreen;
    _waitStage = _wait.stage;
    _load();
    _loadName();
  }

  VoidCallback? _curtainListener;
  bool _seasonGreetQueued = false;

  /// Al llegar una temporada (la del calendario), la mascota la anuncia una vez
  /// al año, cuando ya se fue la cortina del arranque.
  void _greetSeasonLater() {
    if (!mounted) return;
    if (!BootCurtain.holding.value) {
      _greetSeason();
      return;
    }
    void listener() {
      if (BootCurtain.holding.value) return;
      BootCurtain.holding.removeListener(listener);
      _curtainListener = null;
      _greetSeason();
    }

    _curtainListener = listener;
    BootCurtain.holding.addListener(listener);
  }

  Future<void> _greetSeason() async {
    final theme = widget.theme;
    final season = theme.seasonFollowsCalendar ? theme.seasonToday : null;
    if (season == null || !mounted) return;
    final key = 'season-${season.id}-${_now.year}';
    if (!await Achievements.instance.claim(key) || !mounted) return;
    showCelebration(
      context,
      title: '¡Llegó ${season.name}!',
      message: 'Pisto se viste de temporada. Puedes quitarla en Apariencia.',
      pose: MascotPose.hello,
    );
  }

  /// Una semana registrando todos los días: se celebra una vez por racha.
  Future<void> _celebrateStreak() async {
    final now = _now;
    final streak = await Achievements.instance.recordDay(now);
    if (streak < Achievements.streakGoal) return;
    final start = DateTime(now.year, now.month, now.day - (streak - 1));
    final key = 'streak-${Achievements.dayKey(start)}';
    if (!await Achievements.instance.claim(key) || !mounted) return;
    showCelebration(
      context,
      title: '¡Una semana seguida!',
      message: 'Registraste tus movimientos $streak días seguidos.',
      pose: MascotPose.wink,
    );
  }

  @override
  void dispose() {
    if (_curtainListener case final listener?) {
      BootCurtain.holding.removeListener(listener);
    }
    _connectionNotice?.cancel();
    _warmup.removeListener(_serverChanged);
    _wait.dispose();
    widget.protection?.removeListener(_protectionChanged);
    if (widget.protection?.onSelect == _switchSpace) {
      widget.protection?.onSelect = null;
      widget.protection?.canSelect = null;
    }
    for (final signal in _signals.values) {
      signal.dispose();
    }
    super.dispose();
  }

  Workspace? get _workspace =>
      _spaces.where((space) => space.id == _selected).firstOrNull;

  bool get _canAccess =>
      _selected != null && (widget.protection?.allows(_selected!) ?? true);

  void _protectionChanged() {
    if (!mounted) return;
    setState(() {});
    _syncShortcuts();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _runShortcut();
    });
  }

  Future<void> _loadPrivacy(String workspace) async {
    final user = widget.auth.userId;
    if (user != null) await widget.privacy?.useWorkspace(user, workspace);
  }

  bool _canChooseSpace() => mounted && !Navigator.of(context).canPop();

  Future<void> _switchSpace(String workspace, {bool home = false}) async {
    if (_switching || !_spaces.any((s) => s.id == workspace)) return;
    if (!_canChooseSpace()) return;
    if (workspace == _selected && _canAccess) return;
    _switching = true;
    setState(() => _loading = true);
    widget.protection?.coverTransition(true);
    try {
      if (widget.protection != null &&
          !await widget.protection!.enter(workspace)) {
        if (mounted && widget.protection!.message != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(widget.protection!.message!)));
        }
        return;
      }
      if (!mounted) return;
      await _loadPrivacy(workspace);
      if (!mounted) return;
      setState(() {
        _selected = workspace;
        if (home) _tab = _Tab.home;
        _resetTabs();
      });
      final user = widget.auth.userId;
      if (user != null) await _selection.save(user, workspace);
    } finally {
      _switching = false;
      widget.protection?.coverTransition(false);
      if (mounted) {
        setState(() => _loading = false);
        _syncShortcuts();
        _runShortcut();
        _announceJunta();
      }
    }
  }

  void _serverChanged() {
    if (!mounted) return;
    setState(() {});
    if (_asleep) {
      _slept = true;
      return;
    }
    if (_slept && _warmup.awake) {
      _slept = false;
      // Se volvió después de un rato largo: lo que se ve se pone al día. Y si ni
      // los espacios habían cargado, se vuelve a intentar.
      if (_error != null && !_loading) {
        _load();
      } else if (_isOld(_tab)) {
        _refreshTab(_tab);
      }
    }
    if (_playing) return;
    final next = _queued;
    _queued = null;
    next?.run();
    _runShortcut();
  }

  /// La barra lo cuenta donde no se ve la tarjeta: también que ya tarda de más.
  void _waitChanged() {
    if (!mounted) return;
    if (_waitOnScreen == _wait.onScreen && _waitStage == _wait.stage) return;
    setState(() {
      _waitOnScreen = _wait.onScreen;
      _waitStage = _wait.stage;
    });
  }

  /// Los juegos mientras el servidor despierta. Al volver se hace lo que quedó
  /// pendiente, si el servidor ya contestó.
  Future<void> _playWhileWaiting() async {
    if (_playing || !mounted) return;
    _playing = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PistoPage(child: GamesScreen(warmup: _warmup)),
        ),
      );
    } finally {
      _playing = false;
    }
    _serverChanged();
  }

  /// Hace [action] ya o, si el servidor duerme, lo deja para cuando conteste.
  /// [then] lo dice en la tarjeta de espera («te llevo a Movimientos») y la
  /// opción de la barra ([tab] o [create]) queda encendida.
  void _whenAwake(
    String then,
    VoidCallback action, {
    _Tab? tab,
    bool create = false,
  }) {
    if (!_asleep) {
      action();
      return;
    }
    setState(() {
      _queued = (then: then, run: action, tab: tab, create: create);
      _pendingShortcut = null;
    });
  }

  /// Lo que se abrirá al despertar, también si se pidió desde el icono de la app.
  String? get _queuedText =>
      _queued?.then ?? (_pendingShortcut == null ? null : _createText);
  static const _createText = 'abro el registro';

  void _dropQueued() => setState(() {
    _queued = null;
    _pendingShortcut = null;
  });

  /// Ir a [tab] desde la barra o desde Inicio; si el servidor duerme, espera.
  /// Tocar otra vez lo que se pidió, o donde ya se está, deja de esperarlo.
  void _go(_Tab tab) {
    if (_asleep &&
        _queuedText != null &&
        (tab == _tab || tab == _queued?.tab)) {
      _dropQueued();
    } else if (tab == _Tab.home) {
      _select(tab);
    } else if (!_asleep || tab != _tab) {
      _whenAwake(
        'te llevo a ${_item(tab).label}',
        () => _select(tab),
        tab: tab,
      );
    }
  }

  void _create(Workspace workspace) {
    if (_asleep && _createQueued) {
      _dropQueued();
      return;
    }
    // En la billetera, con la cuenta que se tiene delante; en otra pestaña, con la
    // última que se usó.
    final account = _tab == _Tab.home ? _frontId : null;
    _whenAwake(
      _createText,
      () => _newMovement(workspace, account: account),
      create: true,
    );
  }

  bool get _createQueued =>
      _queued?.create ?? (_pendingShortcut != null && _asleep);

  /// Si se jugó «Junta pisto» en la espera, dice lo juntado al entrar.
  void _announceJunta() {
    final currency = _workspace?.currency;
    if (currency != null) unawaited(JuntaPistoModel.rememberCurrency(currency));
    // Un rompecabezas a medias en la espera: queda guardado para seguir.
    final unfinished = WaitingGames.takeUnfinished();
    final result = JuntaPistoModel.takeResult();
    if (unfinished == null && result == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      if (unfinished != null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Tu partida de ${unfinished.title} quedó guardada.'),
            action: SnackBarAction(
              label: 'Seguir',
              onPressed: () => _open(PuzzleScreen(game: unfinished)),
            ),
          ),
        );
      } else if (result != null) {
        messenger.showSnackBar(
          SnackBar(content: Text(JuntaPistoModel.describe(result))),
        );
      }
    });
  }

  /// Muestra «Registrar gasto» en el icono solo a quien puede registrar.
  void _syncShortcuts() => _shortcuts.setAvailable(
    _canAccess && widget.movements != null && (_workspace?.canWrite ?? false),
  );

  void _onShortcut(String type) {
    if (type != AppShortcuts.addExpense || !mounted) return;
    setState(() {
      _pendingShortcut = type;
      _queued = null;
    });
    _runShortcut();
  }

  /// Si la app se abrió desde el acceso directo, el espacio aún puede estar
  /// cargándose: el registro se abre en cuanto haya uno.
  void _runShortcut() {
    final workspace = _workspace;
    if (_pendingShortcut == null ||
        _loading ||
        _asleep ||
        _playing ||
        !_canAccess ||
        workspace == null) {
      return;
    }
    _pendingShortcut = null;
    if (widget.movements != null && workspace.canWrite) {
      _newMovement(workspace);
    } else if (!workspace.canWrite) {
      // El mosaico de Ajustes rápidos y el widget no saben quién es quién (el
      // acceso del icono sí se oculta): en vez de abrir la app sin más, se avisa.
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            'Este espacio es de solo lectura: no puedes registrar movimientos.',
          ),
        ),
      );
    }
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

  /// Elige el espacio entre [spaces] (el recordado o el primero) y prepara su
  /// privacidad y su protección.
  Future<void> _apply(List<Workspace> spaces, {String? preferred}) async {
    final remembered = _selected == null && widget.auth.userId != null
        ? await _selection.read(widget.auth.userId!)
        : null;
    if (!mounted) return;
    await widget.protection?.load({
      for (final space in spaces) space.id: space.name,
    });
    if (!mounted) return;
    setState(() {
      _spaces = spaces;
      if (!spaces.any((space) => space.id == _selected)) {
        _selected =
            spaces.where((space) => space.id == remembered).firstOrNull?.id ??
            spaces.firstOrNull?.id;
        if (_selected != null) widget.protection?.restore(_selected!);
      }
    });
    if (_selected != null) await _loadPrivacy(_selected!);
    if (!mounted) return;
    if (preferred != null && preferred != _selected) {
      await _switchSpace(preferred, home: true);
    }
    if (widget.auth.userId != null && _selected != null) {
      await _selection.save(widget.auth.userId!, _selected!);
    }
  }

  Future<void> _load({String? preferred}) async {
    _connectionNotice?.cancel();
    // Al abrir: si hay copia de lo último visto, se entra con ella y el servidor
    // se consulta detrás, sin pantalla de espera. Solo la primera vez.
    final cached = _spaces.isEmpty && preferred == null
        ? await fromSnapshot(widget.repository.workspaces)
        : null;
    if (!mounted) return;
    final fromCopy = cached != null && cached.isNotEmpty;
    if (fromCopy) {
      try {
        await _apply(cached);
      } catch (_) {
        /* La copia no sirvió: se espera al servidor. */
      }
      if (!mounted) return;
      setState(() => _loading = false);
      _syncShortcuts();
      _runShortcut();
      _announceJunta();
    } else {
      _connectionNotice = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _slowConnection = true);
      });
      setState(() {
        _slowConnection = false;
        _loading = true;
        _error = null;
      });
    }
    try {
      final spaces = await widget.repository.workspaces();
      if (!mounted) return;
      await _apply(spaces, preferred: preferred);
    } catch (error) {
      // Con la copia en pantalla no se tapa nada: el inicio avisa que es lo
      // último guardado.
      if (mounted && !fromCopy) {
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
        _announceJunta();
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
    _Tab.home => const NavItem(label: 'Billetera', glyph: NavGlyph.wallet),
    _Tab.movements => const NavItem(
      label: 'Movimientos',
      glyph: NavGlyph.movements,
    ),
    _Tab.statistics => const NavItem(
      label: 'Estadísticas',
      glyph: NavGlyph.statistics,
    ),
    _Tab.more => const NavItem(label: 'Más', glyph: NavGlyph.more),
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
      _expandBar();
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
    _expandBar();
    _opened.add(_Tab.movements);
    _preset = preset;
    _presetSerial++;
    _stale.remove(_Tab.movements);
    _loadedAt[_Tab.movements] = _now;
  });

  /// Abre Estadísticas mirando solo una cuenta (desde su detalle).
  void _openStatistics(String accountId) => setState(() {
    _tab = _Tab.statistics;
    _expandBar();
    _opened.add(_Tab.statistics);
    _statsAccount = accountId;
    _statsSerial++;
    _stale.remove(_Tab.statistics);
    _loadedAt[_Tab.statistics] = _now;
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
    _statsAccount = null;
    _statsSerial++;
    _frontAccount = null;
    _frontId = null;
    _expandBar();
  }

  /// La barra vuelve a su tamaño: se ve otra pantalla, o se sube por la lista.
  void _expandBar() {
    _compactBar = false;
    _drift = 0;
  }

  /// Abre un módulo a pantalla completa. Al volver se refrescan las pestañas
  /// porque pudo cambiar algo (cuentas, categorías, ajustes).
  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => PistoPage(child: page)));
    _dataChanged();
  }

  Future<void> _importBackup(Workspace workspace) async {
    final backups = widget.backups;
    if (backups == null || !workspace.canWrite) return;
    final imported = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => PistoPage(
          child: ImportBackupScreen(
            workspace: workspace,
            repository: backups,
            files: widget.backupFiles ?? DeviceBackupFiles(),
          ),
        ),
      ),
    );
    if (!mounted) return;
    // Refresh even when an uncertain confirmation was closed without a result.
    await _load(preferred: imported);
    if (mounted && imported != null && _error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Respaldo importado. Ya puedes usar su espacio.'),
        ),
      );
    }
  }

  Future<void> _manageSpaces({bool create = false}) async {
    final repository = widget.workspaces;
    if (repository == null) return;
    final selected = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => WorkspacesScreen(
          finance: widget.repository,
          repository: repository,
          active: _selected,
          protection: widget.protection,
          createInitially: create,
        ),
      ),
    );
    if (mounted) await _load(preferred: selected);
  }

  Future<void> _chooseSpace() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Cambiar espacio',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Cada espacio mantiene sus cuentas y movimientos por separado.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            for (final space in _spaces)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
                  ),
                  // El espacio activo lleva el fondo tonal del tema; el resto,
                  // filas planas.
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    child: Icon(
                      widget.protection?.isProtected(space.id) == true
                          ? LucideIcons.lock
                          : LucideIcons.layers,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  title: Text(space.name),
                  subtitle: Text(
                    '${space.currency} · ${workspaceRole(space.role)}',
                  ),
                  trailing: space.id == _selected
                      ? const Icon(LucideIcons.circleCheckBig)
                      : null,
                  selected: space.id == _selected,
                  onTap: () => Navigator.pop(context, space.id),
                ),
              ),
            if (widget.workspaces != null) ...[
              const Divider(),
              ListTile(
                leading: const Icon(LucideIcons.plus),
                title: const Text('Crear espacio'),
                onTap: () => Navigator.pop(context, 'create'),
              ),
              ListTile(
                leading: const Icon(LucideIcons.layers),
                title: const Text('Gestionar espacios'),
                onTap: () => Navigator.pop(context, 'manage'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    if (selected == 'create' || selected == 'manage') {
      await _manageSpaces(create: selected == 'create');
      return;
    }
    await _switchSpace(selected);
  }

  Future<void> _newMovement(
    Workspace workspace, {
    String? account,
    String? kind,
    String? destination,
  }) async {
    final repository = widget.movements;
    if (repository == null || _adding || !_canAccess) return;
    _adding = true;
    setState(() {}); // el «+» se vuelve «×» mientras la hoja está abierta
    var first = false;
    var batch = false;
    String? saved;
    try {
      await showQuickAdd(
        context,
        workspace: workspace,
        finance: widget.repository,
        repository: repository,
        usage: _usage,
        account: account,
        kind: kind,
        destination: destination,
        onFirstMovement: () => first = true,
        onSaved: (summary) => saved = summary,
        onBatch: () => batch = true,
      );
    } finally {
      _adding = false;
      if (mounted) setState(() {});
    }
    // «Varios» en la hoja: se cerró para anotar muchos de una vez.
    if (batch && mounted) {
      await _newBatch(workspace);
      return;
    }
    // Se refresca siempre: tras una respuesta incierta el servidor pudo haber
    // guardado el movimiento aunque la hoja se cierre sin confirmación.
    _dataChanged();
    if (saved != null) _celebrateStreak();
    if (saved != null && !first && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(movementSavedSnackBar(saved!));
    }
    if (first && mounted) {
      showCelebration(
        context,
        title: '¡Tu primer movimiento!',
        message: 'Ya empezaste a llevar tu pisto.',
      );
    }
  }

  Future<void> _newAccount(Workspace workspace) async {
    final saved = await showAccountEditor(
      context,
      workspace: workspace,
      repository: widget.repository,
    );
    // Siempre: tras una respuesta incierta el servidor pudo guardarla.
    _dataChanged();
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Cuenta guardada.')));
    }
  }

  /// «Anotar varios»: muchos movimientos de una vez, escritos como lista.
  Future<void> _newBatch(Workspace workspace) async {
    final repository = widget.movements;
    if (repository == null || _adding || !_canAccess) return;
    _adding = true;
    setState(() {});
    var count = 0;
    try {
      count = await showBatchAdd(
        context,
        workspace: workspace,
        finance: widget.repository,
        repository: repository,
        usage: _usage,
      );
    } finally {
      _adding = false;
      if (mounted) setState(() {});
    }
    // Se refresca siempre: pudo guardarse una parte antes de cerrar.
    _dataChanged();
    if (count == 0 || !mounted) return;
    _celebrateStreak();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        movementSavedSnackBar(
          count == 1 ? '1 movimiento guardado' : '$count movimientos guardados',
        ),
      );
  }

  /// Los avisos del banco que esperan confirmación.
  Future<void> _openPending(Workspace workspace) => _open(
    PendingScreen(
      key: ValueKey('${workspace.id}:pending'),
      workspace: workspace,
      finance: widget.repository,
      inbox: widget.inbox!,
      movements: widget.movements,
    ),
  );

  Future<void> _openProfile() async {
    final changeSpace = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ProfileSheet(
        auth: widget.auth,
        settings: widget.settings,
        theme: widget.theme,
        workspace: _workspace,
        protected:
            _selected != null &&
            (widget.protection?.isProtected(_selected!) ?? false),
        onChangeSpace: _spaces.isEmpty && widget.workspaces == null
            ? null
            : () => Navigator.pop(sheetContext, true),
        onSignOut: _signOut,
      ),
    );
    if (mounted && changeSpace == true) await _chooseSpace();
  }

  Widget _page(_Tab tab, Workspace workspace) {
    final scope = workspace.id;
    return switch (tab) {
      _Tab.home => HomeScreen(
        key: ValueKey('$scope:home'),
        refresh: _signals[_Tab.home],
        banner: widget.inbox == null || !workspace.canWrite
            ? null
            : PendingBanner(
                key: ValueKey('$scope:pending'),
                load: () => widget.inbox!.pending(workspace.id),
                refresh: _signals[_Tab.home],
                onTap: () => _whenAwake(
                  'te llevo a Por confirmar',
                  () => _openPending(workspace),
                ),
              ),
        wait: _wait,
        onPlay: _playWhileWaiting,
        queued: _queuedText,
        onDropQueued: _dropQueued,
        workspace: workspace,
        finance: widget.repository,
        statistics: widget.statistics,
        movements: widget.movements,
        onOpenMovements: widget.movements == null
            ? null
            : () => _go(_Tab.movements),
        onOpenStatistics: widget.statistics == null
            ? null
            : () => _go(_Tab.statistics),
        usage: _usage,
        onDataChanged: _markOthersStale,
        onOpenAccountMovements: widget.movements == null
            ? null
            : (account) => _whenAwake(
                'te llevo a los movimientos de ${account.name}',
                () => _openPreset(MovementsPreset(accountId: account.id)),
              ),
        onTransfer: widget.movements == null
            ? null
            : (from, to) => _whenAwake(
                to == null ? 'abro la transferencia' : 'abro el pago',
                () => _newMovement(
                  workspace,
                  account: from.id,
                  kind: 'transfer',
                  destination: to?.id,
                ),
              ),
        onNewAccount: () =>
            _whenAwake('abro la cuenta nueva', () => _newAccount(workspace)),
        onFrontAccount: (account) {
          _frontId = account.id;
          final color = accountDisplayColor(account.kind, account.color);
          if (color != _frontAccount) setState(() => _frontAccount = color);
        },
        onOpenAccount: (account) => _whenAwake(
          'te llevo a ${account.name}',
          () => _open(
            AccountDetailScreen(
              key: ValueKey('${workspace.id}:account:${account.id}'),
              workspace: workspace,
              finance: widget.repository,
              account: account,
              movements: widget.movements,
              onRegister: widget.movements == null
                  ? null
                  : (account) => _newMovement(workspace, account: account.id),
              onTransfer: widget.movements == null
                  ? null
                  : (account) => _newMovement(
                      workspace,
                      account: account.id,
                      kind: 'transfer',
                    ),
              onOpenMovements: widget.movements == null
                  ? null
                  : (account) {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      _openPreset(MovementsPreset(accountId: account.id));
                    },
              onAnalyze: widget.statistics == null
                  ? null
                  : (account) {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      _openStatistics(account.id);
                    },
            ),
          ),
        ),
        onOpenAccounts: () => _whenAwake(
          'te llevo a Cuentas',
          () => _open(
            AccountsScreen(
              key: ValueKey('${workspace.id}:accounts'),
              workspace: workspace,
              repository: widget.repository,
              movements: widget.movements,
            ),
          ),
        ),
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
        usage: widget.usage,
      ),
      _Tab.statistics => StatisticsScreen(
        key: ValueKey('$scope:statistics:$_statsSerial'),
        initialAccount: _statsAccount,
        refresh: _signals[_Tab.statistics],
        workspace: workspace,
        finance: widget.repository,
        repository: widget.statistics!,
        movements: widget.movements,
        onOpenMovements: widget.movements == null ? null : _openPreset,
      ),
      _Tab.more => MoreScreen(
        key: ValueKey('$scope:more'),
        profile: MoreProfile(
          name: _name ?? widget.auth.email ?? 'Mi cuenta',
          detail: 'Espacio ${workspace.name}',
          initial: avatarInitial(_name ?? widget.auth.email ?? workspace.name),
          onTap: _openProfile,
        ),
        entries: [
          // Lo que se toca más, primero; luego dónde viven los datos; al final la
          // app misma.
          MoreEntry(
            group: 'Tu dinero',
            icon: LucideIcons.wallet,
            title: 'Cuentas',
            subtitle: 'Saldos, tipos y archivado',
            preview: AccountsPreview(
              load: () => widget.repository.accounts(workspace.id),
              currency: workspace.currency,
              refresh: _signals[_Tab.more],
            ),
            onTap: () => _open(
              AccountsScreen(
                key: ValueKey('${workspace.id}:accounts'),
                workspace: workspace,
                repository: widget.repository,
                movements: widget.movements,
              ),
            ),
          ),
          MoreEntry(
            group: 'Tu dinero',
            icon: LucideIcons.tag,
            title: 'Categorías',
            subtitle: 'Ingresos y gastos, colores e iconos',
            preview: CategoriesPreview(
              load: () => widget.repository.categories(workspace.id),
              refresh: _signals[_Tab.more],
            ),
            onTap: () => _open(
              CategoriesScreen(
                key: ValueKey('${workspace.id}:categories'),
                workspace: workspace,
                repository: widget.repository,
              ),
            ),
          ),
          if (widget.inbox != null && workspace.canWrite)
            MoreEntry(
              tile: MoreTile.inbox,
              icon: LucideIcons.mailCheck,
              title: 'Por confirmar',
              subtitle: 'Avisos del banco por correo',
              onTap: () => _openPending(workspace),
            ),
          if (widget.workspaces != null)
            MoreEntry(
              group: 'Espacios y respaldos',
              tile: MoreTile.spaces,
              icon: LucideIcons.users,
              title: 'Espacios',
              subtitle: workspace.name,
              onTap: _manageSpaces,
            ),
          if (widget.backups != null) ...[
            MoreEntry(
              group: 'Espacios y respaldos',
              icon: LucideIcons.upload,
              title: 'Exportar respaldo',
              subtitle: 'Guardar un archivo .pisto.json de este espacio',
              onTap: () => _open(
                ExportBackupScreen(
                  workspace: workspace,
                  repository: widget.backups!,
                  files: widget.backupFiles ?? DeviceBackupFiles(),
                ),
              ),
            ),
            if (workspace.canWrite)
              MoreEntry(
                group: 'Espacios y respaldos',
                icon: LucideIcons.download,
                title: 'Importar respaldo',
                subtitle: 'Restaurar .pisto.json o traer un .mmbackup',
                onTap: () => _importBackup(workspace),
              ),
          ],
          MoreEntry(
            group: 'La app',
            icon: LucideIcons.settings,
            title: widget.settings == null ? 'Apariencia' : 'Configuración',
            subtitle: widget.settings == null
                ? 'Tema claro u oscuro'
                : 'Perfil, apariencia, seguridad y privacidad',
            onTap: () => _open(
              widget.settings == null
                  ? AppearanceScreen(theme: widget.theme)
                  : _settingsScreen(workspace, SettingsFocus.appearance),
            ),
          ),
          if (widget.settings != null)
            MoreEntry(
              tile: MoreTile.security,
              icon: LucideIcons.fingerprint,
              title: 'Seguridad',
              subtitle: 'Huella y privacidad',
              onTap: () =>
                  _open(_settingsScreen(workspace, SettingsFocus.security)),
            ),
          MoreEntry(
            group: 'La app',
            icon: LucideIcons.puzzle,
            title: 'Juegos',
            subtitle: 'La partida del día, tu racha y Junta pisto',
            onTap: () => _open(const GamesScreen()),
          ),
          MoreEntry(
            group: 'La app',
            icon: LucideIcons.info,
            title: 'Acerca de Pisto',
            subtitle: 'Versión, lema y tus datos',
            onTap: () => _open(const AboutScreen()),
          ),
        ],
        onSignOut: _signOut,
      ),
    };
  }

  Widget _settingsScreen(Workspace workspace, [SettingsFocus? focus]) =>
      SettingsScreen(
        key: ValueKey('${workspace.id}:settings:${focus?.name}'),
        focus: focus,
        workspace: workspace,
        repository: widget.settings!,
        theme: widget.theme,
        // El espacio se edita en Espacios; al volver, la
        // configuración muestra cómo quedó el actual.
        onManageSpaces: widget.workspaces == null
            ? null
            : () async {
                await _manageSpaces();
                return _workspace;
              },
      );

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
                // Fuera de Inicio el nombre del módulo va en la barra superior.
                child: tab == _Tab.home
                    ? _page(tab, workspace)
                    : ScreenTitleHost(child: _page(tab, workspace)),
              ),
            ),
      ],
    ),
  );

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final scrolled = scrolledPast(notification, 4);
    if (scrolled != _scrolled.contains(_tab)) {
      setState(() => scrolled ? _scrolled.add(_tab) : _scrolled.remove(_tab));
    }
    if (notification is ScrollUpdateNotification) {
      _followScroll(notification.scrollDelta ?? 0, notification.metrics.pixels);
    }
    return false;
  }

  /// Al bajar, la barra se encoge; al subir (o arriba del todo) vuelve. Un
  /// temblor del dedo no la mueve, y con las animaciones reducidas se queda igual.
  void _followScroll(double delta, double position) {
    if (delta == 0 || reduceMotion(context)) return;
    _drift = delta.sign == _drift.sign ? _drift + delta : delta;
    if (_drift.abs() < 12) return;
    final compact = _drift > 0 && position > 36;
    if (compact != _compactBar) setState(() => _compactBar = compact);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || (_error == null && _workspace != null && !_canAccess)) {
      // Si se vuelve a cargar a mitad de la cortina, no se repite al volver.
      if (_curtainChecked) _curtain = false;
      return Scaffold(
        body: PistoLoadingView(slow: _slowConnection, game: WaitingGames.game),
      );
    }
    final workspace = _workspace;
    final tabs = _tabs;
    final showBar = !_loading && _error == null && workspace != null;
    // Con el espacio ya en pantalla (no durante la espera), la temporada se
    // anuncia; si la cortina del arranque está encima, espera a que se abra.
    if (showBar && !_seasonGreetQueued) {
      _seasonGreetQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _greetSeasonLater());
    }
    final showFab = showBar && widget.movements != null && workspace.canWrite;
    if (!_curtainChecked) {
      _curtainChecked = true;
      _curtain = BootCurtain.claim(context);
    }
    // Siempre un Stack, con o sin cortina: al quitarla, Inicio no se reconstruye.
    return Stack(
      children: [
        _shell(context, workspace, tabs, showBar, showFab),
        if (_curtain)
          Positioned.fill(
            child: BootCurtain(
              logoTarget: _homeLogoKey,
              onDone: () => setState(() => _curtain = false),
            ),
          ),
      ],
    );
  }

  /// Lo que dice la píldora sobre la barra: solo donde no se ve la tarjeta de
  /// espera (otra pestaña, o Inicio ya bajado).
  String? get _barNote {
    if (_tab == _Tab.home && _waitOnScreen) return null;
    final offline = _warmup.offline;
    if (_queuedText case final then?) {
      return WakingText.queued(then, offline: offline);
    }
    if (offline) return WakingText.offline;
    return _warmup.late ? WakingText.late : WakingText.asleep;
  }

  bool _protected(Workspace? workspace) =>
      workspace != null && widget.protection?.isProtected(workspace.id) == true;

  Widget _shell(
    BuildContext context,
    Workspace? workspace,
    List<_Tab> tabs,
    bool showBar,
    bool showFab,
  ) {
    return PopScope(
      // Atrás vuelve a Inicio desde cualquier otra pestaña; solo desde Inicio
      // se sale de la app.
      canPop: _tab == _Tab.home,
      onPopInvokedWithResult: (didPop, _) {
        // Desde Inicio, Atrás también cierra el mazo abierto (lo hace él).
        if (!didPop && _tab != _Tab.home) _select(_Tab.home);
      },
      child: Scaffold(
        // El contenido pasa por detrás de la barra, que flota de verdad.
        extendBody: true,
        appBar: AppBar(
          toolbarHeight:
              72 +
              (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(0, 36),
          titleSpacing: 20,
          title: _TabTitle(
            // Solo mientras la cortina la busca: el cambio de pestaña deja
            // dos títulos a la vez y la clave no puede repetirse.
            logoKey: _curtain ? _homeLogoKey : null,
            tab: _tab,
            title: _tab == _Tab.home ? null : _item(_tab).label,
            // El espacio se nombra solo si hay varios.
            // (o si está protegido, para que se vea el candado).
            workspaceName: _spaces.length < 2 && !_protected(workspace)
                ? null
                : workspace?.name,
            protected: _protected(workspace),
          ),
          bottom: TitleBarEdge(visible: _scrolled.contains(_tab)),
          actions: [
            // En Inicio, el ojo para ocultar los saldos, en un círculo blanco
            // junto a la inicial, como en el diseño.
            if (_tab == _Tab.home) ...[
              Builder(
                builder: (context) {
                  final privacy = PrivacyScope.of(context);
                  final scheme = Theme.of(context).colorScheme;
                  return IconButton(
                    tooltip: privacy.hideTotals
                        ? 'Mostrar saldos'
                        : 'Ocultar saldos',
                    onPressed: privacy.toggleTotals,
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(44),
                      backgroundColor: scheme.surfaceContainerLowest,
                      foregroundColor: scheme.onSurface,
                    ),
                    icon: Icon(
                      privacy.hideTotals ? LucideIcons.eyeOff : LucideIcons.eye,
                      size: 20,
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
            ],
            Builder(
              builder: (context) {
                final scheme = Theme.of(context).colorScheme;
                return IconButton(
                  tooltip: 'Mi cuenta',
                  onPressed: _openProfile,
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(44),
                    foregroundColor: scheme.surface,
                  ),
                  icon: PistoAvatar(
                    initial: avatarInitial(
                      _name ?? widget.auth.email ?? workspace?.name,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 16),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: _error != null
              ? Center(
                  child: ErrorPanel(message: _error!, retry: _load),
                )
              : workspace == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('No tienes espacios financieros asignados.'),
                      if (widget.workspaces != null)
                        FilledButton(
                          onPressed: () => _manageSpaces(create: true),
                          child: const Text('Crear espacio'),
                        ),
                    ],
                  ),
                )
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: motionDuration(context, PistoMotion.standard),
                  builder: (context, opacity, child) =>
                      Opacity(opacity: opacity, child: child),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: _body(workspace),
                  ),
                ),
        ),
        bottomNavigationBar: showBar
            ? PistoNavBar(
                items: tabs.map(_item).toList(),
                index: tabs.indexOf(_tab),
                onCreate: showFab && workspace != null
                    ? () => _create(workspace)
                    : null,
                account: _frontAccount,
                compact: _compactBar,
                creating: _adding,
                waiting: _asleep,
                pending: switch (_queued?.tab) {
                  final tab? => tabs.indexOf(tab),
                  null => null,
                },
                pendingCreate: _createQueued,
                note: _barNote,
                notePose: _warmup.offline
                    ? MascotPose.offline
                    : MascotPose.sleep,
                onPlay: _playWhileWaiting,
                onDrop: _queuedText == null ? null : _dropQueued,
                onSelected: (index) => _go(tabs[index]),
              )
            : null,
      ),
    );
  }
}

/// Lo que dice la barra superior: en Inicio, la marca; en las demás pestañas,
/// el nombre del módulo, con el espacio debajo en los dos casos. Al cambiar de
/// pestaña el título nuevo sube y aparece mientras el anterior se desvanece.
class _TabTitle extends StatelessWidget {
  const _TabTitle({
    this.logoKey,
    required this.tab,
    required this.title,
    required this.workspaceName,
    required this.protected,
  });
  final GlobalKey? logoKey;
  final _Tab tab;
  final String? title;
  final String? workspaceName;
  final bool protected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final name = workspaceName;
    final heading = title;
    return AnimatedSwitcher(
      duration: motionDuration(context, PistoMotion.standard),
      switchInCurve: PistoMotion.curve,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .25),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: Column(
        key: ValueKey(tab),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (heading == null)
            // En temporada la p se viste; a 32, que es desde donde se distingue.
            PistoLogo(
              key: logoKey,
              height: theme.extension<PistoBrandSeason>()?.id == null ? 28 : 32,
              seasonal: true,
              overhang: true,
            )
          else
            Semantics(
              header: true,
              child: Text(
                heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall,
              ),
            ),
          if (name != null) ...[
            SizedBox(height: heading == null ? 4 : 0),
            Semantics(
              label: 'Espacio actual: $name${protected ? ', protegido' : ''}',
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (protected) ...[
                    Icon(LucideIcons.lock, size: 12, color: muted),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      name,
                      key: const ValueKey('active-workspace-label'),
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
