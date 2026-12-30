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

function memory(raw) {
  return {
    raw, calls: 0,
    getItem() { return this.raw; },
    setItem(_, text) { this.raw = text; this.calls++; }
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

// A replay in progress is also a live save. Only completed solutions start
// fresh when reopened. Navigating the map must not throw away a best attempt.
{
  const save = memory();
  let player = new Voyage(book, save);
  solve(player, 0);
  player.open(0);
  assert.equal(player.state.steps, 0);
  follow(player, 'RR');
  const previous = player.state;
  assert.ok(player.open(0));
  assert.deepEqual(player.state, previous);
  assert.ok(player.open(1));
  player = new Voyage(book, save);
  assert.ok(player.open(0));
  assert.deepEqual(player.state, previous);
  assert.equal(player.solved, 1);
  assert.ok(player.undo());
  assert.equal(player.state.steps, 1);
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
const partial = v.state;
assert.ok(v.open(6));
follow(v, 'Q');
v = new Voyage(book, storage);
assert.equal(v.index, 6);
assert.equal(v.state.steps, 1);
assert.ok(v.open(5));
assert.deepEqual(v.state, partial);
assert.ok(v.undo());
assert.equal(v.state.steps, 2);
assert.ok(v.open(6));
assert.ok(v.undo());
assert.equal(v.state.steps, 0);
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
assert.equal(other.state.steps, 2);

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
console.log('Voyage: 81 levels, branching unlocks, replay, undo, resume and storage failure tests passed.');
