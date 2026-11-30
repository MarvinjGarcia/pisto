import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../theme/season_calendar.dart';
import '../theme/theme_controller.dart';

/// Un cambio del icono del launcher: desde [at] (inicio del día, hora local) se
/// ve el de la temporada [icon], o el de la marca base si es null.
typedef AppIconChange = ({DateTime at, String? icon});

/// Los cambios de icono a partir de [now] para el ajuste de temporada de
/// Apariencia: el primero es el de hoy y los demás, el día en que empieza o
/// termina cada temporada durante [days] días. Sin «auto», un solo icono fijo.
List<AppIconChange> appIconPlan(
  String seasonSetting,
  DateTime now, {
  int days = 400,
}) {
  final today = DateTime(now.year, now.month, now.day);
  if (seasonSetting == ThemeController.seasonNone) {
    return [(at: today, icon: null)];
  }
  if (seasonSetting != ThemeController.seasonAuto) {
    return [(at: today, icon: seasonSetting)];
  }
  var current = activeSeason(today)?.id;
  final plan = <AppIconChange>[(at: today, icon: current)];
  for (var i = 1; i <= days; i++) {
    // Por fecha y no sumando horas: así el cambio de horario no corre el día.
    final day = DateTime(today.year, today.month, today.day + i);
    final id = activeSeason(day)?.id;
    if (id != current) {
      plan.add((at: day, icon: id));
      current = id;
    }
  }
  return plan;
}

/// Lleva la temporada de la app al icono del teléfono (solo Android; ver
/// `AppIconSwitcher.kt`). Manda el plan al abrir y cada vez que cambia el ajuste
/// de temporada; Android lo aplica al salir de la app y en la fecha de cada
/// cambio, aunque la app no se abra.
class AppIconSync {
  AppIconSync(
    this.theme, {
    MethodChannel? channel,
    DateTime Function()? clock,
    bool? enabled,
  }) : _channel = channel ?? const MethodChannel('pisto/app_icon'),
       _clock = clock ?? DateTime.now,
       _enabled =
           enabled ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final ThemeController theme;
  final MethodChannel _channel;
  final DateTime Function() _clock;
  final bool _enabled;
  String? _sent;

  void start() {
    if (!_enabled) return;
    theme.addListener(sync);
    sync();
  }

  void dispose() => theme.removeListener(sync);

  /// Manda el plan si cambió (el tema avisa también por otros ajustes).
  Future<void> sync() async {
    if (!_enabled) return;
    final plan = jsonEncode([
      for (final change in appIconPlan(theme.seasonSetting, _clock()))
        {'at': change.at.millisecondsSinceEpoch, 'icon': change.icon ?? ''},
    ]);
    if (plan == _sent) return;
    _sent = plan;
    try {
      await _channel.invokeMethod<void>('plan', plan);
    } on MissingPluginException {
      /* Sin el lado nativo (pruebas, otra plataforma): el icono no cambia. */
    } on PlatformException {
      _sent = null; // Se reintenta en el próximo cambio.
    }
  }
}
