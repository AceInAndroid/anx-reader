import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:anx_reader/service/dictionary/english_dictionary.dart';
import 'package:anx_reader/widgets/context_menu/lookup_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({'bottomNavigatorShowVocabulary': false});
    await Prefs().initPrefs();
  });

  testWidgets('dictionary card shows the word and its definition',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
          body: SizedBox(
              width: 340,
              height: 280,
              child: LookupPreview(
                  content: 'reading',
                  mode: LookupMode.dictionary,
                  dictionaryLookup: (_) async => const EnglishDictionaryEntry(
                      definitionEn: 'the activity of reading',
                      partOfSpeech: 'noun'),
                  onModeChanged: (_) {}))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('reading'), findsOneWidget);
    expect(find.text('the activity of reading'), findsOneWidget);
    expect(find.text('noun'), findsOneWidget);
  });
}
