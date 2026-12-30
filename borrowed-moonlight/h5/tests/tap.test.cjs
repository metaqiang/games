'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { runInNewContext } = require('node:vm');
const source = readFileSync(join(__dirname, '..', 'tap.js'), 'utf8');

function browser(tap, hidden = false) {
  const events = {};
  const listen = (event, fn) => { events[event] = fn; };
  const document = { hidden, addEventListener: listen };
  const context = { document, addEventListener: listen, tap };
  runInNewContext(source, context);
  const changes = [];
  const api = context.TapBridge;
  const stop = api.onPauseChange(value => changes.push(value));
  function visibility(hidden) {
    document.hidden = hidden;
    events.visibilitychange();
  }
  return { api, events, visibility, changes, stop };
}

test('preview starts in the actual visibility state and supports unsubscribe', () => {
  const { api, visibility, changes, stop } = browser(undefined, true);
  assert.equal(api.paused, true);
  visibility(true);
  visibility(false);
  stop();
  visibility(true);
  assert.equal(api.paused, true);
  assert.deepEqual(changes, [true, false]);
});

test('page cache and document visibility resume only once both are active', () => {
  const { api, events, visibility, changes } = browser();
  visibility(true);
  events.pagehide();
  visibility(false);
  assert.equal(api.paused, true);
  events.pageshow();
  events.pageshow();
  assert.deepEqual(changes, [false, true, false]);
});

test('native and DOM events may arrive in either order without premature resume', () => {
  const host = { onHide(fn) { this.hide = fn; }, onShow(fn) { this.show = fn; } };
  const { api, changes, visibility } = browser(host);
  host.hide();
  host.hide();
  visibility(true);
  host.show();
  assert.equal(api.paused, true);
  visibility(false);
  visibility(true);
  host.hide();
  visibility(false);
  assert.equal(api.paused, true);
  host.show();
  assert.deepEqual(changes, [false, true, false, true, false]);
});

test('partial or throwing host still supports browser pause and resume', () => {
  for (const tap of [{ onHide() {} }, { onShow() { throw Error(); }, onHide() {} }]) {
    const { changes, visibility } = browser(tap);
    visibility(true);
    visibility(false);
    assert.deepEqual(changes, [false, true, false]);
  }
});
