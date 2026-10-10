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
}
