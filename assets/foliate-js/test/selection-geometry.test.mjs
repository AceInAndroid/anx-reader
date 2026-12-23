import test from 'node:test';
import assert from 'node:assert/strict';
import { selectionColumnBounds } from '../src/selection-geometry.js';
const frame = { left: 0, right: 800, top: 0, bottom: 600 };
const viewport = { width: 800, height: 600, frameLeft: 0 };

test('selection in either column maps to the actual column', () => {
  assert.deepEqual(selectionColumnBounds([{ left: 50, right: 80 }], frame, 390, 20, viewport),
    { left: 0, right: .4875, top: 0, bottom: 1 });
  assert.deepEqual(selectionColumnBounds([{ left: 450, right: 500 }], frame, 390, 20, viewport),
    { left: .5125, right: 1, top: 0, bottom: 1 });
});
test('offset iframe keeps column coordinates in WebView space', () => {
  const result = selectionColumnBounds([{ left: 30, right: 60 }],
    { left: 0, right: 380, top: 40, bottom: 640 }, 380, 20,
    { width: 800, height: 700, frameLeft: 120 });
  assert.deepEqual(result, {left: .15, right: .625, top: 40 / 700, bottom: 640 / 700});
});
test('cross-column and unknown geometry do not guess a column', () => {
  assert.equal(selectionColumnBounds([{left: 380, right: 430}], frame, 390, 20, viewport), null);
  assert.equal(selectionColumnBounds([{left: 30, right: 60}], frame, NaN, 20, viewport), null);
});
