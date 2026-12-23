// Coordinates returned here are normalized to the WebView, like getPosition().
export function selectionColumnBounds(rects, frame, columnWidth, gap, viewport) {
  if (!rects?.length || !frame || !viewport?.width || !viewport?.height ||
      !Number.isFinite(columnWidth) || columnWidth <= 0 || !Number.isFinite(gap)) return null;
  const pitch = columnWidth + gap;
  if (pitch <= 0) return null;
  let column = null;
  for (const rect of rects) {
    const start = Math.floor((rect.left - frame.left) / pitch);
    const end = Math.floor((rect.right - frame.left - 0.01) / pitch);
    if (start < 0 || start !== end || (column !== null && column !== start)) return null;
    column = start;
  }
  if (column === null) return null;
  const left = frame.left + column * pitch;
  const right = left + columnWidth;
  if (right > frame.right + 1 || left < frame.left - 1) return null;
  return { left: Math.max(0, (viewport.frameLeft + left) / viewport.width), right: Math.min(1, (viewport.frameLeft + right) / viewport.width),
    top: Math.max(0, frame.top / viewport.height), bottom: Math.min(1, frame.bottom / viewport.height) };
}
