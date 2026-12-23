import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/sync_protocol.dart';
import 'package:anx_reader/service/translate/index.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('malformed persisted JSON falls back without overwriting stored data',
      () async {
    final syncKey = '${SyncProtocol.values.first.name}Info';
    final damaged = <String, Object>{
      'readStyle': '{',
      syncKey: '[]',
      'windowInfo': '{',
      'aiConfig_test': '[]',
      'readingInfo': '{',
      'translateServiceConfig_deepl': '[]',
      'bgimg': '{',
      'bookTranslationModes': '[1]',
    };
    SharedPreferences.setMockInitialValues(damaged);
    await Prefs().initPrefs();

    expect(Prefs().bookStyle.fontSize, 1.4);
    expect(Prefs().getSyncInfo(SyncProtocol.values.first), isEmpty);
    expect(Prefs().windowInfo.width, 0);
    expect(Prefs().getAiConfig('test'), isEmpty);
    expect(Prefs().readingInfo, isNotNull);
    expect(Prefs().getTranslateServiceConfig(TranslateService.deepl), isNull);
    expect(Prefs().bgimg.path, 'none');
    expect(Prefs().bookTranslationModes, isEmpty);
    for (final entry in damaged.entries) {
      expect(Prefs().prefs.getString(entry.key), entry.value);
    }
  });
}
