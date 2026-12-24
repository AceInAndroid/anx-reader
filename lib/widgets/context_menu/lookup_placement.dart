import 'dart:math' as math;
import 'package:flutter/material.dart';

enum LookupDirection { above, below }

class LookupPlacement {
  const LookupPlacement(this.rect, {required this.direction});

  /// Maximum available region, not a forced content height.
  final Rect rect;
  final LookupDirection direction;
}

LookupPlacement resolveLookupPlacement({
  required Rect selectionRect,
  required Rect readerRect,
  required Rect safeRect,
  Rect? selectionColumnRect,
  bool columnUnknown = false,
  Rect? toolbarRect,
}) {
  final intersection = readerRect.intersect(safeRect);
  final bounds = intersection.deflate(12);
  final direction =
      !bounds.isEmpty && selectionRect.center.dy >= bounds.center.dy
          ? LookupDirection.above
          : LookupDirection.below;
  LookupPlacement empty() => LookupPlacement(Rect.zero, direction: direction);
  if (!bounds.isFinite ||
      bounds.isEmpty ||
      !selectionRect.isFinite ||
      selectionRect.isEmpty ||
      !selectionRect.overlaps(intersection)) {
    return empty();
  }
  final column = selectionColumnRect?.intersect(bounds) ?? bounds;
  if (column.isEmpty || !column.isFinite) return empty();
  final width =
      columnUnknown && column.width > 600 ? column.width / 2 : column.width;
  final left = selectionRect.center.dx < column.center.dx
      ? column.left
      : column.right - width;
  var top = column.top;
  var bottom = column.bottom;
  if (direction == LookupDirection.above) {
    bottom = math.min(bottom, selectionRect.top - 10);
  } else {
    top = math.max(top, selectionRect.bottom + 10);
  }
  if (toolbarRect != null &&
      !toolbarRect.isEmpty &&
      toolbarRect.left < left + width &&
      toolbarRect.right > left) {
    if (toolbarRect.top < bottom && toolbarRect.bottom > top) {
      final beforeEnd = math.min(bottom, toolbarRect.top - 10);
      final afterStart = math.max(top, toolbarRect.bottom + 10);
      // A docked e-ink toolbar may be at the far screen edge. Keep the
      // larger unobstructed interval on the requested side of the word.
      if (beforeEnd - top >= bottom - afterStart) {
        bottom = beforeEnd;
      } else {
        top = afterStart;
      }
    }
  }
  if (bottom - top < 96) return empty();
  return LookupPlacement(Rect.fromLTRB(left, top, left + width, bottom),
      direction: direction);
}
