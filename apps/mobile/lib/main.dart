import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'features/workspaces/workspace_repository.dart';
import 'features/workspaces/workspace_selection.dart';
import 'core/config.dart';
import 'core/mascot/mascot_store.dart';
import 'core/auth/session_controller.dart';
import 'core/auth/secure_session_storage.dart';
import 'core/auth/biometric_lock.dart';
import 'core/auth/phone_unlock.dart';
import 'core/auth/recents_cover.dart';
import 'core/auth/workspace_protection.dart';
import 'core/api/api_client.dart';
import 'core/api/response_snapshot.dart';
import 'core/api/server_warmup.dart';
import 'core/brand/app_icon.dart';
import 'core/brand/pisto_logo.dart';
import 'core/brand/pisto_loading.dart';
import 'core/theme/pisto_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/usage_store.dart';
import 'features/workspaces/finance_repository.dart';
import 'features/inbox/inbox_repository.dart';
import 'features/movements/movement_repository.dart';
import 'features/statistics/statistics_repository.dart';
import 'features/settings/settings_repository.dart';
import 'features/backups/backup_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // El tema va primero (son unas preferencias locales): así la entrada se pinta
  // ya con el tema y la temporada de la persona, sin cambiar a media animación.
  final theme = ThemeController();
  await theme.load();
  // El icono del teléfono sigue la temporada de la app.
  AppIconSync(theme).start();
  // Paint a branded first frame while config and secure session load.
  // No artificial sleep: the real app replaces this as soon as it is ready.
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: pistoTheme(
        Brightness.light,
        palette: theme.paletteFor(Brightness.light),
        inverse: theme.inverseFor(Brightness.light),
        season: theme.season?.id,
      ),
      darkTheme: pistoTheme(
        Brightness.dark,
        palette: theme.paletteFor(Brightness.dark),
        inverse: theme.inverseFor(Brightness.dark),
        season: theme.season?.id,
      ),
      themeMode: theme.mode,
      home: const Scaffold(body: PistoLoadingView()),
    ),
  );
  await AppConfig.load();
  await MascotStore.instance.load();
  // Despertar el servidor ya, mientras carga lo demás y la persona se identifica.
  if (AppConfig.configured) ServerWarmup.instance.start(AppConfig.apiUrl);
  if (!AppConfig.configured) {
    runApp(
      StartupScreen(
        // En una versión instalada no hay IDE: el mensaje de desarrollo no ayuda.
        message: kReleaseMode
            ? 'No pudimos iniciar la app. Vuelve a abrirla o inténtalo más tarde.'
            : 'Falta configurar Supabase. Usa F5 con la configuración «Money Manager · Flutter» en VS Code.',
      ),
    );
    return;
  }
  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureSessionStorage(
          'money-manager.session.${Uri.parse(AppConfig.supabaseUrl).host}',
        ),
      ),
    );
    final auth = SupabaseAuthGateway(
      Supabase.instance.client,
      redirectTo: AppConfig.authRedirectUrl,
    );
    // Lo último que se vio, para abrir sin esperar al servidor.
    final snapshot = ResponseSnapshot.active = ResponseSnapshot();
    await snapshot.bind(auth.userId);
    final api = ApiClient(
      baseUrl: AppConfig.apiUrl,
      auth: auth,
      snapshot: snapshot,
    );
    final biometricLock = BiometricLock(
      gateway: DeviceBiometrics(),
      preferences: const SecureBiometricPreferences(),
    );
    await biometricLock.bind(auth.userId);
    final protection = WorkspaceProtection(
      biometricLock: biometricLock,
      gateway: WorkspaceDeviceAuthentication(),
      preferences: const SecureWorkspaceProtectionPreferences(),
    );
    final recents = RecentsCover(lock: biometricLock, protection: protection);
    unawaited(recents.load());
    unawaited(PhoneUnlock.load());
    runApp(
      MoneyManagerApp(
        session: SessionController(auth),
        snapshot: snapshot,
        biometricLock: biometricLock,
        workspaceProtection: protection,
        recents: recents,
        repository: ApiFinanceRepository(api),
        movements: ApiMovementRepository(api),
        inbox: ApiInboxRepository(api),
        statistics: ApiStatisticsRepository(api),
        settings: ApiSettingsRepository(api),
        backups: ApiBackupRepository(api),
        workspaces: ApiWorkspaceRepository(api),
        workspaceSelection: PrefsWorkspaceSelection(),
        usage: PrefsUsageStore(),
        theme: theme,
      ),
    );
  } catch (_) {
    runApp(
      const StartupScreen(
        message: 'No pudimos iniciar la app. Revisa la configuración y el almacenamiento del dispositivo, y vuelve a abrirla.',
      ),
    );
  }
}

class StartupScreen extends StatelessWidget {
  const StartupScreen({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: pistoTheme(Brightness.light),
    darkTheme: pistoTheme(Brightness.dark),
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PistoLogo(height: 40),
              const SizedBox(height: 24),
              Text(message, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    ),
  );
}
