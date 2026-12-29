import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/mascot/achievements.dart';
import 'equilibrio/equilibrio_puzzle.dart';
import 'game_clock.dart';
import 'games_store.dart';
import 'puzzle.dart';
import 'puzzle_seed.dart';
import 'ruta/ruta_puzzle.dart';

/// Una partida: su tablero, su reloj y de qué día es (o su nivel, si es libre).
class PuzzleSession {
  PuzzleSession(
    this.game,
    this.board, {
    this.day,
    this.level = PuzzleLevel.normal,
    GameClock? clock,
  }) : clock = clock ?? GameClock();

  final PuzzleGame game;
  final PuzzleBoard board;

  /// El día de la partida del día; `null` si es libre.
  final DateTime? day;
  final PuzzleLevel level;
  final GameClock clock;

  bool get daily => day != null;

  /// Hay algo que guardar. Deshacer todo no borra las pistas que ya se dieron.
  bool get _worthKeeping => board.moved || board.hints > 0;

  /// Empezada y sin terminar.
  bool get unfinished => board.moved && !board.solved;

  Map<String, Object> _toJson() => {
    if (day case final day?) 'day': Achievements.dayKey(day),
    'level': level.name,
    'seconds': clock.seconds,
    'board': board.toJson(),
  };

  static PuzzleSession _fromJson(PuzzleGame game, Map<String, dynamic> json) {
    final board = json['board'] as Map<String, dynamic>;
    return PuzzleSession(
      game,
      switch (game) {
        PuzzleGame.equilibrio => EquilibrioBoard.fromJson(board),
        PuzzleGame.ruta => RutaBoard.fromJson(board),
      },
      day: switch (json['day']) {
        final String day => DateTime.parse(day),
        _ => null,
      },
      level: PuzzleLevel.values.byName(json['level'] as String),
      clock: GameClock(Duration(seconds: json['seconds'] as int)),
    );
  }
}

/// Las partidas de cada juego: la del día y una libre. Se guardan en el
/// teléfono, así que siguen donde quedaron aunque la app se cierre; empezar en
/// la espera del arranque y seguir en Más es la misma partida.
class PuzzleSessions {
  PuzzleSessions({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  static final instance = PuzzleSessions();
  static const _key = 'pisto.games.sessions';

  final Future<SharedPreferences> Function() _prefs;
  final Map<PuzzleGame, PuzzleSession> _daily = {}, _free = {};
  Future<void>? _loading;
  bool _saving = false, _again = false;

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    try {
      final raw = (await _prefs()).getString(_key);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      for (final (name, sessions) in [('daily', _daily), ('free', _free)]) {
        for (final game in PuzzleGame.values) {
          final json = (data[name] as Map<String, dynamic>?)?[game.name];
          // Lo que ya se esté jugando manda sobre lo guardado.
          if (json == null || (sessions[game]?.board.moved ?? false)) continue;
          try {
            sessions[game] = PuzzleSession._fromJson(
              game,
              json as Map<String, dynamic>,
            );
          } catch (_) {
            // Una partida dañada: se empieza otra.
          }
        }
      }
    } catch (_) {
      // Sin nada guardado: las de siempre, desde cero.
    }
  }

  /// La partida de hoy: la misma para todos y todo el día.
  PuzzleSession daily(PuzzleGame game, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final current = _daily[game];
    if (current != null && current.day == today) return current;
    return _daily[game] = PuzzleSession(game, switch (game) {
      PuzzleGame.equilibrio => EquilibrioBoard(
        EquilibrioPuzzle.generate(dailyRandom('equilibrio', today)),
      ),
      PuzzleGame.ruta => RutaBoard(
        RutaPuzzle.generate(dailyRandom('ruta', today)),
      ),
    }, day: today);
  }

  /// La libre que se dejó a medias, si hay.
  PuzzleSession? free(PuzzleGame game) => switch (_free[game]) {
    final session? when session.unfinished => session,
    _ => null,
  };

  /// Una libre nueva; la que estuviera a medias se descarta.
  PuzzleSession startFree(
    PuzzleGame game, {
    PuzzleLevel level = PuzzleLevel.normal,
    math.Random? random,
  }) {
    final chance = random ?? math.Random();
    return _free[game] = PuzzleSession(game, switch (game) {
      PuzzleGame.equilibrio => EquilibrioBoard(
        EquilibrioPuzzle.level(chance, level),
      ),
      PuzzleGame.ruta => RutaBoard(RutaPuzzle.generate(chance)),
    }, level: level);
  }

  /// Guarda las partidas empezadas. Se llama en cada jugada: si aún se está
  /// guardando, al terminar se guarda otra vez, con lo último.
  void save() {
    _again = true;
    if (_saving) return;
    _saving = true;
    unawaited(_write());
  }

  Future<void> _write() async {
    try {
      await load();
      while (_again) {
        _again = false;
        await (await _prefs()).setString(
          _key,
          jsonEncode({
            'daily': {
              for (final session in _daily.values)
                if (session._worthKeeping) session.game.name: session._toJson(),
            },
            'free': {
              for (final session in _free.values)
                if (session.unfinished) session.game.name: session._toJson(),
            },
          }),
        );
      }
    } catch (_) {
      // Sin sitio para guardar: la partida sigue mientras la app esté abierta.
    }
    _saving = false;
  }

  /// Anota [session] como ganada. Se llama en cuanto se resuelve, antes de la
  /// celebración: salir a media ola no le quita a nadie la victoria.
  Future<PuzzleWin> win(PuzzleSession session, DateTime now) {
    session.clock.stop();
    final win = GamesStore.instance.recordWin(
      session.game,
      day: session.day,
      level: session.level,
      seconds: math.max(1, session.clock.seconds),
      hints: session.board.hints,
      now: now,
    );
    if (identical(_free[session.game], session)) _free.remove(session.game);
    // Primero la victoria y después el tablero resuelto: si la app se cierra
    // entre los dos, no queda un tablero terminado que no contó.
    win.whenComplete(save);
    return win;
  }

  @visibleForTesting
  void reset() {
    _daily.clear();
    _free.clear();
    _loading = null;
    _saving = _again = false;
  }
}
