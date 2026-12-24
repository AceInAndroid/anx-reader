import 'package:anx_reader/widgets/context_menu/context_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SelectionBubblePlacement place(Rect anchor, {double width = 900}) =>
      computeSelectionBubblePlacement(
          anchorRect: anchor,
          viewportOrigin: Offset.zero,
          viewportSize: Size(width, 1200),
          screenSize: Size(width, 1200),
          safePadding: EdgeInsets.zero,
          keyboardHeight: 0,
          estimatedHeight: 140,
          eInkMode: true,
          dockAtTop: false,
          usesMouse: false);
  test('eink toolbar sits immediately below upper selection', () {
    final p = place(const Rect.fromLTRB(.2, .2, .3, .23));
    expect(p.top, closeTo(286, .001));
    expect(p.bottom, isNull);
  });
  test('eink toolbar flips above lower selection when bottom is full', () {
    final p = place(const Rect.fromLTRB(.2, .90, .3, .94));
    expect(p.top, closeTo(930, .001));
    expect(p.bottom, isNull);
  });
  test('narrow viewport does not force a 240px toolbar width', () {
    expect(place(const Rect.fromLTRB(.2, .2, .3, .23), width: 200).width, 184);
  });
}
