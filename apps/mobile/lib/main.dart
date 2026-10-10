import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config.dart';
import 'core/auth/session_controller.dart';
import 'core/auth/secure_session_storage.dart';
import 'core/api/api_client.dart';
import 'core/theme/theme_controller.dart';
import 'core/usage_store.dart';
import 'features/workspaces/finance_repository.dart';
import 'features/movements/movement_repository.dart';
import 'features/statistics/statistics_repository.dart';
import 'features/settings/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.load();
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
    final auth = SupabaseAuthGateway(Supabase.instance.client);
    final theme = ThemeController();
    await theme.load();
    final api = ApiClient(baseUrl: AppConfig.apiUrl, auth: auth);
    runApp(
      MoneyManagerApp(
        session: SessionController(auth),
        repository: ApiFinanceRepository(api),
        movements: ApiMovementRepository(api),
        statistics: ApiStatisticsRepository(api),
        settings: ApiSettingsRepository(api),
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
    theme: moneyTheme(Brightness.light),
    darkTheme: moneyTheme(Brightness.dark),
    home: Scaffold(
      appBar: AppBar(title: const Text('Pisto')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, textAlign: TextAlign.center),
        ),
      ),
    ),
  );
}
