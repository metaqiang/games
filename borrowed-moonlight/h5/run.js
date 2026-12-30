// Store screen inputs, never an untrusted board. Replaying also restores undo
// history and prevents a stale save from injecting impossible tile positions.
(() => {
  'use strict';
  const KEY = 'borrowed-moonlight:h5:v1';
  const PER_ISLAND = 9;
  const MAX_REPLAY = 8192;
  const R = globalThis.Rules;

  function read(storage) {
    try {
      const raw = storage && storage.getItem(KEY);
      if (typeof raw === 'string' && raw.length < 1024 * 1024) {
        const data = JSON.parse(raw);
        if (data && typeof data === 'object' && !Array.isArray(data)) return data;
      }
    } catch (_) { /* Storage can be disabled by the WebView. */ }
    return {};
  }

  class Voyage {
    constructor(book, storage) {
      this._storage = storage;
      this.saveFailed = !storage;
      this._levels = book.levels;
      this._paths = {};
      const saved = read(storage);
      this.muted = saved.muted === true;
      this.still = saved.still === true;
      // IDs are stable even when the mobile campaign reorders the islands.
      this.best = this._levels.map(({id}) => {
        const path = saved.paths?.[id], score = saved.best?.[id];
        if (typeof path === 'string' && path.length <= MAX_REPLAY) this._paths[id] = path;
        return Number.isSafeInteger(score) && score > 0 ? score : 0;
      });
      const i = this._levels.findIndex(l => l.id === saved.level);
      this._retry = this.unlocked(i) && typeof saved.retry === 'string' &&
        saved.retry.length <= MAX_REPLAY ? saved.retry : '';
      this._resume(this.unlocked(i) ? i : 0);
    }

    get solved() { return this.best.filter(Boolean).length; }
    get won() { return R.remaining(this.state) === 0; }
    get canUndo() { return !this.won && (this._history.length > 0 || !!this._retry); }

    unlocked(i) {
      if (!Number.isInteger(i) || i < 0 || i >= this.best.length) return false;
      if (this.best[i]) return true;
      const start = i - i % PER_ISLAND;
      if (start && this.best.slice(start - PER_ISLAND, start).filter(Boolean).length < 5) return false;
      // Finish required lessons in order, then keep two unsolved choices.
      let open = 0;
      for (let j = start; j < i; j++) {
        if (this.best[j]) continue;
        if (j - start < (start ? 3 : 5) || ++open >= 2) return false;
      }
      return true;
    }

    next() {
      for (let d = 1; d <= this.best.length; d++) {
        const i = (this.index + d) % this.best.length;
        if (!this.best[i] && this.unlocked(i)) return i;
      }
      return -1;
    }

    _resume(i) {
      const level = this._levels[i];
      this.index = i;
      this.state = R.init(level);
      this._history = [];
      const path = this._paths[level.id] || '';
      // Preserve the valid prefix if a saved input is no longer legal.
      for (const key of path) {
        if (this.won) break;
        const next = R.step(this.state, key);
        if (!next) break;
        this._history.push(this.state);
        this.state = next;
      }
      this._paths[level.id] = path.slice(0, this._history.length);
      this._recordWin();
    }

    _recordWin() {
      if (!this.won) return;
      this._retry = '';
      const n = this.state.steps, previous = this.best[this.index];
      this.best[this.index] = previous ? Math.min(previous, n) : n;
    }

    open(i) {
      if (!this.unlocked(i)) return false;
      // A recorded best can coexist with an unfinished attempt. Clear the
      // winning path only when leaving its result sheet, not on every visit.
      if (this.won) delete this._paths[this._levels[this.index].id];
      if (i !== this.index) this._retry = '';
      this._resume(i);
      this.save();
      return true;
    }

    reset() {
      const id = this._levels[this.index].id;
      if (!this.won && this._paths[id]) this._retry = this._paths[id];
      delete this._paths[id];
      return this.open(this.index);
    }

    play(screenKey) {
      if (this.won) return {error: '本关已通过'};
      const op = R.command(this.state, screenKey);
      if (op.error) return op;
      this._history.push(this.state);
      this.state = op.state;
      this._paths[this._levels[this.index].id] += screenKey;
      this._recordWin();
      this.save();
      return op;
    }

    undo() {
      if (!this.canUndo) return false;
      const id = this._levels[this.index].id;
      if (this._history.length) {
        this.state = this._history.pop();
        this._paths[id] = this._paths[id].slice(0, -1);
      } else {
        this._paths[id] = this._retry;
        this._retry = '';
        this._resume(this.index);
      }
      this.save();
      return true;
    }

    save() {
      if (!this._storage) return false;
      const paths = {}, best = {};
      this._levels.forEach(({id}, i) => {
        if (this.best[i]) best[id] = this.best[i];
        if (this._paths[id]) paths[id] = this._paths[id];
      });
      try {
        this._storage.setItem(KEY, JSON.stringify({
          level: this._levels[this.index].id, paths, best, retry: this._retry || undefined,
          muted: this.muted, still: this.still
        }));
        this.saveFailed = false;
        return true;
      } catch (_) {
        this.saveFailed = true;
        return false; // Quota denied. Keep all live progress in memory.
      }
    }
  }

  globalThis.Voyage = Voyage;
})();
