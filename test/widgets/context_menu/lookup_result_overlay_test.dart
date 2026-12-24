import 'package:anx_reader/widgets/context_menu/lookup_result_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester,
      {double toolbarHeight = 48,
      double selectionTop = 200,
      double resultHeight = 100,
      double keyboard = 0,
      VoidCallback? background}) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(
                size: const Size(400, 800),
                viewInsets: EdgeInsets.only(bottom: keyboard)),
            child: Stack(fit: StackFit.expand, children: [
              GestureDetector(
                  onTap: background,
                  behavior: HitTestBehavior.opaque,
                  child: const ColoredBox(color: Colors.white)),
              LookupResultOverlay(
                  readerRect: const Rect.fromLTWH(0, 0, 400, 800),
                  selectionRect: Rect.fromLTWH(80, selectionTop, 40, 20),
                  toolbar: Positioned(
                      left: 20,
                      top: selectionTop + 30,
                      width: 360,
                      child: SizedBox(
                          height: toolbarHeight,
                          child: const ColoredBox(color: Colors.blue))),
                  result: SizedBox(
                      key: const ValueKey('result'),
                      height: resultHeight,
                      child: const ColoredBox(color: Colors.green))),
            ]))));
    await tester.pumpAndSettle();
  }

  testWidgets('externally measured toolbar updates through listenable wrapper',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();
    final height = ValueNotifier<double>(48);
    addTearDown(height.dispose);
    await tester.pumpWidget(MaterialApp(
        home: LookupResultOverlay(
            readerRect: const Rect.fromLTWH(0, 0, 400, 800),
            selectionRect: const Rect.fromLTWH(80, 200, 40, 20),
            toolbarMeasureKey: key,
            toolbar: ValueListenableBuilder<double>(
                valueListenable: height,
                builder: (_, value, __) => Positioned(
                    left: 20,
                    top: 230,
                    width: 360,
                    child: SizeChangedLayoutNotifier(
                        child: SizedBox(
                            key: key,
                            height: value,
                            child: const ColoredBox(color: Colors.blue))))),
            result: const SizedBox(key: ValueKey('result'), height: 100))));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('result'))).top, 288);
    height.value = 112;
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('result'))).top, 352);
    expect(tester.takeException(), isNull);
  });
  testWidgets('measured toolbar changes placement with its real height',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester);
    expect(tester.getRect(find.byKey(const ValueKey('result'))).top, 288);
    await pump(tester, toolbarHeight: 112);
    expect(tester.getRect(find.byKey(const ValueKey('result'))).top, 352);
    expect(tester.takeException(), isNull);
  });
  testWidgets('short content anchors above lower half selection',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester, selectionTop: 600);
    final rect = tester.getRect(find.byKey(const ValueKey('result')));
    expect(rect.bottom, 590);
    expect(rect.height, 100);
  });
  testWidgets('long result uses space beyond old 290 height limit',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester, resultHeight: 2000);
    expect(tester.getSize(find.byKey(const ValueKey('result'))).height, 500);
    expect(tester.takeException(), isNull);
  });
  testWidgets('keyboard recalculates direction without covering layout',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester, selectionTop: 300, keyboard: 300);
    expect(tester.getRect(find.byKey(const ValueKey('result'))).bottom, 290);
  });
  testWidgets('insufficient space keeps toolbar but hides result',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester, selectionTop: 200, toolbarHeight: 500);
    expect(find.byKey(const ValueKey('result')), findsNothing);
    expect(find.byType(ColoredBox), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening result hides toolbar and frees its layout space',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
        home: LookupResultOverlay(
            readerRect: Rect.fromLTWH(0, 0, 400, 800),
            selectionRect: Rect.fromLTWH(80, 200, 40, 20),
            toolbarVisible: false,
            toolbar: Positioned(
                left: 20, top: 230, width: 360, child: Text('toolbar action')),
            result: SizedBox(key: ValueKey('result'), height: 100))));
    await tester.pumpAndSettle();
    expect(find.text('toolbar action'), findsNothing);
    expect(tester.getRect(find.byKey(const ValueKey('result'))).top, 230);
    expect(tester.takeException(), isNull);
  });

  testWidgets('outside result and toolbar touches reach background',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var taps = 0;
    await pump(tester, background: () => taps++);
    await tester.tapAt(const Offset(200, 100));
    expect(taps, 1);
  });
}
