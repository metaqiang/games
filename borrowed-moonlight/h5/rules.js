// Browser port of game/scripts/core/puzzle_engine.gd. Cells and events stay in
// board coordinates (y * width + x); only command/step take screen directions.
(() => {
  'use strict';
  const DIRS = 'URDL', DX = [0, 1, 0, -1], DY = [-1, 0, 1, 0];
  const ROOM_STRIDE = 128;
  const reverse = d => (d + 2) % 4;

  function room(rows, level = {}) {
    const s = rows.join(''), cells = [...s], w = rows[0].length;
    if (cells.length >= ROOM_STRIDE) throw new RangeError('Room cell count must be < 128');
    const indices = c => cells.map((ch, i) => ch === c ? i : -1).filter(i => i >= 0);
    const c = cells.map(ch => ch === '#' ? -2 : '~&'.includes(ch) ? -1 : ch === '1' ? 1 : 0);
    const heights = (level.relief || []).join(''), frost = level.ice || [];
    const ice = s.includes('I') || frost.length ? cells.map((ch, i) => ch === 'I' || frost.includes(i)) : [];
    return {
      w, h: rows.length, p: s.search(/[@&]/), b: s.indexOf('B'), bomb: s.indexOf('!'),
      gold: s.indexOf('G'), mirror: s.indexOf('M'), echo: s.indexOf('T'), pending: -1, face: 1,
      gaps: level.map ? indices('=') : [], bridge: -1, trace: [], trait: level.light || '',
      c, dye: c.map(value => value === -1), portals: level.rings ? level.rings.slice() : indices('O'),
      ice, moon: (level.moon || []).filter(i => ice[i]), breached: false, z: cells.map((_, i) => +heights[i] || 0)
    };
  }

  function init(level) {
    const outer = room(level.map, level), worlds = [outer], doors = [], gates = {};
    if (level.inside && level.inside.length) {
      const inner = room(level.inside);
      worlds.push(inner);
      for (const key of level.door || '') {
        const d = DIRS.indexOf(key);
        if (d < 0 || doors.includes(d)) continue;
        doors.push(d);
        gates[d] = ((inner.c.length - 1) >> 1) + DX[d] * ((inner.w - 1) >> 1)
          + DY[d] * inner.w * ((inner.h - 1) >> 1);
      }
    }
    const door = doors.length ? doors[0] : -1;
    const g = {
      view: 0, layer: 0, drive: worlds.length > 1, has_relief: outer.z.some(Boolean),
      worlds, doors, gates, door, gate: door < 0 ? -1 : gates[door], steps: 0, pushes: 0, chain: 0, best: 0
    };
    updateBridge(g);
    return pulse(g).state;
  }

  // Static arrays are shared. Explosions clone the height field before editing.
  function copy(g) {
    return {...g, worlds: g.worlds.map(m => ({...m, c: m.c.slice(), dye: m.dye.slice(), trace: m.trace.slice()}))};
  }

  function neighbor(m, i, d) {
    if (i < 0 || d < 0) return -1;
    const x = i % m.w + DX[d], y = Math.floor(i / m.w) + DY[d];
    return x < 0 || y < 0 || x >= m.w || y >= m.h ? -1 : y * m.w + x;
  }

  function remaining(g) {
    let n = 0;
    for (const m of g.worlds) for (const value of m.c) if (value > 0) n++;
    return n;
  }

  // PuzzleEngine.position_key. Echo input, lowered walls and bridge occupancy
  // affect future moves even when a still image of the board looks identical.
  const alphabet='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
  const cellKey = i => i < 64 ? alphabet[i] : '+' + alphabet[i - 64];
  function positionKey(g) {
    let layout='.';
    for(const m of g.worlds){
      for(let i=0;i<m.c.length;i++)if(m.c[i]>0)layout+=cellKey(i);
      if(m.trace.length)layout+='^'+m.trace.map(cellKey).join('');
      if(m.bomb>=0)layout+='!'+cellKey(m.bomb);
      if(m.echo>=0)layout+='@'+cellKey(m.echo)+(m.pending+1);
      if(m.breached)layout+='~'+m.z.join('');
      layout+=':';
    }
    const [outer,inner]=g.worlds;
    const stride=outer.c.length>=64 || inner?.c.length>=64 ? ROOM_STRIDE : 64;
    const box=outer.b>=0?outer.b:stride+inner.b;
    const mask=g.doors.reduce((bits,d)=>bits|(1<<d),0);
    const part=((((g.layer*stride+outer.gold+1)*(2*stride)+box)*stride+g.worlds[g.layer].p)*16+mask)*4+g.view;
    return layout+'/'+part+'/'+outer.bridge;
  }

  function height(g, l, i, gold = g.worlds[0].gold) {
    return g.worlds[0].z[l === 1 ? gold : i] || 0;
  }

  function free(m, i) {
    return (m.c[i] === 0 || m.c[i] === -1) && i !== m.b && i !== m.bomb && i !== m.gold
      && (i === m.bridge || !m.gaps.includes(i));
  }

  function portalExit(m, i) {
    return m.portals.length < 2 ? -1 : m.portals[i === m.portals[0] ? 1 : 0];
  }

  function dormant(m, i) {
    const out = portalExit(m, i);
    return !free(m, out) || m.p === out;
  }

  function mouth(g, d = g.door) {
    return neighbor(g.worlds[0], g.worlds[0].gold, d);
  }

  function mirrorCell(m) {
    if (m.mirror < 0 || m.b < 0) return -1;
    const x = 2 * (m.mirror % m.w) - m.b % m.w, j = 2 * m.mirror - m.b;
    return x >= 0 && x < m.w && m.c[j] > -2 && j !== m.gold ? j : -1;
  }

  // A raised piece has exactly one landing, obstructed ray, or miss. A roof
  // can intercept a beam one square earlier than the bare floor underneath.
  function light(g) {
    const [m, inner] = g.worlds, {z, c} = m, d = reverse(g.view);
    const rays = [], blocked = [], air = [], windows = [];
    for (let i = 0; i < z.length; i++) {
      const blue = i === m.b;
      if (!z[i] || c[i] === -2 || m.gaps.includes(i) || i === m.gold || (!blue && c[i] <= 0)) continue;
      let j = i;
      for (let span = 1; span <= z[i]; span++) {
        j = neighbor(m, j, d);
        if (j < 0 || c[j] === -2 || (!blue && m.gaps.includes(j))) {
          if (j < 0 || span === z[i]) {
            air.push({i, d, blue, span: z[i]});
            break;
          }
          continue;
        }
        const altitude = z[i] - span, cargo = c[j] > 0 || j === m.b;
        const top = z[j] + (cargo || j === m.bomb ? 1 : 0);
        if (top < altitude) continue;
        const roof = cargo && top === altitude && j !== m.gold && j !== m.bomb;
        if (roof && ((blue && c[j] > 0) || (c[i] > 0 && j === m.b))) {
          rays.push({i, j, d, span, blue, via: null, live: true, top_hit: true});
          break;
        }
        if (z[j] === altitude && j === m.gold && inner) {
          const dst = (inner.h >> 1) * inner.w + (inner.w >> 1);
          if (inner.c[dst] !== -2 && inner.bomb !== dst) {
            windows.push({src: i, dst, layer: 1, blue, d});
            break;
          }
        }
        if (z[j] !== altitude || j === m.gold || j === m.bomb) {
          const stop = {i, j, d, span, blue, top};
          if (roof) Object.assign(stop, {top_hit: true, live: true, via: null});
          blocked.push(stop);
          break;
        }
        let land = j, via = null;
        if (m.portals.includes(j) && free(m, j) && m.p !== j && !dormant(m, j)) {
          const exit = portalExit(m, j), beyond = neighbor(m, exit, d);
          if (beyond >= 0 && beyond !== j && (blue || !m.gaps.includes(beyond))
              && z[beyond] === 0 && c[beyond] > -2 && m.gold !== beyond && m.bomb !== beyond) {
            land = beyond;
            via = {entrance: j, exit, source: i, land, blue};
          }
        }
        rays.push({i, j: land, d, span, blue, via, live: c[land] > 0 || land === m.b});
        break;
      }
    }
    return {rays, blocked, air, windows, mirror: mirrorCell(m), bridge: m.bridge};
  }

  function updateBridge(g) {
    const m = g.worlds[0];
    if (!m.gaps.length) return;
    m.bridge = -1;
    const beam = light(g).rays.find(r => r.blue && m.gaps.includes(r.j));
    if (beam) m.bridge = beam.j;
  }

  function footprint(g) {
    const m = g.worlds[0];
    const ray = light(g).rays.find(r => r.blue && !m.gaps.includes(r.j) && r.j !== m.mirror && free(m, r.j));
    return ray ? [ray.j] : [];
  }

  // Keep projections fixed during a wave. A quenched flame may spread water
  // to its neighbors but must never start projecting from its former height.
  function pulse(g, before = null) {
    const {rays, blocked, windows} = light(g), state = copy(g), [outer, inner] = g.worlds;
    const shadows_by_layer = inner ? [rays, []] : [rays], frames = [], touched = {}, exits = {};
    let count = 0, fringe = [];
    g.worlds.forEach((m, l) => {
      if (m.c[m.echo] > 0) fringe.push([l, m.echo, true]);
      if (m.b >= 0) fringe.push([l, m.b]);
    });
    for (const i of outer.trace) if (outer.c[i] > 0) fringe.push([0, i, 'memory', i]);
    for (const r of rays) if (!r.blue && outer.trace.includes(r.j)) fringe.push([0, r.i, 'memory', r.j, r.via]);
    for (const r of windows) {
      if (r.blue && inner.c[r.dst] > 0) fringe.push([1, r.dst, 'window', r.dst]);
      else if (!r.blue && r.dst === inner.b) fringe.push([0, r.src, 'window', outer.gold]);
    }

    while (fringe.length) {
      const batch = new Map(), next = [];
      function frame(layer) {
        if (!batch.has(layer)) batch.set(layer, {layer, waves: [], changes: [], count: 0});
        return batch.get(layer);
      }
      function contact(layer, from, to, d, extra = {}) {
        const m = state.worlds[layer], code = ROOM_STRIDE * layer + to;
        if (!(m.c[to] > 0) || touched[code]) return;
        touched[code] = true;
        const f = frame(layer), stack = !!extra.stack;
        f.waves.push({layer, from, to, d, shadow: false, stack, fire_on_water: stack && !!g.worlds[layer].fire_on_water,
          mirror: false, via: null, meet: null, ...extra});
        f.changes.push({layer, i: to, old: m.c[to], after: -1, n: 1, stack});
        m.c[to] = -1;
        m.dye[to] = true;
        if (stack) delete m.fire_on_water;
        next.push([layer, to]);
        count++;
      }

      for (const [l, i, kind, source, via] of fringe) {
        const m = state.worlds[l], prior = before && before.worlds[l];
        if (kind === true) { contact(l, i, i, 0, {echo: true}); continue; }
        if (kind) { contact(l, source, i, 0, {special: kind, shadow: true, via: via || null}); continue; }
        if (i === m.b && m.c[i] > 0) { contact(l, i, i, 0, {stack: true}); continue; }
        if (i === m.b && m.mirror >= 0) contact(l, i, mirrorCell(m), 0, {mirror: true});
        for (let d = 0; d < 4; d++) {
          const j = neighbor(m, i, d);
          if (j < 0 || m.c[j] <= 0 || m.z[j] !== m.z[i]) continue;
          // Flat contact needs an actual move; a turn must not spout water.
          if (i === m.b && (!prior || (prior.b === i && prior.c[j] > 0 && prior.z[i] === prior.z[j]))) continue;
          contact(l, i, j, d);
        }
        for (const r of shadows_by_layer[l]) {
          const forward = i === r.i;
          if (!r.live || (forward ? i !== m.b : i !== r.j)) continue;
          const joint = i === m.b && m.z[r.j] > 0 && !r.via && !r.top_hit &&
            rays.some(t => t.i === r.j && !t.live && !t.via && !m.gaps.includes(t.j) && t.j !== m.mirror);
          const extra = {shadow: true, via: r.via, meet: joint ? r.j : null};
          if (r.top_hit) extra.top_hit = true;
          contact(l, i, forward ? r.j : r.i, forward ? r.d : reverse(r.d), extra);
        }
        for (const d of g.doors) {
          const gate = g.gates[d], out = mouth(g, d);
          if (out < 0 || i !== (l ? gate : out) || height(g, 0, out) !== height(g, 1, gate)) continue;
          const target = l ? out : gate, toward = l ? d : reverse(d);
          if (state.worlds[1 - l].c[target] <= 0) continue;
          frame(l).waves.push({layer: l, from: i, to: -1, d: toward, shadow: false, stack: false,
            mirror: false, via: null, meet: null});
          if (l) exits[d] = true;
          contact(1 - l, l ? outer.gold : -1, target, toward);
        }
      }
      for (const f of batch.values()) {
        f.count = count;
        frames.push(f);
      }
      fringe = next;
    }

    // Removing cargo may reveal another receiver in the same action.
    if (count && (inner || rays.some(r => r.top_hit && touched[r.j]) || blocked.some(r => touched[r.j])
        || outer.portals.some(i => touched[i]))) {
      updateBridge(state);
      const more = pulse(state);
      if (more.count) {
        state.worlds = more.state.worlds;
        Object.assign(touched, more.touched);
        Object.assign(exits, more.exits);
        for (const f of more.frames) frames.push({...f, count: f.count + count});
        count += more.count;
      }
    }
    state.chain = count;
    state.best = Math.max(state.best, count);
    return {state, frames, touched, exits, count, shadows: shadows_by_layer[g.layer], shadows_by_layer};
  }

  function detonate(m, fuse) {
    const target = fuse.ignition === undefined ? fuse.from : fuse.ignition;
    const h = m.z[target], area = [], lowered = [], fires = [];
    m.z = m.z.slice();
    for (let y = -1; y <= 1; y++) for (let x = -1; x <= 1; x++) {
      const i = target + x + y * m.w;
      if ((!x && !y) || target % m.w + x < 0 || target % m.w + x >= m.w || !(m.c[i] > -2) || m.z[i] < h) continue;
      area.push(i);
      if (m.z[i] > h) {
        lowered.push(i);
        m.z[i]--;
      } else if (m.c[i] > 0) {
        fires.push(i);
        m.c[i] = m.dye[i] ? -1 : 0;
      }
    }
    m.breached = true;
    m.bomb = -1;
    return {layer: fuse.tl, from: target, target, impact: fuse.to, height: h, fires, lowered, area};
  }

  // A gate connects a cell on the rim of the interior to the neighboring
  // outer tile. Only the cat needs a level threshold; cargo can drop through.
  function advance(g, l, i, d) {
    const m = g.worlds[l], j = neighbor(m, i, d);
    if (l && i === g.gates[d]) return [0, mouth(g, d)];
    if (!l && j >= 0 && j === m.gold && reverse(d) in g.gates) return [1, g.gates[reverse(d)]];
    return [l, j];
  }

  function scoopRow(g, row, d) {
    if (g.layer || !(d in g.gates)) return null;
    const n = row.findIndex(v => v.kind === 'gold'), cargo = row[n + 1];
    if (n < 0 || !cargo || cargo.l !== 0 || cargo.from !== row[n].to) return null;
    const m = g.worlds[1], moves = row.slice(0, n + 1);
    let i = g.gates[d];
    moves.push({l: 0, from: cargo.from, to: i, tl: 1, kind: cargo.kind});
    while (i >= 0 && i !== m.p && m.c[i] !== -2) {
      if (free(m, i)) return moves;
      const j = neighbor(m, i, reverse(d));
      moves.push({l: 1, from: i, to: j, tl: 1, kind: i === m.b ? 'blue' : 'red'});
      i = j;
    }
    return null;
  }

  function drive(g, d) {
    const m = g.worlds[0], from = m.gold, to = mouth(g, d);
    if (to < 0 || m.c[to] === -2) return {error: '墙外没有落脚点'};
    if (m.gaps.includes(to) || !free(m, to)) return {error: '有方块挡住了小院'};
    if (m.z[to] > m.z[from]) return {error: '小院无法爬上高台'};
    const state = copy(g);
    state.worlds[0].gold = to;
    state.steps++;
    state.pushes++;
    return {type: 'drive', d, gold: true, from, to, moves: [{l: 0, tl: 0, from, to, kind: 'gold'}], state};
  }

  function transfer(src, dst, from, to, kind) {
    if (kind === 'red') {
      dst.c[to] = src.c[from];
      src.c[from] = src.dye[from] ? -1 : 0;
    } else {
      const field = kind === 'blue' ? 'b' : kind === 'player' ? 'p' : kind;
      src[field] = -1;
      dst[field] = to;
    }
  }

  function landsOnOpposite(kind, m, i, drop) {
    return drop > 0 && ((kind === 'red' && m.b === i) || (kind === 'blue' && m.c[i] > 0));
  }

  function canGlide(m, i, view) {
    return !!m.ice[i] && (!(view % 2) || !m.moon.includes(i));
  }

  function coast(m, v, d, view) {
    let i = v.to;
    if (v.l !== v.tl || v.kind === 'gold') return;
    while (canGlide(m, i, view) && !m.portals.includes(i) && !v.impact && !v.stack) {
      const j = neighbor(m, i, d);
      if (j < 0 || j === m.p || m.c[j] === -2 || m.gaps.includes(j)) break;
      const drop = m.z[i] - m.z[j];
      if (v.kind === 'bomb' && (drop < 0 || (drop === 0 && m.c[j] > 0))) {
        v.ignition = i;
        v.impact = true;
      } else if (landsOnOpposite(v.kind, m, j, drop)) {
        v.stack = true;
      } else if (drop < 0 || !free(m, j)) break;
      i = j;
      v.glide = (v.glide || 0) + 1;
    }
    if (i !== v.to) {
      transfer(m, m, v.to, i, v.kind);
      v.to = i;
    }
  }

  function movePiece(g, key) {
    const l = g.layer, m = g.worlds[l], big = g.worlds[0];
    if (key === 'Q' || key === 'E') {
      const spin = key === 'Q' ? -1 : 1, state = copy(g);
      state.view = (g.view + spin + 4) % 4;
      state.steps++;
      return {type: 'orbit', spin, free_turn: false, moves: [], state};
    }
    const d = DIRS.indexOf(key);
    if (d < 0 || key.length !== 1) return {error: '请换个方向'};
    if (l && neighbor(m, m.p, d) < 0 && g.gates[d] !== m.p) return drive(g, d);
    const [layer, p] = advance(g, l, m.p, d), cross = layer !== l;
    if (cross && p >= 0 && g.worlds[layer].c[p] !== -2) {
      const side = l ? d : reverse(d), out = mouth(g, side);
      if (!(side in g.gates) || out < 0 || big.c[out] === -2 || big.z[out] !== big.z[big.gold]) {
        return {error: '院内外同高，白猫才能进出'};
      }
    }

    let here = layer, i = p, moves = [], scoop = false;
    const stance = height(g, l, m.p);
    // First collect a candidate row, without moving anything. The court can
    // scoop cargo through its leading gate if the whole row cannot advance.
    while (true) {
      const w = g.worlds[here], lead = moves[moves.length - 1];
      if (i < 0 || w.c[i] === -2) {
        const alt = scoopRow(g, moves, d);
        if (alt) { moves = alt; scoop = true; break; }
      }
      if (i < 0) {
        if (lead) return {error: here ? '把方块对准金墙的缺口' : '前方没有空格，换个方向'};
        if (cross) return {error: '缺口外没有落脚点'};
        return {error: l ? '从金墙的缺口走出去' : '到边缘了，换个方向'};
      }
      if (w.c[i] === -2 && lead) return {error: '前面有墙，换个方向推', show_notice: false};
      if (w.c[i] === -2 || (w.gaps.includes(i) && (i !== w.bridge || lead))) return {error: '前面没有路'};
      const drop = lead ? height(g, lead.l, lead.from) - height(g, here, i) : 0;
      if (lead && lead.kind === 'bomb' && (drop < 0 || (drop === 0 && w.c[i] > 0))) {
        lead.impact = true;
        break;
      }
      if (free(w, i)) break;
      if (lead && landsOnOpposite(lead.kind, w, i, drop)) {
        lead.stack = true;
        break;
      }
      if (!lead && height(g, here, i) !== stance) return {error: '站到和方块一样高的地方再推'};
      const kind = w.c[i] > 0 ? 'red' : i === w.b ? 'blue' : i === w.bomb ? 'bomb' : 'gold';
      const [tl, to] = advance(g, here, i, d);
      moves.push({l: here, from: i, to, tl, kind});
      here = tl;
      i = to;
    }

    const aligned = row => row.every(v => height(g, v.l, v.from) === stance);
    const uphill = row => {
      const court = row.find(v => v.kind === 'gold'), gold = court ? court.to : big.gold;
      return row.some(v => !v.impact && height(g, v.tl, v.to, gold) > height(g, v.l, v.from, gold));
    };
    if (!aligned(moves)) {
      const alt = !scoop && scoopRow(g, moves, d);
      if (!alt || !aligned(alt)) return {error: '前后的方块不在同一高度'};
      moves = alt;
      scoop = true;
    }
    if (Math.abs(stance - height(g, layer, p)) > 1) return {error: '每次只能跨一层台阶'};
    if (uphill(moves)) {
      const alt = !scoop && scoopRow(g, moves, d);
      if (!alt || !aligned(alt) || uphill(alt)) return {error: '方块只能顺着台阶往下推'};
      moves = alt;
      scoop = true;
    }

    const state = copy(g), {worlds} = state, first = moves[0], fuse = moves[moves.length - 1];
    for (let n = moves.length - 1; n >= 0; n--) {
      const v = moves[n];
      transfer(worlds[v.l], worlds[v.tl], v.from, v.to, v.kind);
    }
    worlds[l].p = -1;
    worlds[layer].p = p;
    worlds[layer].face = DX[d] || m.face;
    if (m.ice.length) {
      for (let n = moves.length - 1; n >= 0; n--) coast(worlds[moves[n].tl], moves[n], d, g.view);
    }
    for (const v of moves) if (v.stack && v.kind === 'red') worlds[v.tl].fire_on_water = true;
    state.layer = layer;
    state.steps++;
    if (first) state.pushes++;
    const op = {state, d, moves, scoop};
    if (first) {
      op.from = first.from;
      op.to = first.to;
      if (fuse.kind === 'bomb' && fuse.impact) {
        const room = worlds[fuse.tl];
        op.blast = detonate(room, fuse);
        state.has_relief = room.z.some(Boolean);
        op.type = 'blast';
        return op;
      }
    }
    if (cross) return {...op, type: l ? 'leave' : 'enter', follow: !!first, red: !!first && first.kind === 'red',
      from: p, to: first ? first.to : -1};
    if (!first) return {...op, type: 'walk'};
    if (first.tl !== l) return {...op, type: l ? 'unload' : 'load', red: first.kind === 'red'};
    if (first.kind === 'red') return {...op, type: 'slide'};
    return {...op, type: 'push', gold: first.kind === 'gold'};
  }

  function echoStep(m) {
    if (m.echo < 0 || m.pending < 0) return m.echo;
    const j = neighbor(m, m.echo, m.pending);
    return j < 0 || m.c[j] === -2 || m.z[j] > m.z[m.echo] ? m.echo : j;
  }

  function advanceEcho(op, key) {
    const m = op.state.worlds[0], from = m.echo, via = echoStep(m);
    const jump = via !== from && m.portals.includes(via) && free(m, via) && via !== m.p && !dormant(m, via);
    const to = jump ? portalExit(m, via) : via;
    op.echo = {from, via, to, d: m.pending};
    m.echo = to;
    m.pending = DIRS.indexOf(key);
    if (op.warp) {
      const transit = op.warp.transit.worlds[0];
      transit.echo = to;
      transit.pending = m.pending;
    }
  }

  function grounded(state) {
    const m = state.worlds[state.layer];
    return free(m, m.p);
  }

  function commandFor(g, key) {
    const op = movePiece(g, key);
    if (op.error) return op;
    const transit = op.state, m = transit.worlds[0], before = g.worlds[0];
    if (m.trait === 'memory') {
      if (m.b !== before.b) m.trace = [];
      else if (op.type === 'orbit' && !m.trace.length) m.trace = footprint(g);
    }
    updateBridge(transit);
    if (m.gaps.includes(m.p) && m.p !== m.bridge) {
      if (m.trait !== 'ferry' || op.type !== 'orbit' || m.p !== before.bridge) {
        return {error: '先走到岸上，再转动棋盘'};
      }
      if (m.bridge < 0) return {error: '请换个方向', show_notice: false};
      m.p = m.bridge;
      op.ferry = true;
    }
    if (!grounded(transit)) return {error: '落脚点被方块占住了'};

    const rings = m.portals;
    if (rings.length) {
      const crate = op.moves.find(v => !v.impact && !v.stack && v.tl === 0 && rings.includes(v.to));
      const entrance = crate ? crate.to : m.p;
      if ((crate || (m.p !== before.p && rings.includes(m.p))) && !dormant(m, entrance)) {
        const kind = crate ? crate.kind : 'player', exit = portalExit(m, entrance);
        const warped = copy(transit), dest = warped.worlds[0];
        transfer(dest, dest, entrance, exit, kind);
        if (dest.b !== m.b) dest.trace = [];
        updateBridge(warped);
        if (!grounded(warped)) return {error: '落脚点被方块占住了'};
        op.warp = {kind, entrance, exit, transit};
        op.state = warped;
      }
    }
    if (m.echo >= 0 && DIRS.includes(key)) advanceEcho(op, key);
    else if (op.type === 'walk' && !rings.includes(before.p)) return op;

    const auto = pulse(op.state, g);
    if (auto.count) {
      op.arrived = op.state;
      op.state = auto.state;
      op.auto = auto;
    }
    return op;
  }

  // A clockwise turn of the physical board rotates the projection left.
  // Stored solutions and pending echo directions use world coordinates.
  function convert(key, offset) {
    if (key === 'Q' || key === 'E') return key === 'Q' ? 'E' : 'Q';
    const d = DIRS.indexOf(key);
    return d < 0 || key.length !== 1 ? '' : DIRS[(d + offset + 4) % 4];
  }
  const toScreen = (g, worldKey) => convert(worldKey, -g.view);
  const toWorld = (g, screenKey) => convert(screenKey, g.view);
  const command = (g, screenKey) => commandFor(g, toWorld(g, screenKey));
  const step = (g, screenKey) => command(g, screenKey).state || null;

  globalThis.Rules = Object.freeze({
    init, step, command, remaining, light, toScreen, toWorld, neighbor, free, mouth, canGlide, echoStep, positionKey
  });
})();
