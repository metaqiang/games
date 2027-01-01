// node tests/mobile_rules.cjs [--sync] from closing-bell. No npm dependencies.
// --sync refreshes the small offline copy of the Godot constants and card tables.
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const assert = require("node:assert/strict");
const { execFileSync } = require("node:child_process");

function desktopTrace() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "bell-oracle-"));
  const file = path.join(dir, "trace.jsonl");
  try {
    execFileSync(process.env.GODOT || "godot", [
      "--headless", "--path", path.join(__dirname, "../game"), "--log-file", path.join(dir, "test.log"),
      "--script", path.join(__dirname, "mobile_rules.gd"), "--", file
    ], { timeout: 60000 });
    return fs.readFileSync(file, "utf8").trim().split("\n").map(s => JSON.parse(s));
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

const [data, ...trace] = desktopTrace();
if (process.argv.includes("--sync")) {
  const file = path.join(__dirname, "../h5/market.js");
  const source = fs.readFileSync(file, "utf8");
  const rows = Object.entries(data).map(([key, value]) => {
    if (key === "ADVICE") return "    ADVICE: " + JSON.stringify(value, null, 2).replaceAll("\n", "\n    ");
    const array = Array.isArray(value) && Array.isArray(value[0]);
    const str = array ? "[\n      " + value.map(v => JSON.stringify(v)).join(",\n      ") + "\n    ]" : JSON.stringify(value);
    return "    " + key + ": " + str;
  });
  const block = "  const C = {\n" + rows.join(",\n") + "\n  };";
  fs.writeFileSync(file, source.replace(/  const C = \{[\s\S]*?\};(?=\n  \/\/ END desktop data)/, () => block));
}

require("../h5/market.js");
for (const [key, value] of Object.entries(data)) {
  assert.deepEqual(Market[key], value, key + " out of sync. Run with --sync.");
}

function compare(g, snapshot) {
  const actual = { deal: String(g._deal_seed), hint: g.opening_hint, save: g.serialize() };
  if (g.phase === "trade") actual.quotes = [g.preview(1, 1), g.preview(1, 2), g.preview(-1, 1), g.preview(-1, 2)];
  for (const field of Object.keys(snapshot)) {
    if (!(field in actual)) actual[field] = g[field];
  }
  assert.deepEqual(actual, snapshot);
}

let g, exchange, last, games = 0, states = 0, won = 0;
function replay() {
  if (!last) return;
  if (last.phase === "won") ++won;
  const copy = new Market();
  assert(copy.restore(last.save));
  compare(copy, last);
  copy.restart();
  assert.equal(copy.day, 1);
  assert.deepEqual(copy.serialize().moves, []);
}

for (const snapshot of trace) {
  if (snapshot.run) {
    replay();
    ++games;
    const { seed, difficulty, candles } = snapshot.run;
    g = new Market();
    exchange = snapshot.exchange;
    assert(g.start(seed, difficulty, candles));
  } else {
    if (g._moves.length !== snapshot.save.moves.length) {
      if (g.phase === "trade") assert(Market.Route._trade(g));
      else if (exchange && g.can_reroll()) assert(g.day % 4 === 2 ? g.bounty() : g.reroll());
      else assert(g.pick(g.day <= Market.MAX_RELICS && g.rewards[2].kind==="relic" ? 2 : 0));
    }
    compare(g, snapshot);
    ++states;
    last = snapshot;
  }
}
replay();
assert.equal(games, 72);
assert(won >= 54);

// Share codes always use the requested seed, including non-safe JS integers.
for (const seed of ["0", "-7", "9223372036854775807", "-9223372036854775808"]) {
  const game = new Market();
  assert(game.start(seed, 2, 8));
  const code = game.share_code();
  assert.equal(code, "CB5-2-8-" + seed);
  assert.deepEqual(Market.parse_setup(" " + code + " ", 0, 3), {level:2, count:8, seed});
  assert.deepEqual(Market.parse_setup(seed, 1, 3), {level:1, count:3, seed});
}
assert.deepEqual(Market.parse_setup(" ", 1, 5), {level:1, count:5, seed:""});
for (const [text, expected] of [["CB5-1-5--0","0"], ["CB5-1-5-01","1"], ["+7","7"], ["001","1"]]) {
  assert.equal(Market.parse_setup(text, 1, 5).seed, expected);
}
for (const text of ["CB4-1-5-42", "CB5-3-5-42", "CB5-1-2-42", "CB5-1-5--", "1.2", "1e8", "9223372036854775808", "-9223372036854775809"]) {
  assert.equal(Market.parse_setup(text, 1, 5), null);
}

// Invalid or interrupted saves must leave the live run untouched.
const saved = g.serialize();
for (const seed of [null, 1, "01", "+1", "-0", "0 ", "9223372036854775808", "-9223372036854775809"]) {
  assert(!g.restore({ ...saved, seed }));
}
for (const moves of [[0], [39], [64], [40, 40], [15], [16], [17], [20, 30, 15, 63, 55], [null], [1.1]]) {
  assert(!g.restore({ ...saved, moves }));
}
assert.deepEqual(g.serialize(), saved);

// Classic runs must not gain a new legal command when loaded in H5.
for (const version of [1, 2, 3]) {
  const legacy = { version, seed: "1", moves: [20, 30, 20] };
  assert(g.restore(legacy));
  assert(!g.bounty());
  assert(!g.restore({ ...legacy, moves: [...legacy.moves, 17] }));
  assert.deepEqual(g.serialize(), legacy);
}

const offer = { version: 4, seed: "0", difficulty: 1, candles: 5, moves: [52, 41, 21, 32, 15, 52, 22] };
assert(g.restore(offer) && g.bounty());
assert.equal(g.win_chain, 0);
assert(g.bounty_active && !g.bounty() && !g.reroll());
assert(g.restore(g.serialize()) && g.pick(2) && g.bounty_active);
assert(g.play(0, 3));
assert.equal(g.preview(-1, 1).bounty_bonus, 0);
assert(g.undo() && g.toggle_contract() && g.play(0, 3));
assert(g.restore(g.serialize()));
assert.equal(g.preview(-1, 2).bounty_bonus, 0);
assert.equal(g.settle(-1, 1).bounty_bonus, Market.BOUNTY_PRIZE);
assert(!g.bounty_active && g.restore(g.serialize()) && !g.bounty_active);
assert.equal(g.last.pnl, 30);
assert(g.restore(offer) && g.bounty());
g._make_contract = () => ({});
assert(g.pick(2) && !g.bounty_active && g.win_chain === Market.BOUNTY_COST);

// Mobile studies use the ordinary trading actions, without special payouts.
const studies = JSON.parse(fs.readFileSync(path.join(__dirname, "../game/data/studies.json"), "utf8"));
for (const study of studies) {
  const m = new Market();
  m.start_classic(1, false, false);
  m.candles = study.tape.length;
  m.deltas = study.tape.slice();
  m.original = study.tape.slice();
  m.hand = study.cards.map(id => m._item(Market.CARDS.find(row => row[0] === id), "card"));
  let solutions = 0;
  function search() {
    for (const side of [1, -1]) {
      const q = m.preview(side, 1);
      if (!q.liquidated && q.pnl === study.goal) ++solutions;
    }
    for (let x = 0; x < m.hand.length; ++x) {
      for (let y = 0; y < m.candles; ++y) {
        if (!m.play(x, y)) continue;
        search();
        assert(m.undo());
      }
    }
  }
  search();
  assert.equal(solutions, 1, study.name);
}
console.log("Godot ↔ H5:", games, "games,", states, "matching states,", won, "wins.");
