// node h5/tests/rules.test.cjs [--godot]
// The optional oracle mode also tests every alternative input along the
// solutions and seeded off-route walks against the unmodified desktop engine.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const {execFileSync} = require('node:child_process');
const game = path.resolve(__dirname, '../../game');
const data = path.join(game, 'data/levels.json');
const {levels} = require(data);
require('../rules.js');
const R = globalThis.Rules;

function runOracle(tmp) {
  fs.writeFileSync(path.join(tmp, 'project.godot'), 'config_version=5\n');
  fs.copyFileSync(data, path.join(tmp, 'levels.json'));
  fs.copyFileSync(path.join(game, 'scripts/core/puzzle_engine.gd'), path.join(tmp, 'puzzle_engine.gd'));
  fs.copyFileSync(path.join(__dirname, 'rules_reference.gd'), path.join(tmp, 'rules_reference.gd'));
  execFileSync(process.env.GODOT || 'godot', ['--headless', '--log-file', path.join(tmp, 'engine.log'),
    '--path', tmp, '--script', 'res://rules_reference.gd'],
    {stdio: 'inherit', timeout: 120000});
}

// H5 adds source color and direction for rendering. Compare every other
// field, including intermediate teleport states, waves, errors and counters.
function compareLight(g, expected) {
  const actual = R.light(g), m = g.worlds[0];
  for (const ray of [...expected.rays, ...expected.blocked, ...expected.air]) ray.blue = ray.i === m.b;
  for (const miss of expected.air) miss.d = (g.view + 2) % 4;
  assert.deepEqual(actual, expected);
}
let official = 0, actions = 0, rejected = 0, random = 0;
function checkAction(g, [screen, world, expected, light]) {
  const old = JSON.stringify(g);
  const op = R.command(g, screen);
  assert.equal(R.toWorld(g, screen), world);
  assert.equal(R.toScreen(g, world), screen);
  if (expected.auto) {
    const b = expected.arrived.worlds[0].b;
    for (const r of expected.auto.shadows_by_layer[0]) r.blue = r.i === b;
    for (const r of expected.auto.shadows) r.blue = r.i === b;
  }
  assert.deepEqual(op, expected);
  if (op.error) {
    assert.equal(R.step(g, screen), null);
    rejected++;
  } else {
    compareLight(op.state, light);
    assert.deepEqual(R.step(g, screen), op.state);
  }
  assert.equal(JSON.stringify(g), old, 'a move mutated the undo snapshot');
  actions++;
  return op.state || g;
}

function test(level, tmp) {
  let g = R.init(level);
  const states = [g], rows = tmp ? fs.readFileSync(path.join(tmp, level.id + '.ndjson'), 'utf8').trim().split('\n') : [];
  let row = 0;
  if (tmp) {
    const [initial, light] = JSON.parse(rows[row++]);
    assert.deepEqual(g, initial);
    compareLight(g, light);
  }
  for (const key of level.solution) {
    assert.ok(R.remaining(g) > 0);
    if (tmp) for (let i = 0; i < 6; i++) checkAction(g, JSON.parse(rows[row++]));
    const old = JSON.stringify(g), screen = R.toScreen(g, key);
    assert.equal(R.toWorld(g, screen), key);
    const next = R.step(g, screen);
    assert.ok(next, 'rejected solution step ' + (g.steps + 1));
    assert.equal(next.steps, g.steps + 1);
    assert.equal(JSON.stringify(g), old);
    states.push(next);
    g = next;
    official++;
  }
  assert.equal(R.remaining(g), 0);
  while (row < rows.length) {
    const input = JSON.parse(rows[row++]);
    if (input[4] >= 0) g = states[input[4]];
    g = checkAction(g, input);
    random++;
  }
}

const tmp = process.argv.includes('--godot') ? fs.mkdtempSync(path.join(os.tmpdir(), 'moon-rules-')) : null;
try {
  assert.equal(levels.length, 81);
  if (tmp) runOracle(tmp);
  for (const level of levels) {
    try { test(level, tmp); }
    catch (e) {
      console.error('Failed on', level.id + 1, level.name_zh, 'after', actions, 'comparisons');
      throw e;
    }
  }
  console.log(levels.length + ' solutions, ' + official + ' steps verified');
  if (tmp) console.log(actions + ' Godot comparisons including ' + random + ' off-route inputs and ' + rejected + ' rejections');
} finally {
  if (tmp) fs.rmSync(tmp, {recursive: true, force: true});
}
