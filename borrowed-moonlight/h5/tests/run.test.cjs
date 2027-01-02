// node h5/tests/run.test.cjs
const assert = require('node:assert/strict');
const source = require('../../game/data/levels.json');
require('../rules.js');
require('../run.js');
const {Voyage, Rules} = globalThis;
const book = {
  islands: source.islands,
  levels: source.levels.slice().sort((a, b) => a.island - b.island || a.id - b.id)
};

function memory(raw, key = 'borrowed-moonlight:h5:v2') {
  const data = new Map();
  if (raw !== undefined) data.set(key, raw);
  return {
    calls: 0,
    get raw() { return data.get('borrowed-moonlight:h5:v2'); },
    getItem(k) { return data.has(k) ? data.get(k) : null; },
    setItem(k, text) { data.set(k, text); this.calls++; }
  };
}
function follow(v, path = book.levels[v.index].solution) {
  for (const key of path) {
    const op = v.play(Rules.toScreen(v.state, key));
    assert.ok(!op.error, op.error);
    assert.equal(v.state, op.state);
  }
}
function solve(v, i) {
  assert.ok(v.open(i));
  v.reset();
  follow(v);
  assert.ok(v.won);
  assert.equal(v.best[i], book.levels[i].solution.length);
}
const available = v => v.best.flatMap((score, i) => !score && v.unlocked(i) ? [i] : []);

// Old v1 progress saves are incompatible with v2 and start fresh, while
// preserving local sound and reduced-motion preferences.
{
  const legacy = memory(JSON.stringify({
    starts: 3, level: 26, best: {0: 5, 1: 7, 2: 4, 26: 12}, paths: {26: 'Q'},
    moonBest: {4: 9}, passage: 2, muted: true, still: true
  }), 'borrowed-moonlight:h5:v1');
  const fresh = new Voyage(book, legacy);
  assert.equal(fresh.index, 0);
  assert.equal(fresh.solved, 0);
  assert.equal(fresh.state.steps, 0);
  assert.equal(fresh.canUndo, false);
  assert.equal(fresh.muted, true);
  assert.equal(fresh.still, true);
  assert.ok(fresh.play('Q').state);
  const v2 = JSON.parse(legacy.raw);
  assert.equal(v2.starts, 4);
  assert.equal(v2.level, 0);
  assert.deepEqual(v2.best, {});
  assert.equal(v2.muted, true);
  assert.equal(v2.still, true);
}

// Corrupted or truncated paths in a v2 save stop at the first invalid key.
{
  const storage=memory(JSON.stringify({level:3,best:{0:5,1:7,2:4},paths:{3:'RR?ELDRE'}}));
  const v=new Voyage(book,storage);
  assert.equal(v.state.steps,2);
  assert.equal(v.won,false);
  assert.equal(v.best[3],0);
  v.save();
  assert.equal(JSON.parse(storage.raw).paths[3],'RR');
}

// Main progress stays independent. Even before the finale, all twelve
// islands can be inspected, but no new voyage can start there.
const extra = require('../../game/data/moonrise.json');
const route = require('../../game/data/voyage.json');
const full = {...book, levels:book.levels.concat(route.ids.map(id=>extra[id]))};
{
  const start=new Voyage(full,memory());
  assert.equal(start.visibleIslands,12);
  for(let i=81;i<108;i++)assert.equal(start.open(i),false);
  const storage=memory(JSON.stringify({level:80,best:{80:70}}));
  let player=new Voyage(full,storage);
  assert.equal(player.next(),81);
  for(const [chapter,picks] of [[9,[82,88,89]],[10,[98,91,94]],[11,[107,103,102]]]){
    for(let i=81;i<108;i++)assert.equal(player.unlocked(i),i<(chapter+1)*9);
    for(const [j,n] of picks.entries()){
      assert.ok(player.open(n));
      follow(player,player.level.solution);
      assert.ok(player.won);
      assert.equal(player.lamps(chapter),1+j);
      assert.equal(Math.floor(player.next()/9),chapter);
      assert.equal(player.solved,1);
      assert.equal(player.unlocked((chapter+1)*9),chapter<11&&j===2);
      player=new Voyage(full,storage);
      assert.equal(player.index,n);
    }
  }
  assert.ok(!player.unlocked(108)&&!player.open(108));
}

// All legacy entry points (an empty visit, a saved walk or a best) retain
// access to their stop and any previous island, even after leaving it.
for(const [offset,id] of route.ids.entries()){
  const board=extra[id],i=81+offset,main=book.levels.findIndex(l=>l.id===id);
  const end=(Math.floor(i/9)+1)*9;
  let replay=Rules.init(board);
  for(const key of book.levels[main].solution){
    replay=Rules.step(replay,Rules.toScreen(replay,key));
    if(!replay)break;
    assert.ok(Rules.remaining(replay)>0,'old walkthrough clears new board '+id);
  }
  for(const legacy of [{level:id,moonrise:true},{moonPaths:{[id]:'Q'}},{moonBest:{[id]:17}}]){
    const storage=memory(JSON.stringify(legacy));
    let player=new Voyage(full,storage);
    if(legacy.moonrise)assert.equal(player.index,i);
    for(let n=81;n<108;n++)assert.equal(player.unlocked(n),n<end);
    assert.ok(player.open(i));
    assert.equal(player.record,legacy.moonBest?17:0);
    assert.equal(player.state.steps,0);
    player.reset();
    assert.ok(player.open(0));
    player=new Voyage(full,storage);
    assert.ok(player.unlocked(end-1)&&!player.unlocked(end));
    assert.equal(player.solved,0);
  }
  const storage=memory(JSON.stringify({starts:3,level:id,best:{[id]:78},moonrise:true,
    moonPaths:{[id]:'Q'},paths:{[id]:'E'}}));
  let player=new Voyage(full,storage);
  assert.equal(player.index,i);
  const secondary=player.state;
  player.reset();
  assert.ok(player.undo());
  assert.deepEqual(player.state,secondary);
  assert.ok(player.open(main));
  assert.equal(player.state.steps,0);
  assert.equal(player.canUndo,false);
  assert.ok(player.play('E').state);
  const primary=player.state;
  player.reset();
  player=new Voyage(full,storage);
  assert.ok(player.undo());
  assert.deepEqual(player.state,primary);
  assert.ok(player.open(i));
  assert.equal(player.state.steps,0);
  assert.equal(player.canUndo,false);
  follow(player,board.solution);
  assert.ok(player.won);
  assert.equal(player.record,board.solution.length);
  assert.equal(player.best[main],78);
  assert.equal(player.solved,1);
  const swapped={...full,levels:full.levels.slice()};
  [swapped.levels[81],swapped.levels[i]]=[swapped.levels[i],swapped.levels[81]];
  const resumed=new Voyage(swapped,storage);
  assert.equal(resumed.index,81);
  assert.equal(resumed.record,board.solution.length);
  assert.ok(resumed.won);
}

// The same ID indexes two independent rescue tables.
{
  const board=full.levels[81],id=board.id,main=book.levels.findIndex(l=>l.id===id);
  const start=Rules.init(board),key=board.solution[0],screen=Rules.toScreen(start,key);
  const trap=JSON.stringify({[Rules.positionKey(start)]:key});
  const player=rescues=>new Voyage({...full,rescues}, memory(JSON.stringify({
    level:id,best:{[id]:91},moonrise:true,moonPaths:{[id]:screen}
  })));
  assert.equal(player({[id]:trap}).rescueDistance(),0);
  const applied=player({['+'+id]:trap});
  assert.equal(applied.rescueDistance(),1);
  assert.ok(applied.rescue(1));
  assert.equal(applied.state.steps,0);
  assert.ok(applied.open(main)&&applied.play('Q').state);
  assert.equal(applied.rescueDistance(),0);
  assert.ok(applied.open(81));
  assert.equal(applied.state.steps,0);
  assert.ok(applied.open(main));
  assert.equal(applied.state.steps,0);
}

// A reset is often accidental on a touchscreen. Preserve the last attempt,
// including its own undo path, until the player changes levels or solves it.
{
  const save = memory();
  let player = new Voyage(book, save);
  follow(player, 'RRU');
  const previous = player.state;
  player.reset();
  player.reset();
  assert.equal(player.state.steps, 0);
  assert.equal(player.canUndo, true);
  follow(player, 'Q');
  player = new Voyage(book, save);
  assert.ok(player.undo());
  assert.equal(player.state.steps, 0);
  assert.ok(player.undo());
  assert.deepEqual(player.state, previous);
  assert.ok(player.undo());
  assert.equal(player.state.steps, 2);
  player.reset();
  follow(player);
  player.reset();
  assert.equal(player.canUndo, false, 'a previous win is not an unfinished attempt');
}

// Entering any level (same or different) always starts from the initial state,
// without carrying over previous unfinished moves or reset backups.
{
  const save = memory();
  let player = new Voyage(book, save);
  solve(player, 0);
  player.open(0);
  assert.equal(player.state.steps, 0);
  follow(player, 'RR');
  assert.ok(player.open(0));
  assert.equal(player.state.steps, 0);
  assert.equal(player.canUndo, false);
  follow(player, 'RR');
  assert.ok(player.open(1));
  player = new Voyage(book, save);
  assert.ok(player.open(0));
  assert.equal(player.state.steps, 0);
  assert.equal(player.canUndo, false);
  assert.equal(player.solved, 1);
  assert.equal(player.undo(), false);
}

// New game and persistence, including disabled storage and bad data.
const initial = Rules.init(book.levels[0]);
// The old pier allowed pushing right off the intended line. A migrated save
// must stop at the new wall, ready to complete the first lesson normally.
const oldPier = memory(JSON.stringify({ level: 0, paths: { 0: 'RRRR' } }));
const rescued = new Voyage(book, oldPier);
assert.equal(rescued.state.steps, 2);
assert.ok(rescued.canUndo);
follow(rescued, 'URD');
assert.ok(rescued.won);
assert.equal(JSON.parse(oldPier.raw).paths[0], 'RRURD');

const denied = {getItem() { throw Error('blocked'); }, setItem() { throw Error('quota'); }};
for (const storage of [null, denied, memory('bad JSON'), memory('null'), memory('[]'),
  memory('{"level":-1,"best":{"0":"x","1":-3},"paths":{"0":17},"muted":1,"still":"true"}'),
  memory(JSON.stringify({paths: {0: 'Q'.repeat(100000)}}))]) {
  const v = new Voyage(book, storage);
  assert.deepEqual(v.state, initial);
  assert.equal(v.solved, 0);
  assert.equal(v.muted || v.still || v.canUndo || v.won, false);
  assert.equal(v.undo(), false);
  assert.equal(v.open(-1) || v.open(81) || v.open(1.5) || v.open(1), false);
  assert.equal(v.play('Q').state.steps, 1);
  assert.ok(v.canUndo && v.undo());
  assert.deepEqual(v.state, initial);
  if (!storage || storage === denied) assert.equal(v.save(), false);
}
const storage = memory();
let v = new Voyage(book, storage);
assert.deepEqual(available(v), [0]);
assert.ok(v.play('wrong').error);
assert.equal(storage.calls, 0);
v.still = v.muted = true;
assert.ok(v.save());
assert.ok(v.play('Q').state);
v = new Voyage(book, storage);
assert.ok(v.still && v.muted && v.canUndo);
assert.equal(v.state.steps, 1);
assert.ok(v.undo());
assert.deepEqual(new Voyage(book, storage).state, initial);
const malformed = JSON.parse(storage.raw);
malformed.paths[0] = 'Q?Q';
v = new Voyage(book, memory(JSON.stringify(malformed)));
assert.equal(v.state.steps, 1);
assert.ok(v.canUndo);

// A win persists on reload. A replay cannot double-count it or worsen best.
v = new Voyage(book, storage);
follow(v, 'QE' + book.levels[0].solution);
assert.equal(v.best[0], book.levels[0].solution.length + 2);
v = new Voyage(book, storage);
assert.ok(v.won && !v.canUndo && !v.undo() && v.play('Q').error);
assert.ok(v.open(0));
assert.deepEqual(v.state, initial);
solve(v, 0);
v.reset();
follow(v, 'QE' + book.levels[0].solution);
assert.equal(v.best[0], book.levels[0].solution.length);
assert.equal(v.solved, 1);
for (let i = 1; i < 5; i++) {
  assert.deepEqual(available(v), [i]);
  assert.equal(v.next(), i);
  solve(v, i);
}
assert.deepEqual(available(v), [5, 6, 9]);
assert.ok(v.open(5));
follow(v, book.levels[5].solution.slice(0, 3));
assert.ok(v.open(6));
follow(v, 'Q');
v = new Voyage(book, storage);
assert.equal(v.index, 6);
assert.equal(v.state.steps, 1);
assert.ok(v.open(5));
assert.equal(v.state.steps, 0);
assert.equal(v.canUndo, false);
assert.ok(v.open(6));
assert.equal(v.state.steps, 0);
assert.equal(v.canUndo, false);
solve(v, 6);
assert.deepEqual(available(v), [5, 7, 9]);
assert.equal(v.next(), 7);

// Same progress follows stable IDs rather than the position in a new book.
const reordered = {...book, levels: book.levels.slice()};
[reordered.levels[5], reordered.levels[6]] = [reordered.levels[6], reordered.levels[5]];
const other = new Voyage(reordered, storage);
assert.equal(other.index, 5);
assert.equal(other.best[5], v.best[6]);
assert.ok(other.open(6));
assert.equal(other.state.steps, 0);

for (let i = 9; i < 12; i++) {
  assert.deepEqual(available(v), [5, 7, i]);
  solve(v, i);
}
assert.deepEqual(available(v), [5, 7, 12, 13]);
solve(v, 13);
assert.deepEqual(available(v), [5, 7, 12, 14]);
solve(v, 14);
assert.deepEqual(available(v), [5, 7, 12, 15, 18]);
while (v.solved < book.levels.length) {
  const count = v.solved;
  const i = v.next();
  assert.ok(i >= 0 && !v.best[i]);
  solve(v, i);
  v = new Voyage(book, storage);
  assert.equal(v.solved, count + 1);
}
assert.equal(v.solved, 81);
assert.equal(v.next(), -1);
assert.deepEqual(available(v), []);
assert.ok(v.best.every((score, i) => score === book.levels[i].solution.length));
console.log('Voyage: 81 main + 27 offshore, branching unlocks, legacy saves, replay, undo, resume and storage failure tests passed.');
