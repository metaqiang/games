// Store screen inputs, never an untrusted board. Replaying also restores undo
// history and prevents a stale save from injecting impossible tile positions.
(() => {
  'use strict';
  const KEY = 'borrowed-moonlight:h5:v1';
  const PER_ISLAND = 9, MAIN = 81;
  const MAX_REPLAY = 8192;
  const R = globalThis.Rules;
  const START_REVISION = 3;
  // Stable IDs, not chart indices. Return the cat to the former starting
  // tile before replaying a nonempty old walk on the revised echo islands.
  function migrate(saved,level,path){
    const {id}=level;
    if(!path||saved.starts>=START_REVISION)return path;
    // These four boards have new terrain. Preserve their earned lamps, but
    // never replay their previous routes or reset backups on the new maps.
    if([38,40,66,73].includes(id))return '';
    if(saved.starts>=2||![3,25,26,45,47,50].includes(id))return path;
    const prefix=id===45?'RRD':id===47?'LLLD':'';
    const keys=(prefix+path).slice(0,MAX_REPLAY);
    // Preserve an existing win sheet. Never grant a first clear merely
    // because a flame, ledge or spawn changed underneath an older input.
    if(saved.best?.[id]>0)return keys;
    let state=R.init(level);
    for(let i=0;i<keys.length;i++){
      state=R.step(state,keys[i]);
      if(!state||!R.remaining(state))return keys.slice(0,i);
    }
    return keys;
  }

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
      this._rescues = book.rescues || {};
      const saved = read(storage);
      this.muted = saved.muted === true;
      this.still = typeof saved.still === 'boolean' ? saved.still :
        !!globalThis.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
      // The UI uses consecutive chart numbers. Disk keys stay split so an
      // existing visit, best score or reset can still be replayed by board ID.
      const score = n => Number.isSafeInteger(n) && n > 0 ? n : 0;
      const path = s => typeof s === 'string' && s.length <= MAX_REPLAY ? s : '';
      this.best = this._levels.map(({id},i) => score((i < MAIN ? saved.best : saved.moonBest)?.[id]));
      this._paths = this._levels.map((level,i) => i < MAIN ?
        migrate(saved,level,path(saved.paths?.[level.id])) : path(saved.moonPaths?.[level.id]).match(/^[UDLRQE]*/)[0]);
      const current = this._levels.findIndex(({id},i) => id === saved.level && (i >= MAIN) === (saved.moonrise === true));
      const original = this._levels.findIndex(({id}) => id === saved.level);
      this._retry = [original < 0 ? '' : migrate(saved,this._levels[original],path(saved.retry)), path(saved.moonRetry).match(/^[UDLRQE]*/)[0]];
      // A legacy visit with no moves still grants the entire island and all
      // earlier stops. Remember it when the player later resets or leaves.
      this._passage = Number.isInteger(saved.passage) && saved.passage >= 1 && saved.passage <= 3 ? saved.passage : 0;
      for(let i=MAIN;i<this._levels.length;i++){
        if(i===current||this.best[i]||this._paths[i]||(saved.level===this._levels[i].id&&this._retry[1])){
          this._passage=Math.max(this._passage,1+Math.floor((i-MAIN)/PER_ISLAND));
        }
      }
      const resume = this.unlocked(current) ? current : this.unlocked(original) ? original : 0;
      if(this._levels[resume].id!==saved.level)this._retry=['',''];
      this._paths = this._paths.map((p, i) => i === resume ? p : '');
      this._resume(resume);
    }

    get level() { return this._levels[this.index]; }
    get record() { return this.best[this.index]; }
    get solved() { return this.best.slice(0,MAIN).filter(Boolean).length; }
    get won() { return R.remaining(this.state) === 0; }
    get canUndo() { return !this.won && (this._history.length > 0 || !!this._retry[Number(this.index>=MAIN)]); }
    lamps(chapter) { return this.best.slice(chapter*PER_ISLAND,(chapter+1)*PER_ISLAND).filter(Boolean).length; }
    get visibleIslands() { return this._levels.length / PER_ISLAND; }

    // A hint is opt-in. Only a move recorded as entering a proven dead end
    // qualifies, never a state merely missing from the route database.
    rescueDistance() {
      const key=(this.index>=MAIN?'+':'')+this.level.id;
      if(this.won||!this._history.length||!this._rescues[key])return 0;
      if(this._crossings?.key!==key)this._crossings={key,moves:JSON.parse(this._rescues[key])};
      for(let i=this._history.length-1;i>=0;i--){
        const prior=this._history[i], turns=this._crossings.moves[R.positionKey(prior)];
        if(turns?.includes(R.toWorld(prior,this._paths[this.index][i])))return this._history.length-i;
      }
      return 0;
    }

    rescue(distance) {
      if(!distance||distance!==this.rescueDistance())return false;
      const keep=this._history.length-distance;
      this.state=this._history[keep];
      this._history.length=keep;
      this._paths[this.index]=this._paths[this.index].slice(0,keep);
      this.save();
      return true;
    }

    unlocked(i) {
      if (!Number.isInteger(i) || i < 0 || i >= this.best.length) return false;
      if (i >= MAIN) {
        const island=Math.floor((i-MAIN)/PER_ISLAND);
        if (this._passage > island) return true;
        if (!island) return !!this.best[MAIN-1];
        return this.unlocked(MAIN+(island-1)*PER_ISLAND) && this.lamps(MAIN/PER_ISLAND+island-1)>=3;
      }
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
      // Only the finale hands off to the outer sea. A return trip to the
      // main campaign continues to suggest unfinished main islands.
      if(this.index>=MAIN-1){
        if(this.index>=MAIN){
          // Picking the last card first should still offer a local next
          // stop alongside the new crossing earned at three lamps.
          const start=this.index-this.index%PER_ISLAND;
          for(let d=1;d<PER_ISLAND;d++){
            const i=start+(this.index+d)%PER_ISLAND;
            if(!this.best[i])return i;
          }
        }
        const total=this.best.length-MAIN;
        for(let d=1;d<=total;d++){
          const i=MAIN+(this.index-MAIN+d)%total;
          if(!this.best[i]&&this.unlocked(i))return i;
        }
        if(this.index>=MAIN)return -1;
      }
      for(let d=1;d<=MAIN;d++){
        const i=(this.index+d)%MAIN;
        if(!this.best[i]&&this.unlocked(i))return i;
      }
      return -1;
    }

    _resume(i) {
      this.index = i;
      const level = this.level;
      this.state = R.init(level);
      this._history = [];
      const path = this._paths[this.index] || '';
      // Preserve the valid prefix if a saved input is no longer legal.
      for (const key of path) {
        if (this.won) break;
        const next = R.step(this.state, key);
        if (!next) break;
        this._history.push(this.state);
        this.state = next;
      }
      this._paths[this.index] = path.slice(0, this._history.length);
      this._recordWin();
    }

    _recordWin() {
      if (!this.won) return;
      this._retry[Number(this.index>=MAIN)] = '';
      const n = this.state.steps, previous = this.record;
      this.best[this.index] = previous ? Math.min(previous, n) : n;
    }

    _start(i, keepRetry = false) {
      this.index = i;
      this.state = R.init(this.level);
      this._history = [];
      this._paths.fill('');
      if (!keepRetry) this._retry = ['', ''];
      this.save();
      return true;
    }

    open(i) {
      if (!this.unlocked(i)) return false;
      return this._start(i, false);
    }

    reset() {
      if (!this.won && this._paths[this.index]) this._retry[Number(this.index>=MAIN)] = this._paths[this.index];
      return this._start(this.index, true);
    }

    play(screenKey) {
      if (this.won) return {error: '本关已通过'};
      const op = R.command(this.state, screenKey);
      if (op.error) return op;
      this._history.push(this.state);
      this.state = op.state;
      this._paths[this.index] += screenKey;
      this._recordWin();
      this.save();
      return op;
    }

    undo() {
      if (!this.canUndo) return false;
      if (this._history.length) {
        this.state = this._history.pop();
        this._paths[this.index] = this._paths[this.index].slice(0, -1);
      } else {
        this._paths[this.index] = this._retry[Number(this.index>=MAIN)];
        this._retry[Number(this.index>=MAIN)] = '';
        this._resume(this.index);
      }
      this.save();
      return true;
    }

    save() {
      if (!this._storage) return false;
      const paths = {}, best = {}, moonBest = {}, moonPaths = {};
      this._levels.forEach(({id}, i) => {
        if (this.best[i]) (i < MAIN ? best : moonBest)[id] = this.best[i];
      });
      if (this._paths[this.index]) (this.index < MAIN ? paths : moonPaths)[this.level.id] = this._paths[this.index];
      try {
        this._storage.setItem(KEY, JSON.stringify({
          starts: START_REVISION, level: this.level.id, paths, best, retry: this._retry[0] || undefined,
          moonrise: this.index>=MAIN, moonPaths, moonBest, moonRetry: this._retry[1] || undefined,
          passage: this._passage || undefined,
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
