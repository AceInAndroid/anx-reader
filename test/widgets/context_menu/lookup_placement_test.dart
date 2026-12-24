import 'package:anx_reader/widgets/context_menu/lookup_placement.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const reader = Rect.fromLTWH(0, 0, 400, 800);
  LookupPlacement place(Rect selection,
          {Rect? toolbar,
          Rect? safe,
          Rect? viewport,
          Rect? column,
          bool unknown = false}) =>
      resolveLookupPlacement(
          selectionRect: selection,
          readerRect: viewport ?? reader,
          safeRect: safe ?? viewport ?? reader,
          toolbarRect: toolbar,
          selectionColumnRect: column,
          columnUnknown: unknown);

  test('upper half uses all space below', () {
    final p = place(const Rect.fromLTWH(80, 200, 40, 20));
    expect(p.direction, LookupDirection.below);
    expect(p.rect, const Rect.fromLTRB(12, 230, 388, 788));
  });
  test('lower half uses all space above', () {
    final p = place(const Rect.fromLTWH(80, 600, 40, 20));
    expect(p.direction, LookupDirection.above);
    expect(p.rect, const Rect.fromLTRB(12, 12, 388, 590));
  });
  test('middle and multiline center choose above', () {
    expect(place(const Rect.fromLTWH(80, 390, 40, 20)).direction,
        LookupDirection.above);
    expect(place(const Rect.fromLTWH(80, 350, 100, 120)).rect.bottom, 340);
  });
  test('known column stays inside column', () {
    final p = place(const Rect.fromLTWH(450, 200, 40, 20),
        viewport: const Rect.fromLTWH(0, 0, 800, 800),
        column: const Rect.fromLTWH(400, 0, 400, 800));
    expect(p.rect.left, 400);
    expect(p.rect.right, 788);
  });
  test('single-column tablet is not capped at 360', () {
    expect(
        place(const Rect.fromLTWH(80, 200, 40, 20),
                viewport: const Rect.fromLTWH(0, 0, 1024, 1000))
            .rect
            .width,
        1000);
  });
  test('unknown columns use conservative half width on selected side', () {
    const viewport = Rect.fromLTWH(0, 0, 800, 800);
    final left = place(const Rect.fromLTWH(80, 200, 40, 20),
        viewport: viewport, unknown: true);
    final right = place(const Rect.fromLTWH(680, 200, 40, 20),
        viewport: viewport, unknown: true);
    expect(left.rect.width, 388);
    expect(left.rect.left, 12);
    expect(right.rect.right, 788);
  });
  test('measured toolbar blocks below and above', () {
    expect(
        place(const Rect.fromLTWH(80, 200, 40, 20),
                toolbar: const Rect.fromLTWH(20, 230, 360, 60))
            .rect
            .top,
        300);
    expect(
        place(const Rect.fromLTWH(80, 600, 40, 20),
                toolbar: const Rect.fromLTWH(20, 520, 360, 70))
            .rect
            .bottom,
        510);
  });
  test('docked e-ink toolbar preserves the interval before it', () {
    final p = place(const Rect.fromLTWH(80, 100, 40, 20),
      toolbar: const Rect.fromLTWH(20, 700, 360, 90));
    expect(p.direction, LookupDirection.below);
    expect(p.rect, const Rect.fromLTRB(12, 130, 388, 690));
  });

  test('keyboard changes midpoint and clips available region', () {
    final p = place(const Rect.fromLTWH(80, 300, 40, 20),
        safe: const Rect.fromLTWH(0, 0, 400, 500));
    expect(p.direction, LookupDirection.above);
    expect(p.rect.bottom, 290);
  });
  test('offset split reader never leaks into adjacent layout', () {
    const viewport = Rect.fromLTWH(100, 60, 500, 700);
    final p = place(const Rect.fromLTWH(150, 200, 40, 20), viewport: viewport);
    expect(viewport.deflate(12).contains(p.rect.topLeft), isTrue);
    expect(p.rect.right, 588);
    expect(p.rect.bottom, 748);
  });
  test('empty invalid and insufficient regions hide the result', () {
    expect(place(Rect.zero).rect.isEmpty, isTrue);
    expect(place(reader).rect.isEmpty, isTrue);
    expect(
        place(const Rect.fromLTWH(80, 80, 20, 20),
                viewport: const Rect.fromLTWH(0, 0, 200, 180))
            .rect
            .isEmpty,
        isTrue);
    expect(
        place(const Rect.fromLTWH(80, 200, 40, 20), viewport: Rect.zero)
            .rect
            .isEmpty,
        isTrue);
  });
}
