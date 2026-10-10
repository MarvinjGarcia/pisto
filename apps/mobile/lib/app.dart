import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/auth/session_controller.dart';
import 'core/format.dart';
import 'core/usage_store.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/workspaces/finance_repository.dart';
import 'features/workspaces/workspace_shell.dart';
import 'features/movements/movement_repository.dart';
import 'features/statistics/statistics_repository.dart';
import 'features/settings/settings_repository.dart';

class MoneyManagerApp extends StatelessWidget {
  const MoneyManagerApp({
    super.key,
    required this.session,
    required this.repository,
    required this.theme,
    this.movements,
    this.statistics,
    this.settings,
    this.usage,
  });
  final SessionController session;
  final FinanceRepository repository;
  final ThemeController theme;
  final MovementRepository? movements;
  final StatisticsRepository? statistics;
  final SettingsRepository? settings;
  final UsageStore? usage;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([session, theme]),
    builder: (context, _) => MaterialApp(
      key: ValueKey('session:${session.userId}'),
      debugShowCheckedModeBanner: false,
      title: 'Pisto',
      locale: const Locale(appLocale),
      supportedLocales: const [Locale(appLocale)],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: moneyTheme(Brightness.light),
      darkTheme: moneyTheme(Brightness.dark),
      themeMode: theme.mode,
      home: session.userId == null
          ? LoginScreen(auth: session.gateway)
          : WorkspaceShell(
              key: ValueKey(session.userId),
              repository: repository,
              auth: session.gateway,
              theme: theme,
              movements: movements,
              statistics: statistics,
              settings: settings,
              usage: usage,
            ),
    ),
  );
}
