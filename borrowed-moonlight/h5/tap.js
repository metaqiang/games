// TapTap H5 injects window.tap before the first script. Browser previews use DOM events.
(() => {
  'use strict';
  const host = globalThis.tap;
  const listeners = new Set();
  let hostHidden = false;
  let pageHidden = false;
  let paused = document.hidden === true;

  function notify(fn) {
    try { fn(paused); } catch (error) { console.error(error); }
  }

  // Native, document and page cache events can overlap in either order.
  // Resume only after the last reason for pausing has cleared.
  function refresh() {
    const next = hostHidden || pageHidden || document.hidden === true;
    if (paused === next) return;
    paused = next;
    listeners.forEach(notify);
  }

  document.addEventListener('visibilitychange', refresh);
  addEventListener('pagehide', () => { pageHidden = true; refresh(); });
  addEventListener('pageshow', () => { pageHidden = false; refresh(); });
  if (typeof host?.onShow === 'function' && typeof host.onHide === 'function') {
    try {
      host.onShow(() => { hostHidden = false; refresh(); });
      host.onHide(() => { hostHidden = true; refresh(); });
    } catch (_) { /* Partial host support. DOM events remain active. */ }
  }

  globalThis.TapBridge = Object.freeze({
    get paused() { return paused; },
    onPauseChange(fn) {
      listeners.add(fn);
      notify(fn);
      return () => listeners.delete(fn);
    }
  });
})();
