// python3 tools/export_h5.py && node --test h5/tests/smoke.test.cjs
// Exercise the shipped script order and UI. No browser, SDK, sound or real saves.
'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync, existsSync } = require('node:fs');
const { join } = require('node:path');
const vm = require('node:vm');

const root = join(__dirname, '../..');
const preview = join(root, 'build/taptap-h5/preview');
const read = file => readFileSync(join(preview, file), 'utf8');
const html = read('index.html');
const noop = () => {};
const gradient = () => ({ addColorStop: noop });
function events() {
  const handlers = {};
  return {
    addEventListener(name, fn) { (handlers[name] ??= []).push(fn); },
    emit(name, data) {
      for (const fn of handlers[name] || []) fn({ target: this, preventDefault: noop, ...data });
    }
  };
}

async function boot({ saved, denied = false } = {}) {
  const text = [];
  function canvas() {
    return {
      createLinearGradient: gradient, createRadialGradient: gradient,
      fillText(s) { text.push(String(s)); },
      measureText: s => ({ width: s.length * 16 }),
      save: noop, restore: noop, setTransform: noop, translate: noop, scale: noop,
      rotate: noop, drawImage: noop, fillRect: noop, fill: noop, stroke: noop,
      beginPath: noop, closePath: noop, moveTo: noop, lineTo: noop, ellipse: noop,
      rect: noop, clip: noop
    };
  }
  function element(tag) {
    const ctx = canvas();
    return {
      ...events(), tagName: tag.toUpperCase(), dataset: {}, style: {}, children: [],
      width: 100, clientWidth: 390, clientHeight: 844, getContext: () => ctx,
      appendChild(child) { this.children.push(child); },
      replaceChildren() { this.children = []; },
      setAttribute(name, val) { this[name] = val; }, blur: noop, focus: noop
    };
  }
  const nodes = {};
  for (const [, tag, id] of html.matchAll(/<(\w+)\b[^>]*\bid="([^"]+)"/g)) nodes[id] = element(tag);
  const document = { ...events(), hidden: false, createElement: element, getElementById: id => nodes[id] };
  const frames = new Map(), audio = [], host = {};
  let raw = JSON.stringify(saved), seq = 0, now = 0;
  const env = vm.createContext({
    ...events(), document, console, devicePixelRatio: 2, matchMedia: () => ({ matches: false }),
    tap: { onHide(fn) { host.hide = fn; }, onShow(fn) { host.show = fn; } },
    localStorage: { getItem: () => raw, setItem(_, value) {
      if (denied) throw Error('quota denied');
      raw = value;
    } },
    getComputedStyle: () => ({ paddingTop: '44px', paddingBottom: '34px' }),
    requestAnimationFrame(fn) { frames.set(++seq, fn); return seq; },
    cancelAnimationFrame(id) { frames.delete(id); },
    Image: class { width = 100; },
    Audio: class {
      constructor(url) {
        assert.ok(existsSync(join(preview, url)), url);
        this.paused = true;
        audio.push(this);
      }
      play() { this.paused = false; }
      pause() { this.paused = true; }
    }
  });
  env.window = env;
  for (const [, file] of html.matchAll(/<script\b[^>]*\bsrc="([^"]+)"/g)) {
    vm.runInContext(read(file), env, { filename: file });
  }
  await new Promise(resolve => setImmediate(resolve));
  function tick(count = 1) {
    while (count--) {
      assert.equal(frames.size, 1, 'one animation loop in foreground');
      const [id, frame] = frames.entries().next().value;
      frames.delete(id);
      text.length = 0;
      frame(now += 70);
    }
  }
  const button = id => nodes.controls.children.find(el => el.dataset.action === id);
  function click(id) {
    const el = button(id);
    assert.ok(el?.['aria-label'], 'enabled action: ' + id);
    el.emit('click');
    tick();
  }
  function pointer(event, x, y) {
    nodes.scene.emit('pointer' + event, {
      pointerId: 1, pointerType: 'touch', button: 0, isPrimary: true, clientX: x, clientY: y
    });
  }
  function swipe(dir) {
    const [dx, dy] = { L: [-50, 0], R: [50, 0], U: [0, -50], D: [0, 50] }[dir];
    pointer('down', 190, 420);
    pointer('move', 190 + dx, 420 + dy);
    pointer('up', 190 + dx, 420 + dy);
  }
  tick();
  assert.ok(nodes.boot.hidden, 'first frame replaces loading image');
  return { env, audio, nodes, host, frames, tick, button, click, pointer, swipe, text,
    save: () => JSON.parse(raw || '{}') };
}

test('tap tiles, undo, cancel and queue rapid swipes without losing a step', async () => {
  const { env, nodes, pointer, click, tick, save, swipe } = await boot();
  const initial = env.Rules.init(env.Book.levels[0]);
  const area = env.Hud.layout(390, 844, { top: 44, bottom: 34, left: 0, right: 0 }).area;
  const { hit } = env.Board.paint(nodes.scene.getContext('2d'), area, initial, { time: 0, island: 0 });
  const tap = index => {
    const { x, y } = hit.find(tile => tile.i === index);
    pointer('down', x, y);
    pointer('up', x, y);
    tick(7);
  };
  tap(initial.worlds[0].p - 2);
  assert.equal(save().paths[0], 'LL');
  click('undo');
  click('undo');
  tap(initial.worlds[0].b);
  assert.equal(save().paths[0], 'R');
  click('undo');
  pointer('down', 150, 420);
  pointer('cancel', 200, 420);
  pointer('up', 200, 420);
  tick();
  assert.equal(save().paths[0], undefined);
  swipe('R'); swipe('R'); swipe('U');
  tick(10);
  assert.equal(save().paths[0], 'RRU');
});

test('demo autoplay and single-step never overwrite the player’s undo history', async () => {
  const { save, click, tick, swipe, text } = await boot();
  swipe('L');
  tick(3);
  const before = save();
  click('hint');
  click('demo');
  tick(13);
  assert.ok(text.some(s => /分步演示\s*1\s*\//.test(s)));
  click('single');
  assert.ok(text.some(s => /分步演示\s*2\s*\//.test(s)));
  swipe('R');
  tick(20);
  assert.ok(text.some(s => /分步演示\s*2\s*\//.test(s)));
  click('exit');
  assert.deepEqual(save(), before);
  click('undo');
  assert.equal(save().paths[0], undefined);
});

test('keyboard retry can be undone and accepting a hint never spoils the solution', async () => {
  const { env, button, tick, save, text } = await boot();
  const press = key => { env.emit('keydown', { key }); tick(); };
  press('ArrowRight');
  press('D');
  tick(4);
  assert.equal(save().paths[0], 'RR');
  press('h');
  assert.ok(button('demo'));
  press('Enter');
  assert.ok(button('undo'));
  assert.equal(button('exit'), undefined);
  press('r');
  assert.equal(save().paths[0], undefined);
  assert.ok(text.some(s => s.includes('撤销可恢复')));
  press('z');
  assert.equal(save().paths[0], 'RR');
  press('z');
  assert.equal(save().paths[0], 'R');
});

test('save failure stays visible on pause and does not disable play or undo', async () => {
  const { button, click, tick, save, swipe, text } = await boot({ denied: true });
  swipe('R');
  tick();
  assert.ok(text.some(s => s.includes('关闭页面会丢失新进度')));
  assert.deepEqual(save(), {});
  assert.ok(button('undo'));
  tick(70);
  click('pause');
  assert.ok(text.some(s => s.includes('关闭页面会丢失新进度')));
  click('close');
  click('undo');
  assert.equal(button('undo'), undefined);
});

test('blocked moves still explain height restrictions with animation off', async () => {
  const saved = { level: 3, best: { 0: 5, 1: 7, 2: 4 }, still: true };
  const { text, swipe, tick } = await boot({ saved });
  swipe('L');
  tick();
  assert.ok(text.some(s => s.includes('跨一层台阶')));
});

test('an older unfinished save that now solves a revised level reaches the win sheet', async () => {
  const saved = { level: 0, best: { 0: 5 }, paths: { 1: 'UULLURRQ' } };
  const { button, click, save } = await boot({ saved });
  click('map');
  click('level1');
  assert.equal(save().paths[1], 'UULLURR');
  assert.equal(save().best[1], 7);
  assert.ok(button('advance'));
  click('advance');
  assert.equal(save().level, 2);
});

test('pause, hide/show and interrupted gestures preserve progress and suspend audio', async () => {
  const { env, frames, audio, host, click, pointer, swipe, tick, save } = await boot();
  swipe('R');
  tick(3);
  const playing = () => audio.some(a => a.loop && !a.paused);
  assert.ok(playing());
  click('pause');
  swipe('R');
  assert.equal(playing(), false);
  click('close');
  assert.ok(playing());
  pointer('down', 150, 420);
  host.hide();
  env.document.hidden = true;
  env.document.emit('visibilitychange');
  host.show();
  assert.equal(frames.size, 0);
  assert.ok(audio.every(a => a.paused));
  swipe('R');
  env.document.hidden = false;
  env.document.emit('visibilitychange');
  pointer('up', 200, 420);
  tick(6);
  assert.ok(playing());
  assert.equal(save().paths[0], 'R');
});

test('all 81 exported solutions clear in Godot chapter order via the actual game controls', async () => {
  const { env, tick, save, swipe, click, button, nodes } = await boot();
  const source = require('../../game/data/levels.json');
  const gd = readFileSync(join(root, 'game/scripts/core/game_data.gd'), 'utf8');
  const order = JSON.parse(gd.match(/^const CHAPTERS := (\[.*\])$/m)[1]);
  const levels = order.flatMap(i => source.levels.filter(l => l.island === i));
  const { Book, Rules } = env;
  assert.deepEqual(Array.from(Book.islands), order.map(i => source.islands[i].name_zh));
  assert.deepEqual(Array.from(Book.levels, l => l.id), levels.map(l => l.id));
  assert.equal(Book.levels.length, 81);
  for (const {id,previous_id} of source.islands) {
    assert.ok(readFileSync(join(preview,'audio','isle_'+id+'.mp3')).equals(
      readFileSync(join(root,'game/assets/audio/bgm','isle_'+previous_id+'.mp3'))));
  }
  click('pause'); click('motion'); click('close');
  for (const [i, level] of Book.levels.entries()) {
    const label = 'level ' + (i + 1) + ' ' + level.name_zh;
    assert.equal(save().level, level.id, label);
    assert.equal(level.solution, levels[i].solution, label);
    let state = Rules.init(level), path = '';
    for (const key of level.solution) {
      const screen = Rules.toScreen(state, key);
      path += screen;
      if (screen === 'Q' || screen === 'E') click(screen);
      else { swipe(screen); tick(); }
      assert.equal(save().paths[level.id], path, label + ' ' + path);
      state = Rules.step(state, screen);
    }
    tick(4);
    const record = save();
    assert.equal(record.best[level.id], path.length, label);
    assert.equal(Object.keys(record.best).length, i + 1, label);
    if (i < 80) click('advance');
  }
  assert.equal(button('advance'), undefined);
  click('map');
  assert.equal(nodes.controls.children.filter(el => el.dataset.action.startsWith('level')).length, 9);
});

test('animated moves, courtyard insets and outgoing waves keep their original grid', async () => {
  const { env, nodes } = await boot();
  const { Rules: R, Book, Board } = env;
  const ctx = nodes.scene.getContext('2d');
  const area = {x: 6, y: 130, w: 378, h: 428, cap: 76};
  const counts = { warp: 0, blast: 0, orbit: 0, room: 0, wave: 0 };
  Object.defineProperty(ctx, 'lineWidth', {set(value) {
    assert.ok(Number.isFinite(value) && value >= 0, 'invalid stroke width '+value);
  }});
  for (const [idx, level] of Book.levels.entries()) {
    let from = R.init(level);
    for (const key of level.solution) {
      const op = R.command(from, R.toScreen(from, key)), g = op.state;
      const old = JSON.stringify(g);
      const art = { time: 1, clock: 1270, island: Math.floor(idx / 9),
        anim: { from, op, fraction: .48, ms: 200 } };
      const draw = game => {
        const {hit} = Board.paint(ctx, area, game, art);
        assert.ok(hit.length > 0 && hit.every(p => Number.isFinite(p.x + p.y)));
      };
      if (op.warp) counts.warp++;
      if (op.blast) counts.blast++;
      if (op.type === 'orbit') counts.orbit++;
      if (g.layer) {
        counts.room++;
        draw({...g, layer: 0});
      }
      draw(g);
      if (op.auto || op.warp) {
        art.anim.fraction = op.warp ? .73 : 1.12;
        draw(g);
      }
      if (op.auto) {
        counts.wave++;
        art.anim = null;
        art.waves = [{start: 1000, frames: op.auto.frames}];
        draw(g);
      }
      assert.equal(JSON.stringify(g), old);
      from = g;
    }
  }
  for (const [event, count] of Object.entries(counts)) assert.ok(count > 0, event);
});

test('every adjacent solution tap selects its tile, including the tops of elevated pieces', async () => {
  const { env, nodes } = await boot();
  const { Rules: R, Book, Board } = env;
  const ctx = nodes.scene.getContext('2d');
  const area = {x: 4, y: 100, w: 312, h: 322, cap: 64};
  for (const [idx, level] of Book.levels.entries()) {
    let state = R.init(level);
    for (const key of level.solution) {
      const m = state.worlds[state.layer];
      const target = R.neighbor(m, m.p, 'URDL'.indexOf(key));
      if (target >= 0) {
        const cells = Board.paint(ctx, area, state, { time: 0, island: Math.floor(idx / 9) });
        const tile = cells.hit.find(cell => cell.i === target);
        assert.ok(tile, 'missing tile ' + target);
        for (const height of tile.occupied ? [0, .47] : [0]) {
          assert.equal(Board.pick(cells, tile.x, tile.y-height*cells.scale), target,
            'level ' + (idx+1) + ', step ' + (state.steps+1) + ', height ' + height);
        }
      }
      state = R.step(state, R.toScreen(state, key));
    }
  }
});
