/// m:ss
String formatClock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// El reloj de una partida: corre solo mientras se juega y puede empezar con
/// el tiempo que ya se llevaba.
class GameClock {
  GameClock([this._base = Duration.zero]);
  final Duration _base;
  final _watch = Stopwatch();

  Duration get elapsed => _base + _watch.elapsed;
  int get seconds => elapsed.inSeconds;
  bool get running => _watch.isRunning;

  void start() => _watch.start();
  void stop() => _watch.stop();
}
