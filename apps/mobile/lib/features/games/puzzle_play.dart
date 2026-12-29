import 'package:flutter/material.dart';

import 'games_store.dart';
import 'puzzle_board_view.dart';
import 'puzzle_sessions.dart';

/// Lo que comparten jugar en su pantalla y en la espera del arranque: el reloj
/// corre solo mientras se juega y se ve la app, cada jugada se guarda y la
/// victoria se anota en cuanto se resuelve, antes de la celebración.
mixin PuzzlePlay<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _lifecycle;
  PuzzleSession? _session;
  Future<PuzzleWin>? _recording;
  PuzzleWin? _win;
  GlobalKey<PuzzleBoardViewState> _view = GlobalKey();

  /// Para pruebas, la fecha se puede fijar.
  DateTime get now;

  PuzzleSessions get sessions => PuzzleSessions.instance;

  /// La partida en pantalla, si hay.
  PuzzleSession? get session => _session;

  /// El resultado, cuando ya terminó la celebración.
  PuzzleWin? get win => _win;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _pause, onShow: _resume);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _pause();
    super.dispose();
  }

  /// Pone [next] en pantalla (o ninguna) y deja guardada la que estaba. Se llama
  /// dentro de un `setState`.
  void take(PuzzleSession? next) {
    _pause();
    _session = next;
    _recording = null;
    _win = null;
    _view = GlobalKey();
    _resume();
  }

  void _pause() {
    final session = _session;
    if (session == null) return;
    session.clock.stop();
    if (session.unfinished) sessions.save();
  }

  void _resume() {
    final session = _session;
    if (session != null && session.unfinished) session.clock.start();
  }

  /// Después de cada jugada.
  @mustCallSuper
  void changed() {
    final session = _session!;
    if (session.unfinished) {
      session.clock.start();
      GamesStore.instance.meet(session.game);
    }
    // Resuelta la guarda la victoria; deshecha del todo, se olvida.
    if (!session.board.solved) sessions.save();
    setState(() {});
  }

  /// En cuanto se resuelve.
  @mustCallSuper
  void won() => _recording = sessions.win(_session!, now);

  Future<void> _celebrated(PuzzleSession session) async {
    final win = await _recording;
    if (mounted && identical(session, _session)) setState(() => _win = win);
  }

  void undo() => _view.currentState?.undo();
  void hint() => _view.currentState?.hint();

  Widget buildBoard({bool compact = false}) {
    final session = _session!;
    // El que se está yendo de la pantalla ya no juega: su partida es otra.
    void ifCurrent(VoidCallback then) {
      if (identical(session, _session)) then();
    }

    return PuzzleBoardView.of(
      session.board,
      key: _view,
      onChanged: () => ifCurrent(changed),
      onWon: () => ifCurrent(won),
      onCelebrated: () => ifCurrent(() => _celebrated(session)),
      compact: compact,
    );
  }
}
