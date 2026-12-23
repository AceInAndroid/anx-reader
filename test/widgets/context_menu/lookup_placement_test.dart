import 'package:anx_reader/widgets/context_menu/lookup_placement.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const reader = Rect.fromLTWH(0, 0, 800, 600);
  const selection = Rect.fromLTWH(80, 200, 40, 20);
  const size = Size(300, 180);

  test('stays in selected column without covering text', () {
    final result = resolveLookupPlacement(
        selectionRect: selection,
        readerRect: reader,
        safeRect: reader,
        cardSize: size,
        writingAxis: Axis.horizontal,
        selectionColumnRect: const Rect.fromLTWH(0, 0, 395, 600));
    expect(result.useBottomPreview, isFalse);
    expect(result.rect.right, lessThanOrEqualTo(395));
    expect(result.rect.overlaps(selection), isFalse);
  });

  test('right column respects the narrowed reading viewport', () {
    const narrowed = Rect.fromLTWH(0, 0, 620, 600);
    const rightColumn = Rect.fromLTWH(310, 0, 310, 600);
    final result = resolveLookupPlacement(
        selectionRect: const Rect.fromLTWH(440, 160, 30, 20),
        readerRect: narrowed,
        safeRect: reader,
        cardSize: size,
        writingAxis: Axis.horizontal,
        selectionColumnRect: rightColumn);
    expect(result.rect.right, lessThanOrEqualTo(narrowed.right));
    expect(result.rect.left, greaterThanOrEqualTo(rightColumn.left));
  });

  test('unknown paginated column falls back even for a short word', () {
    final result = resolveLookupPlacement(
      selectionRect: selection,
      readerRect: reader,
      safeRect: reader,
      cardSize: size,
      writingAxis: Axis.horizontal,
      columnUnknown: true,
    );
    expect(result.useBottomPreview, isTrue);
    expect(result.rect.width, lessThanOrEqualTo(reader.width / 2));
    expect(result.rect.overlaps(selection), isFalse);
  });

  test('narrow column and cross-column selection fall back to bottom', () {
    final narrow = resolveLookupPlacement(
        selectionRect: selection,
        readerRect: reader,
        safeRect: reader,
        cardSize: size,
        writingAxis: Axis.horizontal,
        selectionColumnRect: const Rect.fromLTWH(0, 0, 220, 600));
    expect(narrow.useBottomPreview, isTrue);
    expect(narrow.rect.right, lessThanOrEqualTo(220));
    final crossing = resolveLookupPlacement(
        selectionRect: const Rect.fromLTWH(100, 200, 600, 20),
        readerRect: reader,
        safeRect: reader,
        cardSize: size,
        writingAxis: Axis.horizontal);
    expect(crossing.useBottomPreview, isTrue);
  });

  test('card does not overlap a measured toolbar', () {
    final result = resolveLookupPlacement(
      selectionRect: selection,
      readerRect: reader,
      safeRect: reader,
      cardSize: size,
      writingAxis: Axis.horizontal,
      toolbarRect: const Rect.fromLTWH(0, 225, 350, 70),
    );
    expect(result.rect.overlaps(selection), isFalse);
    expect(result.rect.overlaps(const Rect.fromLTWH(0, 225, 350, 70)), isFalse);
  });

  test('keyboard safe area and vertical selection never leave viewport', () {
    final result = resolveLookupPlacement(
        selectionRect: selection,
        readerRect: reader,
        safeRect: const Rect.fromLTWH(0, 0, 800, 320),
        cardSize: size,
        writingAxis: Axis.vertical);
    expect(result.rect.bottom, lessThanOrEqualTo(320));
    expect(result.rect.right, lessThanOrEqualTo(800));
  });
}
