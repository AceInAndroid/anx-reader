import 'dart:math' as math;
import 'package:flutter/material.dart';

class LookupPlacement {
  const LookupPlacement(this.rect, {this.useBottomPreview = false});
  final Rect rect;
  final bool useBottomPreview;
}

/// Positions a compact result within the actual reading viewport (or column).
LookupPlacement resolveLookupPlacement({
  required Rect selectionRect,
  required Rect readerRect,
  required Rect safeRect,
  required Size cardSize,
  required Axis writingAxis,
  Rect? selectionColumnRect,
  bool columnUnknown = false,
  Rect? toolbarRect,
}) {
  const margin = 12.0;
  const gap = 10.0;
  final bounds = readerRect.intersect(safeRect).deflate(margin);
  final column = selectionColumnRect?.intersect(bounds) ?? bounds;
  final width = math.min(cardSize.width, column.width);
  final height = math.min(cardSize.height, column.height);
  if (bounds.isEmpty ||
      column.isEmpty ||
      width < 260 ||
      height < 120 ||
      columnUnknown ||
      (selectionColumnRect == null &&
          selectionRect.width > readerRect.width * .55)) {
    return _bottom(selectionColumnRect?.intersect(bounds) ?? bounds, cardSize,
        selectionRect, toolbarRect,
        columnUnknown: columnUnknown);
  }
  final candidates = writingAxis == Axis.horizontal
      ? [
          Offset(
              selectionRect.center.dx - width / 2, selectionRect.bottom + gap),
          Offset(selectionRect.center.dx - width / 2,
              selectionRect.top - height - gap),
        ]
      : [
          Offset(
              selectionRect.right + gap, selectionRect.center.dy - height / 2),
          Offset(selectionRect.left - width - gap,
              selectionRect.center.dy - height / 2),
        ];
  for (final point in candidates) {
    final rect = Rect.fromLTWH(
      point.dx.clamp(column.left, column.right - width).toDouble(),
      point.dy.clamp(column.top, column.bottom - height).toDouble(),
      width,
      height,
    );
    if (!rect.overlaps(selectionRect) &&
        (toolbarRect == null || !rect.overlaps(toolbarRect))) {
      return LookupPlacement(rect);
    }
  }
  return _bottom(selectionColumnRect?.intersect(bounds) ?? bounds, cardSize,
      selectionRect, toolbarRect,
      columnUnknown: columnUnknown);
}

LookupPlacement _bottom(Rect bounds, Size size, Rect selection, Rect? toolbar,
    {bool columnUnknown = false}) {
  if (bounds.isEmpty) {
    return const LookupPlacement(Rect.zero, useBottomPreview: true);
  }
  const gap = 8.0;
  // Reserve the band occupied by the toolbar when it spans the preview width.
  final toolbarInBounds = toolbar?.intersect(bounds);
  final topLimit = math.min(
      selection.top,
      toolbarInBounds == null || toolbarInBounds.isEmpty
          ? selection.top
          : toolbarInBounds.top);
  final bottomLimit = math.max(
      selection.bottom,
      toolbarInBounds == null || toolbarInBounds.isEmpty
          ? selection.bottom
          : toolbarInBounds.bottom);
  final spaceAbove = math.max(0.0, topLimit - bounds.top - gap);
  final spaceBelow = math.max(0.0, bounds.bottom - bottomLimit - gap);
  final below = spaceBelow >= spaceAbove;
  final height = math.min(size.height,
      math.min(bounds.height * .45, below ? spaceBelow : spaceAbove));
  // Unknown pagination: never allow a result card to span two text columns.
  final width = math.min(size.width,
      columnUnknown && bounds.width > 600 ? bounds.width / 2 : bounds.width);
  final left = selection.center.dx < bounds.center.dx
      ? bounds.left
      : bounds.right - width;
  return LookupPlacement(
      Rect.fromLTWH(
          left, below ? bounds.bottom - height : bounds.top, width, height),
      useBottomPreview: true);
}
