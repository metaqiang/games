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

async function boot({ saved, denied = false, reduced = false, blockedAudio = false, slowArt = false } = {}) {
  const text = [];
  function canvas() {
    return {
      createLinearGradient: gradient, createRadialGradient: gradient,
      fillText(s) { text.push(String(s)); },
      measureText: s => ({ width: s.length * 16 }),
      save: noop, restore: noop, setTransform: noop, translate: noop, scale: noop,
      rotate: noop, drawImage: noop, fillRect: noop, fill: noop, stroke: noop,
      beginPath: noop, closePath: noop, moveTo: noop, lineTo: noop, bezierCurveTo: noop, ellipse: noop,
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
  let releaseImages;
  const imagesReady=slowArt?new Promise(resolve=>{releaseImages=resolve;}):Promise.resolve();
  let raw = JSON.stringify(saved), seq = 0, now = 0;
  const env = vm.createContext({
    ...events(), document, console, devicePixelRatio: 2,
    matchMedia: query => ({ matches: reduced && query === '(prefers-reduced-motion: reduce)' }),
    tap: { onHide(fn) { host.hide = fn; }, onShow(fn) { host.show = fn; } },
    localStorage: { getItem: () => raw, setItem(_, value) {
      if (denied) throw Error('quota denied');
      raw = value;
    } },
    getComputedStyle: () => ({ paddingTop: '44px', paddingBottom: '34px' }),
    requestAnimationFrame(fn) { frames.set(++seq, fn); return seq; },
    cancelAnimationFrame(id) { frames.delete(id); },
    Image: class { width = 100; decode(){return imagesReady;} },
    Audio: class {
      constructor(url) {
        assert.ok(existsSync(join(preview, url)), url);
        this.paused = true;
        if(blockedAudio){this.addEventListener=noop;this.load=noop;}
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
  assert.ok(!nodes.boot.hidden && !nodes.controls.children.length);
  env.emit('keydown',{key:'ArrowRight'});
  swipe('R');
  assert.deepEqual(JSON.parse(raw||'{}'),saved||{},'no input accepted during startup');
  if(slowArt){
    tick(32);
    assert.ok(!nodes.boot.hidden && !nodes.controls.children.length,'audio deadline must not reveal incomplete art');
    releaseImages();
    await new Promise(resolve => setImmediate(resolve));
  }
  for(let i=0;i<30&&!nodes.boot.hidden;i++)tick();
  assert.ok(nodes.boot.hidden, 'resources ready, or the WebView declined media preload');
  assert.ok(audio.every(a=>a.paused));
  return { env, audio, nodes, host, frames, tick, button, click, pointer, swipe, text,
    save: () => JSON.parse(raw || '{}') };
}

test('studio waits for late artwork beyond the WebView audio deadline',async()=>{
  await boot({blockedAudio:true,slowArt:true});
});

test('studio preloads every packaged audio file silently, even with blocked media events',async()=>{
  const {audio,button,tick,swipe,save}=await boot({blockedAudio:true});
  assert.equal(audio.length,17);
  assert.ok(audio.every(a=>a.paused&&a.preload==='auto'));
  assert.ok(button('pause'));
  swipe('R');tick(4);
  assert.equal(audio.length,17,'no new player at first input');
  assert.equal(save().paths[0],'R');
});

test('high density phones retain their physical pixels within the device budget', async () => {
  const {nodes,env,tick}=await boot();
  env.devicePixelRatio=3;
  env.emit('resize');tick();
  assert.deepEqual([nodes.scene.width,nodes.scene.height],[1170,2532]);
  env.navigator={deviceMemory:2};
  env.emit('resize');tick();
  assert.deepEqual([nodes.scene.width,nodes.scene.height],[975,2110]);
});

test('the fresh feed keeps vertical swipes silent and the scene outside play never takes control', async () => {
  const { nodes, pointer, swipe, tick, save, audio, click } = await boot();
  assert.ok(nodes.playfield.hidden);
  swipe('D');swipe('U');tick();
  assert.ok(audio.every(a=>a.paused));
  assert.deepEqual(save(), {});
  swipe('R');tick(3);
  assert.equal(nodes.playfield.hidden, false);
  assert.match(nodes.playfield.style.cssText,/width:.*height:/);
  pointer('down', 100, 170);pointer('up', 100, 330);
  pointer('down', 190, 420);pointer('up', 190, 80);
  tick(3);
  assert.equal(save().paths[0], 'R');
  click('pause');
  assert.ok(nodes.playfield.hidden);
  click('close');swipe('U');tick(3);
  assert.equal(save().paths[0], 'RU');
});

test('01 water travels before steam, the crystal stays, undo clears the effect', async () => {
  const {nodes,env,swipe,tick,save,click}=await boot();
  const ctx=nodes.scene.getContext('2d'),paint=[];
  ctx.fill=()=>paint.push(ctx.fillStyle);
  const radial=ctx.createRadialGradient;
  ctx.createRadialGradient=(...args)=>{
    const gradient=radial(...args);
    return {...gradient,addColorStop:(offset,color)=>paint.push(color)};
  };
  swipe('R');tick(3);
  swipe('R');tick(4);
  assert.equal(save().paths[0],'RR');
  assert.ok(paint.includes('#16cacc'),'no water crossing the seam');
  assert.ok(!paint.includes('#ecffffed'),'steam before contact');
  paint.length=0;tick(4);
  assert.ok(paint.includes('#ecffffed'),'missing steam');
  const {Rules,Book}=env;
  const g=Rules.init(Book.levels[0]);
  const after=Rules.step(Rules.step(g,'R'),'R');
  assert.equal(after.worlds[0].b,g.worlds[0].b+2);
  assert.equal(Rules.remaining(after),Rules.remaining(g)-2);
  paint.length=0;click('undo');tick(2);
  assert.ok(!paint.includes('#ecffffed')&&!paint.includes('#16cacc'));
  assert.equal(save().paths[0],'R');
});

test('touch cues follow real cleared tiles, respect reduced motion and reset on undo', async () => {
  const { nodes, env, pointer, tick, text, save, click } = await boot({ reduced:true });
  const area = env.Hud.layout(390,844,{top:44,bottom:34,left:0,right:0}).area;
  const g = env.Rules.init(env.Book.levels[0]);
  const {hit} = env.Board.paint(nodes.scene.getContext('2d'),area,g,{ time:0,island:0 });
  const tap = index => {
    const {x,y} = hit.find(tile=>tile.i===index);
    pointer('down', x, y);pointer('up', x, y);tick();
  };
  const m = g.worlds[0];
  tap(m.b+1);tap(m.b+2);
  assert.equal(save().paths[0], 'RR');
  assert.equal(save().still,true);
  assert.ok(text.some(s=>s.includes('连灭 2 块')));
  click('undo');
  assert.ok(!text.some(s=>s.includes('连灭')));
  tap(m.b+2);tap(m.b+2-m.w);tick();
  assert.equal(save().paths[0],'RRUR');
  tap(m.b+2+m.w);tick(3);
  assert.equal(save().best[0],5);
  click('advance');click('pause');click('motion');
  assert.equal(save().still,false);
});

test('02–04 use the real water landing, and 04 distinguishes maximum reach from actual distance',async()=>{
  const saved={level:3,best:{0:5,1:7,2:4},still:true};
  const {env,text,swipe,tick,click,nodes,save}=await boot({saved});
  const {Book,Board,Rules}=env;
  const ctx=nodes.scene.getContext('2d');
  const area={x:4,y:94,w:312,h:341,cap:55};
  assert.ok(Book.levels.slice(1,4).every(level=>level.teach_shadow));
  const level=Book.levels[3];
  const layout=env.Hud.layout(320,568,{top:0,bottom:0,left:0,right:0});
  assert.ok(layout.hint-11-layout.statY>=24);
  assert.ok(layout.cy-layout.controls/2-6-layout.hint-11>=19);
  const sentences=level.cue_zh.split('。').filter(Boolean);
  assert.equal(sentences.length,2);
  function check(height,distance){
    // Reduced motion intentionally skips idle frames. Request a fresh draw.
    env.emit('resize');tick();
    const path=save().paths?.[3]||'';
    const g=[...path].reduce((state,key)=>Rules.step(state,key),Rules.init(level));
    const m=g.worlds[0];
    assert.equal(m.z[m.b],height);
    assert.equal(Rules.light(g).rays.find(r=>r.blue)?.span||0,distance);
    for(const still of [true,false]){
      const options={island:0,time:still?0:.71,still,teachShadow:true};
      const hits=Board.paint(ctx,area,g,options);
      assert.equal(hits.shadowSpan,distance);
      assert.equal(Board.paint(ctx,area,g,{...options,inset:true}).shadowSpan,0);
      assert.equal(Board.paint(ctx,area,g,{...options,teachShadow:false}).shadowSpan,0);
    }
    if(distance)assert.ok(text.some(s=>s==='水影 '+distance+' 格'));
    else assert.ok(!text.some(s=>/^水影 \d+ 格/.test(s)));
    assert.ok(sentences.every(s=>text.some(t=>t===s)));
  }
  check(2,1);
  swipe('R');tick(2);swipe('R');tick(24);check(2,0);
  click('E');tick(24);check(2,2);
  for(const key of 'LDR'){swipe(key);tick(2);}
  check(1,1);
  click('undo');check(2,2);
  click('reset');check(2,1);
  click('hint');
  assert.ok(text.some(s=>s.includes('降一层')));
  assert.ok(!text.some(s=>s.includes('亮纹')));
});

test('04 offers one optional rewind for the reported stranded walk, retaining all seven moves until accepted',async()=>{
  const saved={level:3,best:{0:5,1:7,2:4},still:true};
  const {env,click,button,swipe,tick,save,text}=await boot({saved});
  const {Book,Rules}=env;
  let g=Rules.init(Book.levels[3]),local='';
  const path='RRDRULUEELQ';
  for(const [i,key] of [...path].entries()){
    local+=Rules.toWorld(g,key);
    g=Rules.step(g,key);
    if('QE'.includes(key))click(key);
    else{swipe(key);tick();}
    env.emit('resize');tick();
    assert.equal(save().paths[3],path.slice(0,i+1));
    assert.equal(button('rescue'),undefined);
    assert.equal(button('hint')['aria-label'],i<4?'提示':'提示，可回到分岔处');
    assert.equal(text.includes('点「提示」可回到分岔处'),i>=4,[i,...text].join(' '));
  }
  assert.equal(local,'RRDRULUQQRE');
  assert.equal(Rules.remaining(g),5);
  assert.equal(g.worlds[0].z[g.worlds[0].b],0);
  const stuck=save();
  tick(66);env.emit('resize');tick();
  assert.ok(!text.includes('点「提示」可回到分岔处'));
  assert.match(button('hint')['aria-label'],/分岔处/);
  click('hint');
  assert.match(button('rescue')['aria-label'],/撤销 7 步/);
  click('close');
  assert.equal(button('hint')['aria-label'],'提示');
  assert.deepEqual(save(),stuck);
  click('undo');click('Q');tick();
  assert.ok(!text.includes('点「提示」可回到分岔处'));
  click('hint');click('rescue');
  assert.equal(save().paths[3],'RRDR');
  assert.deepEqual(save().best,saved.best);
  assert.equal(button('hint')['aria-label'],'提示');
  const resumed=await boot({saved:stuck});
  assert.ok(resumed.text.includes('点「提示」可回到分岔处'));
  assert.deepEqual(resumed.save(),stuck);
  resumed.click('hint');resumed.click('rescue');
  assert.equal(resumed.save().paths[3],'RRDR');
});

test('light follows a moving flame on both renderers and drops out beyond its reach', async()=>{
  const {env}=await boot();
  const m={w:5,h:5};
  const water={i:0,x:0,y:1,z:0,blue:true};
  const fire={i:1,x:-.73,y:0,z:0,blue:false};
  const far={i:9,x:2,y:2,z:0,blue:false};
  const lamps=env.Porcelain.lamps;
  const light=lamps([water,far,fire],m,12,0);
  assert.deepEqual([...light],[-.73,.43,0,2,0,.43,1,-1]);
  fire.x=-.19;fire.z=1;
  const wall=lamps([water,fire],m,12,1.4);
  assert.equal(wall[0],-.19);
  assert.ok(Math.abs(wall[1]-.03)<1e-6);
  assert.deepEqual([...lamps([far],m,12,0)],Array(8).fill(0));
  assert.deepEqual([...lamps([],m,12,0)],Array(8).fill(0));
});

test('both renderers use the same finite faceted solids and keep their projected edges aligned',async()=>{
  const {env}=await boot();
  const {Porcelain,Book}=env;
  assert.deepEqual(Object.keys(Book.profiles).sort(),['BASALT','SLATE']);
  for(const [index,{vertices,faces}] of Porcelain.models.entries()){
    assert.equal(vertices.length,faces.length*3*8);
    assert.ok(vertices.every(Number.isFinite));
    const finishes=new Set(faces.map(f=>f.mat));
    assert.ok(finishes.has(2)&&finishes.has(index?9:15));
    const corners=new Set();
    for(let v=0;v<vertices.length;v+=8){
      const [x,h,z,nx,ny,nz,mat]=vertices.subarray(v,v+7);
      assert.ok(Math.abs(Math.hypot(nx,ny,nz)-1)<1e-5);
      assert.ok(Porcelain.finish[mat]&&Math.hypot(x,z)<.47&&h>=0);
      if(Math.abs(h-.124)<1e-6&&Math.hypot(x,z)>.34)corners.add(x+','+z);
    }
    assert.equal(corners.size,8);
    for(let turn=0;turn<16;turn++){
      const {edge,faces:visible}=Porcelain.projection(!!index,.215+turn*Math.PI/8,.77,.525);
      assert.ok(visible.length&&edge.length>2);
      assert.ok(Math.min(...edge.map(p=>p[1]))<-.64);
      assert.ok(edge.every((p,i)=>!i||p[0]>=edge[i-1][0]));
    }
  }
});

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

test('a proven dead end offers a separate, explicit rewind preserving earlier moves and records', async () => {
  // Mirror lesson LLQQ in board coordinates is LLEE on the screen.
  const saved={level:36,best:{36:19},paths:{36:'LLEE'},still:true};
  const {env,button,click,save,tick,text}=await boot({saved});
  click('hint');
  assert.match(button('rescue')['aria-label'],/撤销 3 步/);
  assert.ok(button('demo')&&button('close'));
  assert.ok(text.some(s=>s.includes('这条路走不通了')));
  env.emit('keydown',{key:'Enter'});tick();
  assert.deepEqual(save(),saved);
  click('hint');click('rescue');
  assert.equal(save().paths[36],'L');
  assert.equal(save().best[36],19);
  const resumed=await boot({saved:save()});
  resumed.click('hint');
  assert.equal(resumed.button('rescue'),undefined);
  resumed.click('close');resumed.click('undo');
  assert.equal(resumed.save().paths[36],undefined);
});

test('a second clue requires an explicit choice, never rewinds, and closes back to play',async()=>{
  const saved={level:36,best:{36:19},paths:{36:'LLEE'},still:true};
  const {env,button,click,save,nodes,tick}=await boot({saved});
  const level=env.Book.levels.find(l=>l.id===36);
  assert.equal(button('hint')['aria-label'],'提示');
  click('hint');
  assert.equal(nodes.status.textContent,level.nudge_zh);
  assert.equal(button('detail')['aria-label'],'再想一步');
  click('detail');
  assert.equal(nodes.status.textContent,'方向以开局为准。'+level.hint_zh);
  assert.match(button('rescue')['aria-label'],/撤销 3 步/);
  assert.ok(button('demo'));
  env.emit('keydown',{key:'Enter'});tick();
  assert.deepEqual(save(),saved);
  click('hint');
  assert.equal(nodes.status.textContent,level.nudge_zh);
  click('detail');click('detail');click('rescue');
  assert.equal(save().paths[36],'L');
});

test('the chart previews all twelve landmarks, with locked islands explaining their route',async()=>{
  const {click,button,nodes,env,text}=await boot();
  const {Book,Harbour}=env;
  click('map');
  assert.equal(nodes.controls.children.filter(el=>el.dataset.action.startsWith('isle')).length,12);
  for(const [i,label] of Book.islands.entries()){
    const isle=button('isle'+i);
    assert.ok(isle['aria-label'].includes(label));
    assert.ok(Harbour.mark(i).width>0);
    if(i===9)assert.match(isle['aria-label'],/81/);
    if(i>9)assert.match(isle['aria-label'],/任意三盏/);
    click('isle'+i);
    const actions=nodes.controls.children.map(el=>el.dataset.action);
    assert.equal(actions.filter(id=>id.startsWith('level')).length,i===0?1:0);
    assert.equal(button('sail'),undefined);
    if(i===9)assert.match(nodes.status.textContent,/81/);
    if(i>9)assert.match(nodes.status.textContent,/任意三盏/);
    click('map');
  }
  assert.ok(!text.some(s=>s.includes('月背')||/\d\+/.test(s)));
  click('isle8');click('next');click('next');click('next');
  assert.equal(button('next'),undefined);
  assert.equal(button('level107'),undefined);
  click('close');
  assert.ok(button('pause'));
});

test('a third lamp offers immediate passage to the next island or continued local play',async()=>{
  const route=require('../../game/data/voyage.json');
  for(const start of [81,90]){
    const offset=start-81,ids=route.ids,level=ids[offset];
    const saved={level,best:{80:94},moonrise:true,moonBest:{[ids[offset+2]]:30,[ids[offset+8]]:42},still:true};
    const {env,click,button,swipe,tick,nodes,save}=await boot({saved});
    const board=env.Book.levels[start];
    let state=env.Rules.init(board);
    for(const key of board.solution){
      const screen=env.Rules.toScreen(state,key);
      if('QE'.includes(screen))click(screen);
      else{swipe(screen);tick();}
      state=env.Rules.step(state,screen);
    }
    tick(4);
    assert.ok(button('advance'));
    assert.equal(button('sail')['aria-label'],'前往'+env.Book.islands[start/9+1]);
    click('sail');
    assert.equal(nodes.controls.children.filter(el=>el.dataset.action.startsWith('level')).length,9);
    click('level'+(start+17));
    assert.equal(save().level,ids[offset+17]);
    assert.deepEqual(save().best,saved.best);
  }
});

test('the old stop at id 5 restores its active crossing on reload, and entering another level starts fresh',async()=>{
  const saved={starts:3,level:5,best:{5:8},paths:{5:'R'},moonrise:true,moonPaths:{5:'DRUU'},still:true};
  const {click,button,save}=await boot({saved});
  click('hint');
  assert.equal(button('detail'),undefined);
  assert.match(button('rescue')['aria-label'],/撤销 1 步/);
  click('rescue');
  assert.deepEqual(save().moonPaths,{5:'DRU'});
  assert.deepEqual(save().paths,{});
  click('pause');click('map');click('isle0');click('level5');
  assert.equal(button('undo'),undefined);
  assert.deepEqual(save().paths,{});
  assert.deepEqual(save().moonPaths,{});
  click('pause');click('map');click('isle9');click('level82');click('hint');
  assert.equal(button('rescue'),undefined);
  assert.deepEqual(save().best,{5:8});
});

test('all clue, pause, map and result buttons fit narrow portrait and wide landscape safe areas',async()=>{
  const {env,nodes}=await boot();
  const {Voyage,Hud,Book}=env;
  const player=new Voyage(Book,null);
  player.best.fill(80);
  const ctx=nodes.scene.getContext('2d');
  for(const [w,h,inset] of [[320,568,[38,34,0]],[390,844,[47,34,0]],[568,320,[0,19,27]],[844,390,[0,21,47]]]){
    const [top,bottom,side]=inset,safe={top,bottom,left:side,right:side};
    const draw=(modal,extra={})=>{
      const list=Hud.paint(ctx,w,h,safe,{run:player,modal,time:0,g:player.state,chapter:0,...extra});
      for(const [i,b] of list.entries()){
        const tag=[w,h,modal,b.id,b.x,b.y,b.w,b.h].join('/');
        assert.ok(b.x>=side&&b.y>=top&&b.x+b.w<=w-side&&b.y+b.h<=h-bottom,tag);
        assert.ok(b.h>=43.99&&b.w>=43.99,tag);
        for(const other of list.slice(i+1)){
          assert.ok(other.x>=b.x+b.w||b.x>=other.x+other.w||other.y>=b.y+b.h||b.y>=other.y+other.h,
            tag+' touches '+other.id);
        }
      }
      return list;
    };
    for(const idx of [0,80,81,90,107]){
      assert.ok(player.open(idx));
      draw('pause');
      assert.equal(draw('atlas').filter(b=>b.id.startsWith('isle')).length,12);
      draw('hint');
      assert.ok(draw('win',{chapter:Math.floor(idx/9)}).some(b=>b.id==='map'));
    }
    for(let chapter=0;chapter<12;chapter++){
      const buttons=draw('levels',{chapter});
      assert.equal(buttons.filter(b=>b.id.startsWith('level')).length,9);
    }
    for(const chapter of [9,10]){
      assert.ok(player.open(chapter*9));
      player.best.fill(0,chapter*9+3,(chapter+1)*9);
      assert.ok(draw('win',{chapter,fresh:true}).some(b=>b.id==='sail'));
      player.best.fill(80);
    }
    for(let i=0;i<Book.levels.length;i++){
      assert.ok(player.open(i));
      assert.ok(draw('hint',{detail:i<81,rescue:3}).some(b=>b.id==='rescue'));
    }
  }
});

test('mapped levels and screen rotations use the original puzzle ID for a rescue',async()=>{
  const {env}=await boot();
  for(const [index,path,want] of [[17,'RR',1],[16,'RU',0],[16,'REEU',0],[50,'RQU',0]]){
    const id=env.Book.levels[index].id;
    const run=new env.Voyage(env.Book,{getItem:()=>JSON.stringify({level:id,best:{[id]:99}}),setItem:noop});
    for(const world of path)assert.ok(run.play(env.Rules.toScreen(run.state,world)).state);
    assert.equal(run.rescueDistance(),want);
    assert.equal(run.rescue(want+1),false);
    assert.equal(run.state.steps,path.length);
  }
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

test('an older unfinished active save that now solves a revised level reaches the win sheet', async () => {
  const saved = { level: 1, best: { 0: 5 }, paths: { 1: 'UULLURRQ' } };
  const { button, click, save } = await boot({ saved });
  assert.ok(button('advance'));
  click('advance');
  assert.equal(save().level, 2);
  assert.equal(save().best[1], 7);
});

test('entering any level from the map starts fresh from the initial state', async () => {
  const saved = { level: 3, best: { 0: 5, 1: 7, 2: 4 }, still: true };
  const { click, button, swipe, tick, save } = await boot({ saved });
  // Trigger L04 stranded badge, then re-enter L04 from map: must reset state & badge.
  for (const key of 'RRDRU') { swipe(key); tick(); }
  assert.match(button('hint')['aria-label'], /分岔处/);
  assert.equal(save().paths[3], 'RRDRU');
  click('map'); click('isle0'); click('level3');
  assert.equal(button('undo'), undefined);
  assert.equal(button('hint')['aria-label'], '提示');
  assert.deepEqual(save().paths, {});
  // Move on L04, switch to L01, move, return to L04: always starts fresh.
  swipe('R'); tick();
  assert.equal(save().paths[3], 'R');
  click('map'); click('isle0'); click('level0');
  assert.equal(button('undo'), undefined);
  swipe('R'); tick();
  assert.equal(save().paths[0], 'R');
  click('map'); click('isle0'); click('level3');
  assert.equal(button('undo'), undefined);
  assert.deepEqual(save().paths, {});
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

test('all 108 exported solutions clear in Godot chapter order via the actual game controls', async () => {
  const { env, tick, save, swipe, click, button, nodes } = await boot();
  const source = require('../../game/data/levels.json');
  const gd = readFileSync(join(root, 'game/scripts/core/game_data.gd'), 'utf8');
  const order = JSON.parse(gd.match(/^const CHAPTERS := (\[.*\])$/m)[1]);
  const scores = JSON.parse(gd.match(/^const OUTER_STYLES := (\[.*\])$/m)[1]);
  const levels = order.flatMap(i => source.levels.filter(l => l.island === i));
  const { Book, Rules } = env;
  const route=require('../../game/data/voyage.json');
  const extra=require('../../game/data/moonrise.json');
  levels.push(...route.ids.map(id=>extra[id]));
  assert.deepEqual(Array.from(Book.islands), order.map(i=>source.islands[i].name_zh).concat(route.islands.zh));
  assert.deepEqual(Array.from(Book.levels.slice(81),l=>l.name_zh),route.titles.zh);
  assert.deepEqual(Array.from(Book.levels, l => l.id), levels.map(l => l.id));
  assert.equal(Book.levels.length, 108);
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
    const outer=i>=81;
    if(outer){
      assert.equal(level.nudge_zh,levels[i].nudge_zh);
      assert.equal(level.island,Math.floor(i/9));
      assert.equal(save().moonrise,true);
      assert.equal(source.islands[level.track].previous_id,scores[level.island-9]);
    }
    const shadow = new env.Voyage(Book,{getItem:()=>JSON.stringify({level:level.id,best:{[level.id]:99},moonrise:outer}),setItem:noop});
    assert.equal(shadow.index,i);
    for (const key of level.solution) {
      const screen = Rules.toScreen(state, key);
      assert.ok(shadow.play(screen).state);
      assert.equal(shadow.rescueDistance(),0,label+' indicated a false dead end');
      path += screen;
      if (screen === 'Q' || screen === 'E') click(screen);
      else { swipe(screen); tick(); }
      assert.equal(save()[outer?'moonPaths':'paths'][level.id], path, label + ' ' + path);
      state = Rules.step(state, screen);
    }
    tick(4);
    const record = save();
    assert.equal(record[outer?'moonBest':'best'][level.id], path.length, label);
    assert.equal(Object.keys(record.best).length, Math.min(i+1,81), label);
    assert.equal(Object.keys(record.moonBest).length,Math.max(0,i-80),label);
    if(i===80)assert.match(button('advance')['aria-label'],/栖潮洲/);
    if(i<107)click('advance');
  }
  assert.equal(button('advance'), undefined);
  click('map');click('isle11');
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
  for (const [idx,level] of Book.levels.entries()) {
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
  for (const [idx,level] of Book.levels.entries()) {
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
