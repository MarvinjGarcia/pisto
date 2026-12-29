import 'dart:convert';

import 'package:flutter/material.dart';

import 'money_format.dart';
import 'usage_store.dart';

/// Lo que se ve en lugar de un importe oculto.
const maskedAmount = '••••';

/// Qué se oculta cuando la persona quiere mirar la app sin enseñar su dinero.
/// Son dos preferencias de **este dispositivo** (no son datos financieros):
///
/// - [hideTotals]: los **saldos y totales** — el saldo total y el de cada
///   cuenta, ingresos, gastos y neto del mes, las cifras de Estadísticas y los
///   totales de una búsqueda de Movimientos. Es lo que alterna el ojo de la Billetera.
/// - [hideAmounts]: los **importes de cada movimiento** — filas, detalle,
///   revisiones y el neto de cada día. Va aparte porque sin importes la lista
///   pierde casi todo su uso; es para cuando la pantalla se va a ver de lado.
///
/// Se guardan por usuario y espacio en el dispositivo, entre sesiones.
class PrivacyController extends ChangeNotifier {
  PrivacyController([this._store]);

  final UsageStore? _store;
  bool _hideTotals = false, _hideAmounts = false;
  String? _scope;
  int _epoch = 0;
  bool _disposed = false;
  final _memory = <String?, (bool, bool)>{};

  static String scopeKey(String user, String workspace) =>
      jsonEncode([user, workspace]);

  Future<void> useWorkspace(String user, String workspace) async {
    final scope = scopeKey(user, workspace);
    if (_scope == scope) return;
    _scope = scope;
    // Mask while loading; never show the previous space's preference briefly.
    _hideTotals = _hideAmounts = true;
    notifyListeners();
    await load();
  }

  bool get hideTotals => _hideTotals;
  bool get hideAmounts => _hideAmounts;

  /// Hay dónde guardar y cambiar las preferencias (en las pruebas de una pantalla
  /// suelta no hay controlador y no se ofrece el ojo ni los interruptores).
  bool get enabled => true;

  /// Lee las preferencias del espacio actual; ignora lecturas de otro espacio.
  Future<void> load() async {
    final epoch = ++_epoch, scope = _scope;
    final store = _store;
    final saved = _memory[scope] ?? (false, false);
    final totals = store == null
        ? saved.$1
        : await store.hideBalances(scope: scope);
    final amounts = store == null
        ? saved.$2
        : await store.hideAmounts(scope: scope);
    if (_disposed || epoch != _epoch) return;
    if (totals == _hideTotals && amounts == _hideAmounts) return;
    _hideTotals = totals;
    _hideAmounts = amounts;
    notifyListeners();
  }

  void setHideTotals(bool value) {
    if (value == _hideTotals) return;
    _hideTotals = value;
    _epoch++;
    _memory[_scope] = (_hideTotals, _hideAmounts);
    notifyListeners();
    _store?.saveHideBalances(value, scope: _scope);
  }

  void setHideAmounts(bool value) {
    if (value == _hideAmounts) return;
    _hideAmounts = value;
    _epoch++;
    _memory[_scope] = (_hideTotals, _hideAmounts);
    notifyListeners();
    _store?.saveHideAmounts(value, scope: _scope);
  }

  void toggleTotals() => setHideTotals(!_hideTotals);

  Future<(bool, bool)> _saved(String scope) async {
    final store = _store;
    if (store == null) return _memory[scope] ?? (false, false);
    return (
      await store.hideBalances(scope: scope),
      await store.hideAmounts(scope: scope),
    );
  }

  /// ¿En todos los espacios [workspaces] de [user] se oculta lo mismo que en este?
  Future<bool> sameIn(String user, Iterable<String> workspaces) async {
    for (final workspace in workspaces) {
      final scope = scopeKey(user, workspace);
      if (scope == _scope) continue;
      if (await _saved(scope) != (_hideTotals, _hideAmounts)) return false;
    }
    return true;
  }

  /// Oculta en los espacios [workspaces] de [user] lo mismo que en este.
  Future<void> useIn(String user, Iterable<String> workspaces) async {
    final totals = _hideTotals, amounts = _hideAmounts;
    for (final workspace in workspaces) {
      final scope = scopeKey(user, workspace);
      if (scope == _scope) continue;
      _memory[scope] = (totals, amounts);
      await _store?.saveHideBalances(totals, scope: scope);
      await _store?.saveHideAmounts(amounts, scope: scope);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    super.dispose();
  }

  /// Un saldo o un total: «••••» si están ocultos.
  String total(BigInt value, String currency, {bool signed = false}) =>
      _hideTotals
      ? maskedAmount
      : formatAmount(value, currency, signed: signed);

  /// Una cifra que resume movimientos (el total de una búsqueda): se oculta con
  /// cualquiera de las dos preferencias, porque delata lo mismo que ellas.
  String summary(BigInt value, String currency) => _hideTotals || _hideAmounts
      ? maskedAmount
      : formatAmount(value, currency);

  /// El importe de un movimiento: «••••» si están ocultos.
  String amount(BigInt value, String currency, {bool signed = false}) =>
      _hideAmounts
      ? maskedAmount
      : formatAmount(value, currency, signed: signed);
}

/// Controlador de las pantallas que no están dentro de la app (pruebas de una
/// pantalla suelta): nada se oculta y nada se puede cambiar.
class _NoPrivacy extends PrivacyController {
  @override
  bool get enabled => false;
  @override
  Future<void> load() async {}
  @override
  void setHideTotals(bool value) {}
  @override
  void setHideAmounts(bool value) {}
}

/// Reparte el [PrivacyController] a toda la app (también a las hojas y los
/// diálogos, porque se coloca por encima del navegador).
class PrivacyScope extends InheritedNotifier<PrivacyController> {
  const PrivacyScope({
    super.key,
    required PrivacyController controller,
    required super.child,
  }) : super(notifier: controller);

  static final PrivacyController _none = _NoPrivacy();

  /// El controlador vigente; la pantalla se reconstruye cuando cambia.
  static PrivacyController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrivacyScope>()?.notifier ??
      _none;
}
