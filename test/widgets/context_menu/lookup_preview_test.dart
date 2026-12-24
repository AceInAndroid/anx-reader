import 'dart:async';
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
    SharedPreferences.setMockInitialValues(
        {'bottomNavigatorShowVocabulary': false});
    await Prefs().initPrefs();
  });

  testWidgets('close invokes callback and short content shrinks',
      (tester) async {
    var closed = 0;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
          body: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: 376, maxHeight: 558),
                  child: LookupPreview(
                      content: 'reading',
                      mode: LookupMode.dictionary,
                      onClose: () => closed++,
                      onModeChanged: (_) {},
                      dictionaryLookup: (_) async =>
                          const EnglishDictionaryEntry(
                              definitionEn: 'definition'))))),
    ));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const ValueKey('lookup-shell'))).height,
        lessThan(558));
    final close = find.byKey(const ValueKey('lookup-close'));
    expect(tester.getSize(close).width, greaterThanOrEqualTo(48));
    await tester.tap(close);
    expect(closed, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text and long definitions scroll without losing header',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
                body: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                        width: 320,
                        height: 500,
                        child: LookupPreview(
                            content: 'reading',
                            mode: LookupMode.dictionary,
                            onClose: () {},
                            onModeChanged: (_) {},
                            dictionaryLookup: (_) async => EnglishDictionaryEntry(
                                definitionEn:
                                    '${List.filled(20, 'A long dictionary definition.').join(' ')} END'))))))));
    await tester.pumpAndSettle();
    final before = tester.getRect(find.byKey(const ValueKey('lookup-header')));
    await tester.drag(find.byKey(const ValueKey('lookup-body-scroll')),
        const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('lookup-header'))), before);
    expect(find.byKey(const ValueKey('lookup-close')).hitTestable(),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('resize does not repeat lookup and small height remains closable',
      (tester) async {
    var calls = 0;
    Future<EnglishDictionaryEntry?> lookup(String _) async {
      calls++;
      return const EnglishDictionaryEntry(definitionEn: 'Definition');
    }

    Future<void> pump(double height) => tester.pumpWidget(MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
            body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                    width: 320,
                    height: height,
                    child: LookupPreview(
                        content: 'reading',
                        mode: LookupMode.dictionary,
                        dictionaryLookup: lookup,
                        onClose: () {},
                        onModeChanged: (_) {}))))));
    await pump(500);
    await tester.pumpAndSettle();
    await pump(96);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byKey(const ValueKey('lookup-close')).hitTestable(),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final ink in [false, true]) {
    testWidgets('shell has correct ${ink ? 'eink' : 'dark'} borders',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'themeMode': ink ? 'eInk' : 'dark',
        'bottomNavigatorShowVocabulary': false
      });
      await Prefs().initPrefs();
      if (ink) Prefs().eInkMode = true;
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData.dark(),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
              body: SizedBox(
                  width: 340,
                  height: 300,
                  child: LookupPreview(
                      content: 'reading',
                      mode: LookupMode.dictionary,
                      dictionaryLookup: (_) async =>
                          const EnglishDictionaryEntry(
                              definitionEn: 'Definition'),
                      onModeChanged: (_) {})))));
      await tester.pumpAndSettle();
      final shell =
          tester.widget<Material>(find.byKey(const ValueKey('lookup-shell')));
      expect(shell.elevation, ink ? 0 : 4);
      expect((shell.shape as RoundedRectangleBorder).side.width, ink ? 1.5 : 1);
      if (ink) expect(shell.color, Colors.white);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('older async result cannot replace a newer word', (tester) async {
    final old = Completer<EnglishDictionaryEntry?>();
    Future<EnglishDictionaryEntry?> lookup(String word) => word == 'reading'
        ? old.future
        : Future.value(
            const EnglishDictionaryEntry(definitionEn: 'NEW DEFINITION'));
    Future<void> pump(String word) => tester.pumpWidget(MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
            body: SizedBox(
                width: 340,
                height: 400,
                child: LookupPreview(
                    content: word,
                    mode: LookupMode.dictionary,
                    dictionaryLookup: lookup,
                    onModeChanged: (_) {})))));
    await pump('reading');
    await tester.pump();
    await pump('writing');
    await tester.pumpAndSettle();
    old.complete(const EnglishDictionaryEntry(definitionEn: 'OLD DEFINITION'));
    await tester.pumpAndSettle();
    expect(find.text('NEW DEFINITION'), findsOneWidget);
    expect(find.text('OLD DEFINITION'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dispose safely ignores an outstanding dictionary result',
      (tester) async {
    final pending = Completer<EnglishDictionaryEntry?>();
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
            body: SizedBox(
                width: 340,
                height: 400,
                child: LookupPreview(
                    content: 'reading',
                    mode: LookupMode.dictionary,
                    dictionaryLookup: (_) => pending.future,
                    onModeChanged: (_) {})))));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    pending
        .complete(const EnglishDictionaryEntry(definitionEn: 'Old definition'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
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
