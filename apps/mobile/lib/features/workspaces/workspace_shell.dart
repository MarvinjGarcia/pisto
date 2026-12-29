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
import '../../core/motion/sheets.dart';
import '../../core/motion/space_deck.dart';
import '../../core/shortcuts/app_shortcuts.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/pisto_nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/title_bar.dart';
import '../../core/widgets/waking.dart';
import '../about/about_screen.dart';
import '../accounts/account_detail_screen.dart';
import '../accounts/account_form.dart';
import '../accounts/account_style.dart';
import '../accounts/accounts_screen.dart';
import '../categories/categories_screen.dart';
import '../categories/category.dart';
import '../home/home_screen.dart';
import '../home/home_wait.dart';
import '../games/games_screen.dart';
import '../games/games_store.dart';
import '../movements/batch/batch_add_sheet.dart';
import '../games/puzzle_screen.dart';
import '../games/puzzle_sessions.dart';
import '../games/waiting_games.dart';
import '../inbox/inbox_repository.dart';
import '../inbox/pending_screen.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_saved.dart';
import '../movements/movements_preset.dart';
import '../movements/movements_screen.dart';
import '../movements/quick_add_sheet.dart';
import '../settings/appearance_screen.dart';
import '../settings/security_screen.dart';
import '../settings/settings_repository.dart';
import '../profile/form_sheet.dart';
import '../profile/profile_screen.dart';
import '../profile/sign_out_dialog.dart';
import '../backups/backup_repository.dart';
import '../backups/backup_files.dart';
import '../backups/backups_screen.dart';
import '../backups/last_backup.dart';
import '../statistics/statistics_repository.dart';
import '../statistics/statistics_screen.dart';
import 'finance_repository.dart';
import 'workspace_repository.dart';
import 'workspace_selection.dart';
import 'space_form.dart';
import 'space_style.dart';
import 'spaces_sheet.dart';
import 'more_screen.dart';
import 'profile_sheet.dart';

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
    this.styles,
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

  /// El color y el icono de cada espacio; la app los comparte con el bloqueo.
  final SpaceStyles? styles;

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

  /// La espera a pantalla completa cuando el servidor se duerme con la app ya
  /// abierta. Al abrirla, esa espera la cuenta la cortina del arranque.
  bool _wakeCover = false;

  /// Se pidió ver lo guardado, o no hay conexión: hasta que el servidor
  /// conteste, la espera se cuenta en la tarjeta de Inicio y no a pantalla
  /// completa. Sin conexión no hay cuánto esperar, y lo guardado sirve más.
  bool _waitDismissed = false;

  /// Los espacios, para la app y para la hoja «Tus espacios» mientras está abierta.
  final _spaceList = ValueNotifier<List<Workspace>>(const []);
  List<Workspace> get _spaces => _spaceList.value;
  late final SpaceStyles _styles = widget.styles ?? SpaceStyles(_usage);
  String? _selected, _error;

  /// El perfil: su nombre se ve en el avatar, en Más y en la hoja de cuenta. Se
  /// lee al abrir y cambia en cuanto se guarda otro.
  final _profile = ValueNotifier<ProfileSettings?>(null);
  String? get _name => switch (_profile.value?.displayName.trim()) {
    null || '' => null,
    final name => name,
  };

  /// Cuándo se guardó el último respaldo del espacio desde este teléfono.
  final _lastBackup = ValueNotifier<DateTime?>(null);

  /// La versión instalada, para la lista de Más.
  String? _version;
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
  ///
  /// Esto y [_compactBar] cambian al desplazar, así que van aparte del estado:
  /// solo se enteran las dos barras, y las pestañas no se rehacen.
  final _scrolled = ValueNotifier<Set<_Tab>>(const {});

  /// Se bajó por la lista: la barra de abajo se encoge para dejar leer. [_drift]
  /// es lo recorrido desde el último cambio de sentido.
  final _compactBar = ValueNotifier<bool>(false);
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

  /// El servidor aún no contesta y la espera va a pantalla completa. Cuenta
  /// también el margen del arranque, para que la cortina no se abra un momento
  /// antes de saber que duerme.
  bool get _silent =>
      !_warmup.awake &&
      !_warmup.offline &&
      !_waitDismissed &&
      (_warmup.sleeping || _warmup.started);

  /// Pone la espera a pantalla completa si toca y le avisa a la tarjeta de
  /// Inicio, para que no la cuente también.
  void _syncCover() {
    final silent = _silent;
    final ready = !_loading && _error == null && _workspace != null;
    if (_curtain) {
      // En el arranque la cuenta la cortina: no hace falta otra al irse.
      _wakeCover = false;
    } else if (silent && _asleep && ready && _curtainChecked) {
      _wakeCover = true;
    }
    _covered = silent && (_curtain || _wakeCover);
    _wait.covered(_covered);
  }

  /// La espera se está contando a pantalla completa: ni la tarjeta de Inicio
  /// ni la píldora de la barra la repiten por detrás.
  bool _covered = false;

  /// «Ver lo guardado», en la espera a pantalla completa.
  void _peekSaved() => setState(() => _waitDismissed = true);

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    AvatarStore.instance.load();
    MascotStore.instance.load();
    _loadedAt[_Tab.home] = _now;
    _shortcuts.listen(_onShortcut);
    widget.protection?.addListener(_protectionChanged);
    _styles.addListener(_stylesChanged);
    widget.protection?.onSelect = _switchSpace;
    widget.protection?.canSelect = _canChooseSpace;
    _warmup.addListener(_serverChanged);
    _waitDismissed = _warmup.offline;
    _wait.addListener(_waitChanged);
    // Puede que ya durmiera antes de entrar (el bloqueo, el login).
    _waitOnScreen = _wait.onScreen;
    _waitStage = _wait.stage;
    _load();
    _loadProfile();
    GamesStore.instance.load();
    PuzzleSessions.instance.load();
    AboutScreen.installedVersion().then((version) {
      if (mounted && version != null) setState(() => _version = version);
    });
  }

  VoidCallback? _curtainListener;
  bool _seasonGreetQueued = false;

  /// Al llegar una temporada (la del calendario), la mascota la anuncia una vez
  /// al año, cuando la cortina del arranque ya se fue del todo: antes taparía
  /// la billetera justo mientras llega.
  void _greetSeasonLater() {
    if (!mounted) return;
    if (!BootCurtain.showing.value) {
      _greetSeason();
      return;
    }
    void listener() {
      if (BootCurtain.showing.value) return;
      BootCurtain.showing.removeListener(listener);
      _curtainListener = null;
      _greetSeason();
    }

    _curtainListener = listener;
    BootCurtain.showing.addListener(listener);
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
      BootCurtain.showing.removeListener(listener);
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
    _styles.removeListener(_stylesChanged);
    if (widget.styles == null) _styles.dispose();
    _spaceList.dispose();
    _profile.dispose();
    _lastBackup.dispose();
    _scrolled.dispose();
    _compactBar.dispose();
    super.dispose();
  }

  Workspace? get _workspace =>
      _spaces.where((space) => space.id == _selected).firstOrNull;

  bool get _canAccess =>
      _selected != null && (widget.protection?.allows(_selected!) ?? true);

  void _stylesChanged() {
    if (mounted) setState(() {});
  }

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

  /// Si el último cambio de espacio ya lo contó la baraja (y no hace falta
  /// el aviso de abajo).
  bool _dealt = false;

  Future<void> _switchSpace(String workspace, {bool home = false}) async {
    if (_switching || !_spaces.any((s) => s.id == workspace)) return;
    if (!_canChooseSpace()) return;
    if (workspace == _selected && _canAccess) return;
    _switching = true;
    _dealt = false;
    // Desde un espacio a la vista, el cambio ocurre mientras se reparte la
    // baraja. Si no hay nada que repartir (se viene del candado) o con las
    // animaciones reducidas, bajo la pantalla de espera, como siempre.
    final wave = _canAccess && _error == null && !reduceMotion(context);
    if (!wave) {
      setState(() => _loading = true);
      widget.protection?.coverTransition(true);
    }

    // Devuelve si se llegó: entrar a uno protegido puede fallar.
    Future<bool> change() async {
      if (widget.protection != null &&
          !await widget.protection!.enter(workspace)) {
        if (mounted && widget.protection!.message != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(widget.protection!.message!)));
        }
        return false;
      }
      if (!mounted) return false;
      await _loadPrivacy(workspace);
      if (!mounted) return false;
      setState(() {
        _selected = workspace;
        if (home) _tab = _Tab.home;
        _lastBackup.value = null;
        _resetTabs();
      });
      unawaited(_readLastBackup());
      final user = widget.auth.userId;
      if (user != null) await _selection.save(user, workspace);
      return true;
    }

    try {
      if (wave) {
        final target = _spaces.firstWhere((s) => s.id == workspace);
        final look = _styles.look(target.id, target.name);
        Color colorOf(Workspace space) =>
            categoryColor(_styles.look(space.id, space.name).color);
        final dealt = await playSpaceDeck(
          context,
          color: categoryColor(look.color),
          name: target.name,
          icon: SpaceTile(look, size: 64),
          // Delante, la carta del espacio que se deja; detrás, las de otros.
          deck: [
            for (final space in _spaces)
              if (space.id == _selected) colorOf(space),
            for (final space
                in _spaces
                    .where(
                      (space) => space.id != _selected && space.id != workspace,
                    )
                    .take(2))
              colorOf(space),
          ],
          onCovered: change,
        );
        _dealt = dealt && _selected == workspace;
      } else {
        await change();
      }
    } finally {
      _switching = false;
      if (!wave) widget.protection?.coverTransition(false);
      if (mounted) {
        setState(() => _loading = false);
        _syncShortcuts();
        _runShortcut();
        _announceJunta();
      }
    }
  }

  /// Tras cambiar de espacio: si la baraja ya lo dijo, nada; si no, el aviso.
  void _sayArrived() {
    if (!_dealt) _say('Ahora estás en ${_workspace?.name}');
  }

  void _serverChanged() {
    if (!mounted) return;
    // Sin conexión la espera pasa a la tarjeta y ahí se queda, para que la
    // pantalla completa no vaya y venga con una red que falla a ratos. La
    // próxima vez que duerma vuelve a contarse en grande.
    if (_warmup.offline) {
      _waitDismissed = true;
    } else if (_warmup.awake) {
      _waitDismissed = false;
    }
    _syncCover();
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
              onPressed: () => _open((_) => PuzzleScreen(game: unfinished)),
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
            'Este espacio es de solo lectura. No puedes registrar movimientos.',
          ),
        ),
      );
    }
  }

  /// El perfil, para el avatar; si falla se usa el correo.
  Future<void> _loadProfile() async {
    try {
      final profile = await widget.settings?.profile();
      // Si entretanto se guardó otro, ese es el bueno.
      if (profile != null && _profile.value == null) _setProfile(profile);
    } catch (_) {
      /* El avatar usa el correo como respaldo. */
    }
  }

  void _setProfile(ProfileSettings profile) {
    if (mounted) setState(() => _profile.value = profile);
  }

  Future<void> _readLastBackup() async {
    final space = _selected;
    if (space == null) return;
    final at = await _usage.lastBackup(space);
    if (mounted && space == _selected) _lastBackup.value = at;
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
    await _styles.load(spaces);
    if (!mounted) return;
    setState(() {
      _spaceList.value = spaces;
      if (!spaces.any((space) => space.id == _selected)) {
        _selected =
            spaces.where((space) => space.id == remembered).firstOrNull?.id ??
            spaces.firstOrNull?.id;
        if (_selected != null) widget.protection?.restore(_selected!);
      }
    });
    unawaited(_readLastBackup());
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
    if (_signingOut || !await confirmSignOut(context) || !mounted) return;
    setState(() => _signingOut = true);
    try {
      await widget.auth.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No pudimos cerrar sesión. Inténtalo de nuevo.'),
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
    _compactBar.value = false;
    _drift = 0;
  }

  /// Abre un módulo a pantalla completa. [page] recibe a quién avisar si algo
  /// cambia ahí: solo entonces se refrescan las pestañas al volver. Mirar y salir
  /// no vuelve a pedir nada.
  Future<void> _open(Widget Function(VoidCallback changed) page) async {
    var changed = false, closed = false;
    final child = page(() {
      // Un «Deshacer» puede llegar cuando la pantalla ya se cerró.
      if (closed) {
        _dataChanged();
      } else {
        changed = true;
      }
    });
    // Desde una tarjeta grande (Cuentas, Categorías), la pantalla nace de ella.
    await Navigator.of(context)
        .push(pistoPageRoute<void>((_) => PistoPage(child: child)));
    closed = true;
    if (changed) _dataChanged();
  }

  Future<void> _openAccounts(Workspace workspace) => _open(
    (changed) => AccountsScreen(
      key: ValueKey('${workspace.id}:accounts'),
      workspace: workspace,
      repository: widget.repository,
      usage: _usage,
      onChanged: changed,
      detail: (account, refresh) => _accountPage(
        workspace,
        account,
        onChanged: () {
          changed();
          refresh();
        },
        onMoved: refresh,
      ),
    ),
  );

  /// La pantalla de una cuenta: la misma desde la Billetera y desde Cuentas.
  /// [onMoved]: se volvió de registrar con ella; las pestañas ya lo saben.
  Widget _accountPage(
    Workspace workspace,
    Account account, {
    required VoidCallback onChanged,
    VoidCallback? onMoved,
  }) {
    final moves = widget.movements != null;
    return AccountDetailScreen(
      key: ValueKey('${workspace.id}:account:${account.id}'),
      workspace: workspace,
      finance: widget.repository,
      account: account,
      movements: widget.movements,
      usage: _usage,
      onChanged: onChanged,
      onRecorded: _celebrateStreak,
      onRegister: !moves
          ? null
          : (account) async {
              await _newMovement(workspace, account: account.id);
              onMoved?.call();
            },
      onTransfer: !moves
          ? null
          : (account) async {
              await _newMovement(
                workspace,
                account: account.id,
                kind: 'transfer',
              );
              onMoved?.call();
            },
      onOpenMovements: !moves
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
    );
  }

  Future<void> _openBackups(Workspace workspace) async {
    final backups = widget.backups;
    if (backups == null) return;
    var attempted = false;
    final imported = await Navigator.of(context).push<ImportedBackup>(
      MaterialPageRoute(
        builder: (_) => PistoPage(
          child: BackupsScreen(
            workspace: workspace,
            repository: backups,
            files: widget.backupFiles ?? DeviceBackupFiles(),
            usage: _usage,
            spaces: _spaces,
            onImportAttempt: () => attempted = true,
            clock: widget.clock,
          ),
        ),
      ),
    );
    if (!mounted) return;
    unawaited(_readLastBackup());
    if (imported == null) {
      // Se confirmó y se salió sin respuesta: el espacio pudo crearse.
      if (attempted) await _refreshSpaces();
      return;
    }
    if (imported.existed) {
      // Ya estaba: es cambiar de espacio, no hay nada nuevo que cargar.
      if (!_spaces.any((space) => space.id == imported.workspace)) {
        await _refreshSpaces();
      }
      if (!mounted) return;
      await _switchSpace(imported.workspace, home: true);
      if (mounted && _selected == imported.workspace && _canAccess) {
        _sayArrived();
      }
      return;
    }
    await _load(preferred: imported.workspace);
    if (mounted && _error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Respaldo importado. Ya puedes usar su espacio.'),
        ),
      );
    }
  }

  /// Pone al día la lista de espacios sin quitar nada de la pantalla. Si cambió la
  /// moneda del activo o lo que se puede hacer en él, sus pestañas se vuelven a
  /// abrir (ver `_scope`); si ya no está, se carga todo de nuevo.
  Future<void> _updateSpaces(List<Workspace> spaces) async {
    bool same(Workspace a, Workspace b) =>
        a.id == b.id &&
        a.name == b.name &&
        a.currency == b.currency &&
        a.role == b.role;
    if (spaces.length == _spaces.length &&
        spaces.indexed.every((e) => same(e.$2, _spaces[e.$1]))) {
      return;
    }
    final before = _workspace;
    final now = spaces.where((space) => space.id == _selected).firstOrNull;
    if (before == null || now == null) return _load();
    await _apply(spaces);
    if (mounted && _scope(now) != _scope(before)) {
      setState(_resetTabs);
      _syncShortcuts();
    }
  }

  /// Cuántas veces se cambió la lista desde aquí: una respuesta pedida antes del
  /// último cambio ya es vieja y lo desharía.
  int _spaceEdits = 0;

  Future<void> _refreshSpaces() async {
    final edits = _spaceEdits;
    try {
      final spaces = await widget.repository.workspaces();
      if (mounted && !_switching && edits == _spaceEdits) {
        await _updateSpaces(spaces);
      }
    } catch (_) {
      /* Se sigue con los que ya se conocían. */
    }
  }

  /// «Tus espacios»: usar otro, editarlos o crear uno. Mientras se mira, la lista se
  /// pone al día por detrás (uno creado en otro teléfono aparece solo).
  Future<void> _openSpaces() async {
    unawaited(_refreshSpaces());
    SpaceSaved? created;
    var unsure = false;
    final chosen = await showPistoSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => SpacesSheet(
        spaces: _spaceList,
        styles: _styles,
        protection: widget.protection,
        active: _selected,
        onEdit: (space) => _editSpace(space),
        onCreate: widget.workspaces == null
            ? null
            : () async {
                created = await _spaceForm(onUnsure: () => unsure = true);
                // Sin respuesta pudo crearse: si es así, aparece en la lista.
                if (created == null && unsure) await _refreshSpaces();
                return created?.space.id;
              },
      ),
    );
    if (!mounted || chosen == null) return;
    if (created case final space?) return _enterCreated(space);
    if (chosen == _selected && _canAccess) return;
    await _switchSpace(chosen);
    if (mounted && _selected == chosen && _canAccess) _sayArrived();
  }

  Future<SpaceSaved?> _spaceForm({Workspace? space, VoidCallback? onUnsure}) =>
      showFormSheet<SpaceSaved>(
        context,
        SpaceForm(
          repository: widget.workspaces,
          styles: _styles,
          protection: widget.protection,
          space: space,
          currency: _workspace?.currency,
          onUnsure: onUnsure,
        ),
      );

  Future<void> _editSpace(Workspace space) async {
    var unsure = false;
    final saved = await _spaceForm(space: space, onUnsure: () => unsure = true);
    if (!mounted) return;
    if (saved != null) {
      _spaceEdits++;
      await _updateSpaces([
        for (final old in _spaces) old.id == saved.space.id ? saved.space : old,
      ]);
    } else if (unsure) {
      await _refreshSpaces();
    }
  }

  /// Sin ningún espacio todavía: se crea el primero.
  Future<void> _createFirstSpace() async {
    var unsure = false;
    final created = await _spaceForm(onUnsure: () => unsure = true);
    if (!mounted) return;
    if (created != null) {
      await _enterCreated(created);
    } else if (unsure) {
      await _load();
    }
  }

  /// Entra en uno recién creado, por la Billetera: lo que sigue es su primera
  /// cuenta. Se protege ya dentro, y así la huella se pide una sola vez.
  Future<void> _enterCreated(SpaceSaved created) async {
    final space = created.space;
    _spaceEdits++;
    await _apply([
      for (final old in _spaces)
        if (old.id != space.id) old,
      space,
    ], preferred: space.id);
    if (!mounted) return;
    final protection = widget.protection;
    if (created.protect && protection != null) {
      await protection.setProtected(space.id, true);
      if (!mounted) return;
      if (!protection.isProtected(space.id)) {
        return _say(
          '«${space.name}» se creó, pero sin proteger. Puedes hacerlo al editarlo.',
        );
      }
    }
    _say('Ahora estás en ${space.name}');
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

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
    // Un aviso que siguiera abajo taparía la última fila del teclado.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    var first = false;
    var batch = false;
    SavedMovement? saved;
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
    // Se refresca siempre: tras una respuesta incierta el servidor pudo haber
    // guardado el movimiento aunque la hoja se cierre sin confirmación.
    _dataChanged();
    // «Varios» en la hoja: se cerró para anotar muchos de una vez. Si algo se
    // guarda ahí, avisa y cuenta para la racha por su lado.
    final many = batch && mounted ? await _newBatch(workspace) : 0;
    if (saved != null && many == 0) {
      _celebrateStreak();
      if (!first && mounted) {
        showMovementSaved(
          context,
          saved!,
          repository: repository,
          workspaceId: workspace.id,
          onUndone: () {
            if (mounted) _dataChanged();
          },
        );
      }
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
      usage: _usage,
    );
    // Cerrarla sin intentar guardar no cambia nada; tras una respuesta incierta
    // el servidor pudo guardarla.
    if (saved != false) _dataChanged();
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Cuenta guardada.')));
    }
  }

  /// «Anotar varios»: muchos movimientos de una vez, escritos como lista.
  /// Devuelve cuántos se guardaron.
  Future<int> _newBatch(Workspace workspace) async {
    final repository = widget.movements;
    if (repository == null || _adding || !_canAccess) return 0;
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
    if (count == 0 || !mounted) return count;
    _celebrateStreak();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(movementSavedSnackBar(savedMovementsText(count)));
    return count;
  }

  /// Los avisos del banco que esperan confirmación.
  Future<void> _openPending(Workspace workspace) => _open(
    (changed) => PendingScreen(
      key: ValueKey('${workspace.id}:pending'),
      workspace: workspace,
      finance: widget.repository,
      inbox: widget.inbox!,
      movements: widget.movements,
      onChanged: changed,
    ),
  );

  Future<void> _openProfile() => _open(
    (_) => ProfileScreen(
      auth: widget.auth,
      settings: widget.settings,
      initial: _profile.value,
      onSaved: _setProfile,
      onSignOut: _signOut,
    ),
  );

  bool get _canChangeSpace => _spaces.isNotEmpty || widget.workspaces != null;

  /// La hoja de cuenta, desde el avatar de las demás pestañas.
  Future<void> _openAccount() async {
    if (_profile.value == null) unawaited(_loadProfile());
    final choice = await showPistoSheet<ProfileChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ProfileSheet(
        email: widget.auth.email,
        profile: _profile,
        theme: widget.theme,
        workspace: _workspace,
        look: switch (_workspace) {
          null => null,
          final space => _styles.look(space.id, space.name),
        },
        protected: _protected(_workspace),
        canChangeSpace: _canChangeSpace,
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case ProfileChoice.profile:
        await _openProfile();
      case ProfileChoice.space:
        await _openSpaces();
      case ProfileChoice.signOut:
        await _signOut();
      case null:
        break;
    }
  }

  /// De qué son las pestañas abiertas: con otra moneda u otro permiso no sirven.
  static String _scope(Workspace space) =>
      '${space.id}:${space.currency}:${space.role}';

  Widget _page(_Tab tab, Workspace workspace) {
    final scope = _scope(workspace);
    return switch (tab) {
      _Tab.home => HomeScreen(
        onRecorded: _celebrateStreak,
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
            (changed) => _accountPage(workspace, account, onChanged: changed),
          ),
        ),
        onOpenAccounts: () =>
            _whenAwake('te llevo a Cuentas', () => _openAccounts(workspace)),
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
        onRecorded: _celebrateStreak,
        usage: widget.usage,
      ),
      _Tab.statistics => StatisticsScreen(
        key: ValueKey('$scope:statistics:$_statsSerial'),
        initialAccount: _statsAccount,
        refresh: _signals[_Tab.statistics],
        workspace: workspace,
        finance: widget.repository,
        repository: widget.statistics!,
        onOpenMovements: widget.movements == null ? null : _openPreset,
      ),
      _Tab.more => MoreScreen(
        key: ValueKey('$scope:more'),
        refresh: _signals[_Tab.more],
        profile: MoreProfile(
          name: _name ?? widget.auth.email ?? 'Mi perfil',
          detail: _name == null ? null : widget.auth.email,
          initial: avatarInitial(_name ?? widget.auth.email ?? workspace.name),
          onTap: _openProfile,
        ),
        notices: widget.inbox == null || !workspace.canWrite
            ? null
            : MoreNotices(
                count: () async =>
                    (await widget.inbox!.pending(workspace.id)).length,
                onTap: () => _openPending(workspace),
              ),
        accounts: () => widget.repository.accounts(workspace.id),
        categories: () => widget.repository.categories(workspace.id),
        onAccounts: () => _openAccounts(workspace),
        onCategories: () => _open(
          (changed) => CategoriesScreen(
            key: ValueKey('${workspace.id}:categories'),
            workspace: workspace,
            repository: widget.repository,
            statistics: widget.statistics,
            movements: widget.movements,
            usage: _usage,
            clock: widget.clock,
            onChanged: changed,
            onRecorded: _celebrateStreak,
            onOpenMovements: widget.movements == null
                ? null
                : (preset) {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    _openPreset(preset);
                  },
          ),
        ),
        options: [
          MoreOption(
            icon: LucideIcons.palette,
            title: 'Apariencia',
            changes: widget.theme,
            status: (_) => appearanceSummary(widget.theme),
            onTap: () => _open((_) => AppearanceScreen(theme: widget.theme)),
          ),
          MoreOption(
            icon: LucideIcons.fingerprint,
            title: 'Seguridad',
            changes: widget.protection,
            status: (context) =>
                securitySummary(context, protection: widget.protection),
            onTap: () => _open(
              (_) => SecurityScreen(
                protection: widget.protection,
                styles: _styles,
                auth: widget.auth,
              ),
            ),
          ),
          if (widget.backups != null)
            MoreOption(
              icon: LucideIcons.archive,
              title: 'Respaldos',
              changes: _lastBackup,
              status: (_) => lastBackupText(_lastBackup.value, _now),
              overdue: () => backupIsOld(_lastBackup.value, _now),
              onTap: () => _openBackups(workspace),
            ),
          MoreOption(
            icon: LucideIcons.puzzle,
            title: 'Juegos',
            changes: GamesStore.instance,
            status: (_) => switch (GamesStore.instance.streak(_now)) {
              0 => 'La partida del día',
              1 => 'Racha de 1 día',
              final days => 'Racha de $days días',
            },
            onTap: () => _open((_) => const GamesScreen()),
          ),
          MoreOption(
            icon: LucideIcons.info,
            title: 'Acerca de Pisto',
            status: (_) => _version,
            onTap: () => _open((_) => const AboutScreen()),
          ),
        ],
      ),
    };
  }

  /// Las pestañas ya vistas siguen vivas pero ocultas (sin pintar ni animar);
  /// la que se elige entra desde su lado de la barra.
  Widget _body(Workspace workspace) => TabSwitcher<_Tab>(
    current: _tab,
    order: _tabs,
    pages: {
      for (final tab in _tabs)
        if (_opened.contains(tab))
          // Fuera de Inicio el nombre del módulo va en la barra superior.
          tab: tab == _Tab.home
              ? _page(tab, workspace)
              : ScreenTitleHost(child: _page(tab, workspace)),
    },
  );

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final scrolled = scrolledPast(notification, 4);
    if (scrolled != _scrolled.value.contains(_tab)) {
      final tabs = {..._scrolled.value};
      scrolled ? tabs.add(_tab) : tabs.remove(_tab);
      _scrolled.value = tabs;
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
    _compactBar.value = _drift > 0 && position > 36;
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
      _curtain = BootCurtain.claim(context, waiting: _silent);
    }
    // Mientras el servidor no contesta, la espera va a pantalla completa: la
    // cuenta la cortina del arranque o, con la app ya abierta, una igual.
    _syncCover();
    final silent = _silent;
    final covered = _covered;
    // Siempre un Stack, con o sin cortina: al quitarla, Inicio no se reconstruye.
    return Stack(
      children: [
        // Lo de detrás no se ve: el lector de pantalla tampoco lo lee.
        ExcludeSemantics(
          excluding: covered,
          child: _shell(context, workspace, tabs, showBar, showFab),
        ),
        if (!_curtain && _wakeCover)
          Positioned.fill(
            child: BootCurtain(
              key: const ValueKey('wake-cover'),
              logoTarget: _homeLogoKey,
              warmup: _warmup,
              waiting: silent,
              returning: true,
              onPlay: _playWhileWaiting,
              onPeek: _peekSaved,
              onDone: () => setState(() => _wakeCover = false),
            ),
          ),
        if (_curtain)
          Positioned.fill(
            child: BootCurtain(
              logoTarget: _homeLogoKey,
              warmup: _warmup,
              waiting: silent,
              onPlay: _playWhileWaiting,
              onPeek: _peekSaved,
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
    return SheetBackdrop(
      child: _scaffold(context, workspace, tabs, showBar, showFab),
    );
  }

  Widget _scaffold(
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
            logoKey: _curtain || _wakeCover ? _homeLogoKey : null,
            tab: _tab,
            title: _tab == _Tab.home ? null : _item(_tab).label,
            // El espacio se nombra solo si hay varios.
            // (o si está protegido, para que se vea el candado). En Más ya lo
            // dice la píldora con que se cambia.
            workspaceName:
                _tab == _Tab.more ||
                    _spaces.length < 2 && !_protected(workspace)
                ? null
                : workspace?.name,
            protected: _protected(workspace),
            color: workspace == null
                ? null
                : categoryColor(
                    _styles.look(workspace.id, workspace.name).color,
                  ),
            onSpace: _openSpaces,
          ),
          bottom: _ScrolledEdge(scrolled: _scrolled, tab: _tab),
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
            // En Más el avatar ya está en la fila del perfil: aquí va el
            // espacio, que se cambia en dos toques.
            if (_tab == _Tab.more && workspace != null)
              _SpacePill(
                look: _styles.look(workspace.id, workspace.name),
                name: workspace.name,
                protected: _protected(workspace),
                onTap: _openSpaces,
              )
            else
              Builder(
                builder: (context) {
                  final scheme = Theme.of(context).colorScheme;
                  return IconButton(
                    tooltip: 'Mi cuenta',
                    onPressed: _openAccount,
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
                      const Text('Crea un espacio para empezar.'),
                      const SizedBox(height: 16),
                      if (widget.workspaces != null)
                        FilledButton(
                          onPressed: _createFirstSpace,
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
            ? ValueListenableBuilder<bool>(
                valueListenable: _compactBar,
                builder: (context, compact, _) => PistoNavBar(
                  items: tabs.map(_item).toList(),
                  index: tabs.indexOf(_tab),
                  onCreate: showFab && workspace != null
                      ? () => _create(workspace)
                      : null,
                  account: _frontAccount,
                  compact: compact,
                  creating: _adding,
                  waiting: _asleep,
                  pending: switch (_queued?.tab) {
                    final tab? => tabs.indexOf(tab),
                    null => null,
                  },
                  pendingCreate: _createQueued,
                  note: _covered ? null : _barNote,
                  notePose: _warmup.offline
                      ? MascotPose.offline
                      : MascotPose.sleep,
                  onPlay: _playWhileWaiting,
                  onDrop: _queuedText == null ? null : _dropQueued,
                  onSelected: (index) => _go(tabs[index]),
                ),
              )
            : null,
      ),
    );
  }
}

/// La línea fina bajo la barra de arriba, para la pestaña que se ve. Escucha
/// ella sola: al desplazar no hace falta rehacer nada más.
class _ScrolledEdge extends StatelessWidget implements PreferredSizeWidget {
  const _ScrolledEdge({required this.scrolled, required this.tab});
  final ValueNotifier<Set<_Tab>> scrolled;
  final _Tab tab;

  @override
  Size get preferredSize => const Size.fromHeight(1);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<_Tab>>(
    valueListenable: scrolled,
    builder: (context, scrolled, _) =>
        TitleBarEdge(visible: scrolled.contains(tab)),
  );
}

/// El espacio en que estás, en la barra de Más: tocarlo ofrece los demás.
class _SpacePill extends StatelessWidget {
  const _SpacePill({
    required this.look,
    required this.name,
    required this.protected,
    required this.onTap,
  });
  final SpaceLook look;
  final String name;
  final bool protected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Tooltip(
      message: 'Cambiar espacio',
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label:
            'Espacio actual: $name${protected ? ', protegido' : ''}. Cambiar espacio',
        excludeSemantics: true,
        child: Sinks(
          child: Material(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: 44,
                  // Un nombre largo se recorta antes de tapar el título.
                  maxWidth: MediaQuery.sizeOf(context).width * .55,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 6, 12, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SpaceTile(look, size: 26),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          name,
                          key: const ValueKey('active-workspace-pill'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (protected) ...[
                        const SizedBox(width: 6),
                        const Icon(LucideIcons.lock, size: 14),
                      ],
                      const SizedBox(width: 6),
                      const Icon(LucideIcons.chevronDown, size: 17),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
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
    required this.color,
    required this.onSpace,
  });
  final GlobalKey? logoKey;
  final _Tab tab;
  final String? title;
  final String? workspaceName;
  final bool protected;

  /// El color del espacio, en un punto junto a su nombre.
  final Color? color;

  /// Tocar el título, donde se nombra el espacio, ofrece los demás.
  final VoidCallback onSpace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final name = workspaceName;
    final heading = title;
    final titles = AnimatedSwitcher(
      duration: motionDuration(context, TabSwitcher.duration),
      // Por turnos: el que se va termina de irse antes de que llegue el otro,
      // así nunca se leen dos títulos encimados.
      switchInCurve: const Interval(.42, 1, curve: PistoMotion.curve),
      switchOutCurve: const Interval(.58, 1, curve: Curves.easeOut),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          // El que se va sube; el que llega viene de abajo.
          position: Tween(
            begin: Offset(0, child.key == ValueKey(tab) ? .7 : -.7),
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
              button: true,
              label:
                  'Espacio actual: $name${protected ? ', protegido' : ''}. Cambiar espacio',
              onTap: onSpace,
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (color != null) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        // De noche, más claro: son colores de fondo oscuro.
                        color: theme.brightness == Brightness.dark
                            ? Color.lerp(color, Colors.white, .35)
                            : color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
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
                  const SizedBox(width: 3),
                  Icon(LucideIcons.chevronDown, size: 13, color: muted),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    // Todo el título, no solo la línea pequeña: se acierta con el pulgar.
    // Siempre con la misma forma, también donde no se nombra el espacio (Más):
    // si no, el título se montaría de nuevo y cambiaría de golpe.
    return GestureDetector(
      behavior: name == null
          ? HitTestBehavior.deferToChild
          : HitTestBehavior.opaque,
      onTap: name == null ? null : onSpace,
      excludeFromSemantics: true,
      child: titles,
    );
  }
}
