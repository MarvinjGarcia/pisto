import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('default debug launch loads generated public configuration', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      return const StringCodec().encodeMessage(
        '{"SUPABASE_URL":"https://example.supabase.co",'
        '"SUPABASE_PUBLISHABLE_KEY":"sb_publishable_test",'
        '"API_BASE_URL":"http://10.0.2.2:3000/api/v1"}',
      );
    });
    addTearDown(() {
      messenger.setMockMessageHandler('flutter/assets', null);
      AppConfig.supabaseUrl = '';
      AppConfig.supabaseKey = '';
    });
    await AppConfig.load();
    expect(AppConfig.configured, isTrue);
    expect(AppConfig.supabaseUrl, 'https://example.supabase.co');
    expect(AppConfig.apiUrl, 'http://10.0.2.2:3000/api/v1');
  });

  test('the iOS simulator reaches the local API through 127.0.0.1', () async {
    final original = AppConfig.apiUrl;
    // Ya configurada: no lee el dart-defines.local.json real del equipo.
    AppConfig.supabaseUrl = 'https://example.supabase.co';
    AppConfig.supabaseKey = 'sb_publishable_test';
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      AppConfig.apiUrl = original;
      AppConfig.supabaseUrl = '';
      AppConfig.supabaseKey = '';
    });

    AppConfig.apiUrl = 'http://10.0.2.2:3001/api/v1';
    await AppConfig.load();
    expect(AppConfig.apiUrl, 'http://10.0.2.2:3001/api/v1');

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await AppConfig.load();
    expect(AppConfig.apiUrl, 'http://127.0.0.1:3001/api/v1');

    AppConfig.apiUrl = 'https://api.example.com/api/v1';
    await AppConfig.load();
    expect(AppConfig.apiUrl, 'https://api.example.com/api/v1');
  });
}
