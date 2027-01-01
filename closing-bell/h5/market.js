// Same market and action-log format as game/market.gd. No network or DOM needed.
(() => {
  "use strict";

  // BEGIN desktop data — refresh with node tests/mobile_rules.cjs --sync
  const C = {
    ADVICE: {
      "AUDITS": {
        "4": {
          "absorb": "单边市押涨时，就算只跌 1 点，也会另扣 $5。",
          "damp": "单边市押涨时，跌幅降到 1 点，也照样每根扣 $5。",
          "double": "单边市押错一根就扣 $5。加码只能让涨跌幅翻倍。",
          "echo": "单边市押涨时，找一涨一跌，选左边就能少扣 $5。",
          "ends": "单边市押涨时，首尾都跌就选一根涨的，能同时改掉两根。",
          "fix": "单边市押涨时，找一涨一跌，选左边，两根都涨 6 点。",
          "flip": "单边市每押错一根扣 $5。押涨就把跌改成涨。",
          "follow": "单边市押涨时，遇到跌、涨、跌，选中间能少扣 $10。",
          "front": "单边市把涨的移到最前，跌的根数却不会少。",
          "invert": "单边市押涨时，两根连跌就选左边，让两根都涨。",
          "limit": "单边市押涨时，选右边在跌的那根，别把涨翻成跌。",
          "mirror": "单边市押涨时，先看看要翻的几根里，跌的是不是更多。",
          "pair": "单边市押涨时，要选连涨的两根。跌的翻倍会亏更多。",
          "pivot": "单边市押涨时，若最后几根连跌，选这几根里的第一根。",
          "rally": "单边市押涨时，给涨的放量，跌的仍每根扣 $5。",
          "rebound": "单边市拿回潮能赚 $10，但押错第一根也要扣 $5。",
          "spread": "单边市押涨，碰到跌、涨、跌，选中间让三根都涨。",
          "swing": "单边市押错一根扣 $5。摆锤每次变换涨跌只赚 $3。",
          "twins": "单边市押涨时，两根连跌就选右边，让两根都涨。",
          "wave": "单边市若全涨就押涨，全跌就押跌。既免罚又赚 $10。"
        },
        "8": {
          "absorb": "熔断夜，+4 和右边的 −3 合成 +7 也要受罚。",
          "ceiling": "熔断夜，每根 9 点能赚 $4，却要扣 $9。",
          "damp": "熔断夜，选涨的就能把跌幅都降到 1 点，跌的都免罚。",
          "double": "熔断夜，选 3 点以内的。4 点翻倍要扣 $9。",
          "echo": "熔断夜，把左边的 +6 复制给右边的 +8 可免罚。",
          "ends": "熔断夜，选 6 点以内的，开头和结尾就都不用交罚款。",
          "fix": "熔断夜，两根都改成 6 点，刚好不用扣钱。",
          "flip": "熔断夜，+7 翻成 −7，还是会扣 $9。",
          "follow": "熔断夜，跟风只改涨跌，不改变幅度和罚款。",
          "front": "熔断夜，抢跑加 4 点，选 2 点以内的能免罚。",
          "invert": "熔断夜，选 −5 把右边的 +8 改成 +5 免罚。",
          "limit": "熔断夜，变成 9 点就扣 $9。先看翻转右边值不值。",
          "match": "熔断夜，用复写选开头的 +6，前两根能凑一对又免罚。",
          "mirror": "熔断夜，镜像把 −7 改成 +7 也要扣 $9。",
          "pair": "熔断夜，两根都得看。翻倍前超过 3 点的会受罚。",
          "pivot": "熔断夜，拐点只改涨跌。超过 6 点的每根仍扣 $9。",
          "rally": "熔断夜，选涨的，+5 和 +6 都会超过 6 点。",
          "spread": "熔断夜，两边都超过 6 点，中间没超过，就选中间。",
          "twins": "熔断夜，两根各加 3 点，原来有 4 点的就会受罚。"
        },
        "12": {
          "absorb": "锯齿盘，选 +4，右边是 −3，合并后还是一涨一跌。",
          "bookend": "锯齿盘，首尾相同能赚回环的 $10。首尾不算相邻。",
          "damp": "锯齿盘，选涨的，跌幅降到 1 点也有涨跌交替奖励。",
          "double": "锯齿盘，押涨就给涨的加码。涨跌顺序不变，奖罚也不变。",
          "echo": "锯齿盘，选最后一根能改掉第一根。算钱时首尾不算相邻。",
          "ends": "锯齿盘，首尾不算相邻。要看它们各自和谁挨着。",
          "fix": "锯齿盘，选最后一根会让首尾一样。算钱时首尾不算相邻。",
          "flip": "锯齿盘，三根连涨，把中间改成跌，就能连赚两次 $8。",
          "follow": "锯齿盘，涨、跌、涨能赚两次 $8，别改成三根连跌。",
          "front": "锯齿盘，移到最前以后，看看还有几处涨跌交替。",
          "invert": "锯齿盘，选最后一根可改第一根。首尾相同不扣钱。",
          "limit": "锯齿盘，三根连涨，选第一根就能改成涨、跌、涨。",
          "match": "锯齿盘，+3 紧挨 −3，加上双生共赚 $12。",
          "mirror": "锯齿盘，遇到 +6、+2、+6，选 +6 让中间跌。",
          "pair": "锯齿盘，双押不改变涨跌顺序。押涨时小心把跌幅也翻倍。",
          "pivot": "锯齿盘，两根连涨就从第二根翻起，变成一涨一跌。",
          "rally": "锯齿盘，放量只改幅度，不影响涨跌交替的奖励。",
          "spread": "锯齿盘，三根连涨扣两次钱。试试选第一根或最后一根。",
          "swing": "锯齿盘，每次涨跌交替，加上摆锤共赚 $11。",
          "twins": "锯齿盘，翻转两根后，再看它们与外侧两根是否一涨一跌。",
          "wave": "锯齿盘，全涨赚潮头的 $10，每两根连涨扣 $8。"
        }
      },
      "BASICS": {
        "absorb": "选 +4，右边是 −3，两根就变成 +7 和 −1。",
        "bear": "涨跌差不多时，试试把开头的涨改成跌，再押跌。",
        "bookend": "用复写选最后一根，第一根就会跟它一样。",
        "buffer": "单倍亏 10 点才停手，双倍亏 5 点才停手。",
        "bull": "涨跌差不多时，试试把开头的跌改成涨，再押涨。",
        "ceiling": "用加码把 +5 变成 +9，就能拿到天台的 $4。",
        "damp": "押涨时，选一根涨的，每根跌的就只跌 1 点。",
        "dividend": "连押双倍后改押单倍，能赚股息，下次双倍也少交手续费。",
        "double": "先把 +3 加到 +6，再用复写让右边也变 +6。",
        "echo": "选最后一根，右边就是第一根。两根会变得一样。",
        "ends": "押涨时，开头和结尾都跌，就选中间涨得最多的那根。",
        "fix": "选最后一根，右边就是第一根。它涨，两根都涨 6 点。",
        "flip": "押涨时，先把开头的跌改成涨，免得太早停手。",
        "follow": "遇到跌、涨、跌，选中间就能让三根都涨。",
        "front": "押涨时，把涨得多的那根移到最前，能多扛几次跌。",
        "invert": "两根连跌时，选左边那根，两根就都涨。",
        "limit": "押涨时找一涨一跌，选左边就能让两根都涨。",
        "match": "+3 和 −3 挨在一起也算一对，能多赚 $4。",
        "mirror": "选 +4，+3 会变成 −3，−4 却不会变。",
        "pair": "两根 +4 挨在一起，选左边，两根都变 +8。",
        "pivot": "押涨时，最后三根都跌，就选倒数第三根。",
        "rally": "押涨时，先用跟风把跌改成涨，再选涨的放量。",
        "rebate": "连押双倍仍会加收手续费。中间押一次单倍就能重置。",
        "rebound": "押涨时，第一根要跌，最后一根要涨。别提前停手。",
        "spread": "遇到 −2、+5、−3，选中间，三根都变 +5。",
        "swing": "三根连涨，把中间改成跌，摆锤就能多赚 $6。",
        "twins": "两根连跌时，选右边那根，两根就都涨。",
        "watch": "出第二张牌前想想，这张牌能多赚 $7 吗？",
        "wave": "只有两根跌，中间隔一根涨，就用跟风选中间那根。"
      },
      "BOUNTY": {
        "absorb": "追赏若遇「针眼」，只能让右边这一根变成 1 点。",
        "bear": "追赏若要连跌，可以试试押跌，熊爪再加 $6。",
        "bookend": "追赏若遇「回声」，首尾相同还能赚回环的 $10。",
        "buffer": "提前停手就没追赏。气囊能让你多撑 2 点。",
        "bull": "追赏若要连涨，可以试试押涨，牛角再加 $6。",
        "ceiling": "追赏若遇「孤峰」，那根 9 点还能赚天台的 $4。",
        "damp": "追赏若遇「针眼」，若只有一根跌，选涨的试试。",
        "dividend": "单倍不容易提前停手，拿追赏还能多赚 $10 股息。",
        "double": "追赏若遇「孤峰」，选一根 +5 翻倍就能到 +9。",
        "echo": "追赏若遇「回声」，选最后一根，第一根就会跟它一样。",
        "ends": "追赏若遇「回声」，复制到首尾后，留意会不会提前停手。",
        "fix": "追赏若遇「双影」，选第一根凑一对。首尾不算相邻。",
        "flip": "追赏若遇「拉锯」，试着把三根连涨的中间那根改成跌。",
        "follow": "追赏若遇「抢先」，选第二根，让前三根全涨或全跌。",
        "front": "追赏若遇「退潮」，移走一根，让最后三根幅度逐个减小。",
        "invert": "追赏若遇「回声」，选最后一根，翻面后会复制到第一根。",
        "limit": "追赏若遇「孤峰」，只能有一根涨或跌 9 点。",
        "match": "追赏若遇「双影」，相邻两根一样，双生还能多赚 $4。",
        "mirror": "追赏若遇「窄门」，翻转后合计要在 −3 到 +3。",
        "pair": "追赏若遇「双响」，试试把相邻两根 4 点都翻倍。",
        "pivot": "追赏若遇「一边倒」，先涨后跌就选第一根跌的。",
        "rally": "追赏若遇「双响」，加 2 后要恰好两根达到 7 点。",
        "rebate": "押双倍也只能多拿 $12 追赏，还要交手续费。",
        "rebound": "追赏若遇「对手」，试试单倍，按最后一根的方向押。",
        "spread": "追赏若遇「抢先」，选第二根，前三根就会完全一样。",
        "swing": "追赏若遇「拉锯」，每次涨跌交替，摆锤再加 $3。",
        "twins": "追赏若遇「双响」，两个 −4，选右边都变 +7。",
        "watch": "先签约，出一张牌完成密约。拿追赏还能多赚 $7。",
        "wave": "追赏若遇「一边倒」，全涨或全跌还能赚潮头的 $10。"
      },
      "PAIRS": {
        "bookend": {
          "ends": "有回环时，复制到首尾，走到最后能多赚 $10。",
          "fix": "有回环时，选最后一根。它若涨，首尾就都涨 6 点。",
          "invert": "有回环时，选最后一根。它翻面后会复制到第一根。"
        },
        "buffer": {
          "rebound": "有气囊时，单倍押涨，开头跌 9 点也能等到下一根。"
        },
        "ceiling": {
          "absorb": "有天台时，+5 加上右边的 4 点，凑到 +9。",
          "front": "有天台时，把 +5 移到最前，变成 +9 就有奖。",
          "limit": "有天台时，把靠前的改成 9 点，免得还没算到就停手。",
          "pair": "有天台时，两个 +5 一起翻倍，都到 +9 就有奖。",
          "rally": "有天台时，选涨的，+7 和 +8 都会变成 +9。",
          "twins": "有天台时，两个 −6 挨着，选右边就都变 +9。"
        },
        "match": {
          "damp": "有双生时，选涨的，让相邻两根跌的都跌 1 点来凑对。",
          "fix": "有双生时，选第一根，前两根都变成 6 点，能凑一对。",
          "invert": "有双生时，选第一根，翻面后复制给第二根就能凑一对。",
          "spread": "有双生时，选中间那根，三根一样就能凑两对。"
        },
        "rebound": {
          "buffer": "有回潮时，单倍押涨，开头跌 8 点也能等下一根。"
        },
        "wave": {
          "ends": "有潮头时，若只有首尾在跌，选一根涨的就能全涨。",
          "spread": "有潮头时，若只有两根跌，中间隔一根涨，就选中间那根。"
        }
      }
    },
    BELL_FINAL: 15,
    BELL_FIRST: 11,
    BELL_PRIZE: 6,
    BOSS_NAMES: ["单边市","熔断夜","锯齿盘"],
    BOSS_RULES: ["每押错一根扣 $5","每根幅度超过 6 扣 $9","相邻两根反向 +$8，同向 −$8"],
    BOUNTY_COST: 2,
    BOUNTY_MOVE: 17,
    BOUNTY_PRIZE: 12,
    CARDS: [
      ["flip","翻面","把涨变跌，把跌变涨"],
      ["double","加码","这根涨跌幅翻倍，最多 9"],
      ["echo","复写","把这根复制到右边一根"],
      ["follow","跟风","让左右两根跟这根同涨同跌"],
      ["pivot","拐点","从这根起，涨跌全部反过来"],
      ["mirror","镜像","幅度比这根小的都反转涨跌"],
      ["limit","封板","这根幅度变 9，右边翻面"],
      ["rally","放量","和这根同涨或同跌的\n幅度都加 2"],
      ["absorb","并购","这根加上右边一根的幅度\n右边那根幅度降至 1"],
      ["invert","倒签","这根翻面后复制给右边一根"],
      ["front","抢跑","移到最前，幅度加 4"],
      ["spread","传染","把这根复制给左右两根"],
      ["pair","双押","这根和右边一根都翻倍"],
      ["damp","风控","和这根反向的幅度都变 1"],
      ["ends","包抄","把这根复制到开头和末尾"],
      ["twins","对敲","这根和左边一根一起翻面\n两根幅度各加 3"],
      ["fix","定盘","这根和右边一根幅度变 6\n都跟这根同涨同跌"]
    ],
    CARD_CASH: 14,
    CHALLENGE: 2,
    CONTRACTS: [
      ["saw","拉锯","每根涨跌交替",16],
      ["rush","抢先","前三根全涨或全跌",10],
      ["finish","尾盘","后三根全涨或全跌",10],
      ["peak","孤峰","恰好一根幅度为 9",12],
      ["equal","回声","首尾涨跌和幅度都相同",13],
      ["opposite","对手","首尾幅度相同，方向相反",17],
      ["run","一边倒","全部同涨或同跌",9],
      ["balance","窄门","合计为 −3 到 +3（含）",22],
      ["turn","回头","涨跌方向恰好变两次",13],
      ["twice","双响","幅度达到 7 或以上的恰好两根",14],
      ["tiny","针眼","恰好一根幅度为 1",13],
      ["twins","双影","有相邻两根数值完全相同",12],
      ["fade","退潮","最后三根幅度逐根减小",15],
      ["rise","潮汐","前三根幅度逐根变大",15]
    ],
    DEFAULT_CANDLES: 5,
    DIFFICULTIES: ["轻松","标准","挑战"],
    EASY: 0,
    INITIAL: 100,
    LAST_DAY: 12,
    LEGACY_TARGETS: [200,370,600],
    MARGIN_FEE: 8,
    MAX_CANDLES: 8,
    MAX_DEALS: 8,
    MAX_MOVES: 47,
    MAX_PLAYS: 2,
    MAX_RELICS: 5,
    MAX_REROLLS: 5,
    MIN_CANDLES: 3,
    OPENING: [-4,3,2,-2,4],
    OPENING_ATTEMPTS: 96,
    PLAY_BASE: 40,
    RELICS: [
      ["buffer","气囊","强平线再放宽 2 点"],
      ["rebate","回扣","押双倍少交 $5 手续费"],
      ["dividend","股息","押单倍多赚 $10"],
      ["bull","牛角","押涨多赚 $6"],
      ["bear","熊爪","押跌多赚 $6"],
      ["swing","摆锤","每次由涨转跌或由跌转涨\n多赚 $3"],
      ["bookend","回环","首尾涨跌和幅度都相同\n多赚 $10"],
      ["ceiling","天台","幅度为 9 的每根赚 $4"],
      ["wave","潮头","全部同涨或同跌赚 $10"],
      ["match","双生","相邻幅度相同，每对赚 $4"],
      ["rebound","回潮","押错第一根，押对最后一根\n多赚 $10"],
      ["watch","怀表","只出一张牌多赚 $7"]
    ],
    REROLL_COST: 2,
    REROLL_MOVE: 16,
    RESERVE_SEED: 1,
    STANDARD: 1,
    STARTER_COUNT: 5,
    STOP: [8,3],
    STREAK_FEE: 10,
    TARGETS: [175,350,600],
    VERSION: 5,
    _balance: {"audit_targets":[[160,310,520],[175,350,600],[205,405,675]],"bounty":{"cost":2,"prize":12},"difficulties":["轻松","标准","挑战"],"per_extra_candle":[5,15,30],"season":{"card_only_interval":4,"collectible_windows":[[2,3],[5,6],[8,9]],"patterns":[["free","free","free"],["free","runs","pairs"],["free","mirror","alternating"]]}}
  };
  // END desktop data

  const { abs, sign } = Math;
  const sum = values => values.reduce((a, b) => a + b, 0);
  const grow = (v, n) => sign(v) * Math.min(9, abs(v) + n);
  const pass = () => ({ x: -1, y: -1 });
  const inRange = (n, a, b) => Number.isInteger(n) && n >= a && n <= b;

  // Godot 4's RandomNumberGenerator uses PCG32. Only its internal state and
  // the xor of the nightly seeds need 64 bits. JSON saves use decimal strings.
  const inc = 1442695040888963407n * 2n + 1n;
  class Rng {
    constructor(seed) {
      this.state = BigInt.asUintN(64, BigInt(seed) + inc);
      this.next();
    }

    next() {
      const s = this.state;
      this.state = BigInt.asUintN(64, s * 6364136223846793005n + inc);
      const word = Number(BigInt.asUintN(32, ((s >> 18n) ^ s) >> 27n));
      const r = Number(s >> 59n);
      return ((word >>> r) | (word << (-r & 31))) >>> 0;
    }

    index(count) {
      // A single remaining item consumes no draw in randi_range(0, 0).
      if (count === 1) return 0;
      const low = 0x100000000 % count;
      let n;
      do { n = this.next(); } while (n < low);
      return n % count;
    }

    draw(pool) {
      return pool.splice(this.index(pool.length), 1)[0];
    }
  }

  function validSeed(s) {
    if (Number.isSafeInteger(s)) return true;
    if (typeof s !== "string" || s.length > 20 || !/^-?\d+$/.test(s)) return false;
    return String(BigInt.asIntN(64, BigInt(s))) === s;
  }

  // A witness is an actual playthrough on a disposable account. Ordering and
  // strict tiebreaks match game/route.gd so that rejected seeds match as well.
  function bestEdit(g) {
    let best = { pnl: -Infinity };
    function consider(tape, x, y) {
      for (const side of [1, -1]) {
        for (const stake of [1, 2]) {
          const { pnl } = g.preview_deltas(tape, side, stake);
          if (pnl > best.pnl) best = { pnl, side, stake, x, y };
        }
      }
    }
    consider(g.deltas, -1, -1);
    for (let x = 0; x < g.hand.length; ++x) {
      if (g.used.includes(x)) continue;
      for (let y = 0; y < g.candles; ++y) {
        const tape = g.inspect_card(x, y);
        if (tape.length) consider(tape, x, y);
      }
    }
    return best;
  }

  const Route = {
    _trade(g) {
      if (g.day === 1) {
        const first = g.opening_hint;
        if (!g.play(first.x, first.y)) return false;
        const second = g.bell_follow_up(1, 1);
        if (!g.play(second.x, second.y)) return false;
        const stake = g.preview(1, 2).pnl > g.preview(1, 1).pnl ? 2 : 1;
        return g.settle(1, stake).bell_bonus === C.BELL_PRIZE;
      }
      const moves = [];
      let best;
      for (let step = 0; step < g.play_limit(); ++step) {
        best = bestEdit(g);
        if (best.x < 0) break;
        if (!g.play(best.x, best.y)) return false;
        moves.push(best);
      }
      if (g.contract.id) {
        for (let i = 0; i < moves.length; ++i) if (!g.undo()) return false;
        if (!g.toggle_contract()) return false;
        const deal = bestEdit(g);
        if (deal.pnl > best.pnl) {
          best = deal;
          moves.length = 0;
          if (deal.x >= 0) moves.push(deal);
        } else if (!g.toggle_contract()) return false;
        for (const { x, y } of moves) if (!g.play(x, y)) return false;
      }
      return g.settle(best.side, best.stake).pnl === best.pnl;
    },

    try_clear(g) {
      while (g.phase === "trade") {
        if (!Route._trade(g)) return false;
        if (g.phase !== "reward") break;
        const relic = g.day <= C.MAX_RELICS && g.rewards[2].kind === "relic";
        if (!g.pick(relic ? 2 : 0)) return false;
      }
      return g.phase === "won" && g.day === C.LAST_DAY;
    }
  };

  class Market {
    constructor() {
      this.phase = "";
      this.bounty_active = false;
      this.bells = true;
      this.legacy = this.signed_contract = this.rerolled = false;
      this.day = this.act = this.target = this.capital = this.win_chain = this.streak = 0;
      this.boss = this.rule = "";
      this._version = C.VERSION;
      this.difficulty = C.STANDARD;
      this.candles = C.DEFAULT_CANDLES;
      this.run_seed = 0;
      this.opening_hint = pass();
      this.goals = C.TARGETS.slice();
      this.contract = {};
      this.last = {};
      this.deltas = [];
      this.original = [];
      this.hand = [];
      this.rewards = [];
      this.used = [];
      this.deck = [];
      this.relics = [];
      this._moves = [];
    }

    static valid_setup(level, count) {
      return inRange(level, 0, C.DIFFICULTIES.length - 1) && inRange(count, C.MIN_CANDLES, C.MAX_CANDLES);
    }

    // Keep the decimal text through JSON and BigInt. A copied code describes
    // the original request, not the internal deal chosen by the win check.
    static parse_setup(text, level, count) {
      const value = text.trim();
      const code = /^CB(\d+)-(\d)-(\d)-([+-]?\d{1,19})$/i.exec(value);
      if (code) {
        if (code[1] !== String(C.VERSION)) return null;
        level = Number(code[2]);
        count = Number(code[3]);
      }
      const raw = code ? code[4] : value;
      if (raw && !/^[+-]?\d{1,19}$/.test(raw)) return null;
      const seed = raw ? String(BigInt(raw)) : "";
      if (!Market.valid_setup(level, count) || (seed && !validSeed(seed))) return null;
      return { level, count, seed };
    }

    share_code() {
      return `CB${this._version}-${this.difficulty}-${this.candles}-${this.run_seed}`;
    }

    static targets_for(level, count) {
      return C._balance.audit_targets[level].map((base, i) =>
        base + (count - C.DEFAULT_CANDLES) * C._balance.per_extra_candle[i]);
    }

    start(seed, level = C.STANDARD, count = C.DEFAULT_CANDLES) {
      return this._start_version(seed, level, count, C.VERSION);
    }

    _start_version(seed, level, count, version) {
      if (!validSeed(seed) || !Market.valid_setup(level, count)) return false;
      const trial = new Market();
      const seeds = new Rng(seed);
      for (let i = 0; i <= C.MAX_DEALS; ++i) {
        const deal = !i ? seed : i === C.MAX_DEALS ? C.RESERVE_SEED : seeds.next();
        trial._begin(seed, version, level, count, deal);
        if (trial.opening_hint.x >= 0 && Route.try_clear(trial)) {
          this._begin(seed, version, level, count, deal);
          return true;
        }
      }
      return false;
    }

    start_classic(seed, legacy = false, bells = true) {
      if (!validSeed(seed)) return false;
      this._begin(seed, legacy ? 1 : bells ? 3 : 2, C.STANDARD, C.DEFAULT_CANDLES, seed);
      return true;
    }

    setup_label() {
      const label = this._version >= 4 ? C.DIFFICULTIES[this.difficulty] : "旧版";
      return label + " · " + this.candles + " 根 K 线";
    }

    restart() {
      if (this.phase) this._begin(this.run_seed, this._version, this.difficulty, this.candles, this._deal_seed);
    }

    _begin(seed, version, level, count, deal) {
      this._version = version;
      this.difficulty = level;
      this.candles = count;
      this.legacy = version === 1;
      this.bells = version >= 3;
      this.goals = version >= 4 ? Market.targets_for(level, count) : (this.legacy ? C.LEGACY_TARGETS : C.TARGETS).slice();
      this.run_seed = seed;
      this._deal_seed = deal;
      this.opening_hint = pass();
      this.contract = {};
      this.capital = C.INITIAL;
      this.streak = 0;
      this.win_chain = 0;
      this.bounty_active = false;
      this.day = 1;
      this._moves = [];
      this._owned = new Set();
      this.deck = [];
      this.relics = [];
      this.last = {};
      for (let i = 0; i < C.STARTER_COUNT; ++i) this._acquire(this._item(C.CARDS[i], "card"));
      this._schedule();
      this._open_day();
      if (version >= 5) {
        this.deck = this.hand.slice();
        this._owned = new Set(this.deck.map(card => card.id));
      }
    }

    _schedule() {
      this._patterns = [];
      this._relic_nights = [];
      if (this._version < 5) return;
      const cfg = C._balance.season;
      const schedule = new Rng(BigInt(this._deal_seed) ^ 0x2d872n);
      if (schedule.index(cfg.card_only_interval)) {
        for (const [lo, hi] of cfg.collectible_windows) this._relic_nights.push(lo + schedule.index(hi - lo + 1));
      }
      for (const chapter of cfg.patterns) {
        const pool = chapter.slice();
        while (pool.length) this._patterns.push(schedule.draw(pool));
        this._patterns.push("free");
      }
    }

    _shape_tape(tape) {
      const n = tape.length, first = sign(tape[0]);
      switch (this._patterns[this.day - 1]) {
        case "runs":
          for (let i=0; i<n; ++i) tape[i] = abs(tape[i]) * (2*i<n ? first : -first);
          break;
        case "pairs":
          for (let i=1; i<n; i+=2) tape[i] = -tape[i - 1];
          break;
        case "mirror":
          for (let i=0; i<(n>>1); ++i) tape[n-i-1] = -tape[i];
          break;
        case "alternating":
          for (let i=0; i<n; ++i) tape[i] = abs(tape[i]) * (i%2 ? -first : first);
          break;
      }
    }

    _item([id, name, desc], kind) {
      return { id, name, desc, kind };
    }

    _acquire(item) {
      this._owned.add(item.id);
      (item.kind === "card" ? this.deck : this.relics).push(item);
    }

    _roll_tape() {
      const half = this.candles >> 1;
      const signs = Array(half).fill(1).concat(Array(half).fill(-1));
      if (this.candles % 2) signs.push(this._rng.index(2) ? 1 : -1);
      const tape = [];
      while (signs.length) tape.push(this._rng.draw(signs) * (this.act + this._rng.index(6)));
      if (this._version >= 5) this._shape_tape(tape);
      return tape;
    }

    bell_follow_up(side, stake, selected = -1) {
      if (this.day === 1 && this.bells && this.used.length === 1) {
        for (const x of selected < 0 ? [1, 2, 0] : [selected]) {
          if (this.used.includes(x)) continue;
          for (let y = this.candles - 1; y >= 0; --y) {
            const tape = this.inspect_card(x, y);
            if (sum(tape) === C.BELL_FINAL && this.preview_deltas(tape, side, stake).bell_bonus > 0) return { x, y };
          }
        }
      }
      return pass();
    }

    _find_bells() {
      if (sum(this.deltas) >= C.BELL_FIRST || this.preview(1, 1).liquidated) return pass();
      for (let x = 0; x < this.hand.length; ++x) {
        for (let y = 0; y < this.candles; ++y) {
          const tape = this.inspect_card(x, y);
          if (sum(tape) !== C.BELL_FIRST || this.preview_deltas(tape, 1, 1).liquidated) continue;
          this.play(x, y);
          const finish = this.bell_follow_up(1, 1);
          this.undo();
          if (finish.x >= 0) return { x, y };
        }
      }
      return pass();
    }

    _open_day(nextCard) {
      this.phase = "trade";
      this.rerolled = false;
      this.act = Math.ceil(this.day / 4);
      this.target = this.goals[this.act - 1];
      this.boss = this.day % 4 ? "" : C.BOSS_NAMES[this.act - 1];
      this.rule = this.boss ? C.BOSS_RULES[this.act - 1] : "";
      this.used = [];
      this._snapshots = [];
      this.rewards = [];
      this._rng = new Rng(BigInt(this._deal_seed) ^ BigInt(this.day * 0x9e3779b9));
      this.signed_contract = false;
      if (this.day === 1 && this._version < 4) {
        this.deltas = C.OPENING.slice();
        this.hand = this.deck.slice(0, 3);
      } else {
        for (let attempt = 0; attempt < C.OPENING_ATTEMPTS; ++attempt) {
          this.deltas = this._roll_tape();
          const pool = this.deck.filter(c => c !== nextCard);
          this.hand = nextCard ? [nextCard] : [];
          while (this.hand.length < 3) this.hand.push(this._rng.draw(pool));
          if (this.day !== 1) break;
          this.opening_hint = this._find_bells();
          if (this.opening_hint.x >= 0) break;
        }
      }
      this.original = this.deltas.slice();
      const previous = this.contract.id;
      this.contract = {};
      if (!this.legacy && this.day > 1) this.contract = this._make_contract(previous);
      if (this.bounty_active && !this.contract.id) {
        this.win_chain += C.BOUNTY_COST;
        this.bounty_active = false;
      }
    }

    play_limit() {
      return C.MAX_PLAYS - Number(this.signed_contract);
    }

    toggle_contract() {
      if (this.phase !== "trade" || this.used.length || !this.contract.id) return false;
      this.signed_contract = !this.signed_contract;
      if (this.signed_contract) this._moves.push(15);
      else this._moves.pop();
      return true;
    }

    _fits(id, v) {
      const end = v.length - 1;
      switch (id) {
        case "saw":
        case "run":
        case "turn": {
          let turns = 0;
          for (let i = 1; i <= end; ++i) if (v[i] * v[i - 1] < 0) ++turns;
          return turns === (id === "saw" ? end : id === "run" ? 0 : 2);
        }
        case "rush": return v[0] * v[1] > 0 && v[1] * v[2] > 0;
        case "finish": return v[end - 2] * v[end - 1] > 0 && v[end - 1] * v[end] > 0;
        case "peak": return v.filter(n => abs(n) === 9).length === 1;
        case "equal": return v[0] === v[end];
        case "opposite": return v[0] === -v[end];
        case "balance": return abs(sum(v)) <= 3;
        case "twice": return v.filter(n => abs(n) >= 7).length === 2;
        case "tiny": return v.filter(n => abs(n) === 1).length === 1;
        case "twins": return v.some((n, i) => i > 0 && n === v[i - 1]);
        case "fade": return abs(v[end - 2]) > abs(v[end - 1]) && abs(v[end - 1]) > abs(v[end]);
        case "rise": return abs(v[0]) < abs(v[1]) && abs(v[1]) < abs(v[2]);
        case "pin": return v[this.contract.at] === this.contract.value;
        default: return false;
      }
    }

    _make_contract(previous) {
      const random = new Rng(BigInt(this._deal_seed) ^ BigInt(this.day * 0x4d31a));
      const options = [];
      for (let card = 0; card < this.hand.length; ++card) {
        for (let i = 0; i < this.candles; ++i) {
          const tape = this.inspect_card(card, i);
          if (tape.every((n, j) => n === this.original[j])) continue;
          if (!this.preview_deltas(tape, 1, 1).liquidated || !this.preview_deltas(tape, -1, 1).liquidated) {
            options.push(tape);
          }
        }
      }
      if (!options.length) return {};
      const possible = C.CONTRACTS.filter(([id]) =>
        !this._fits(id, this.original) && options.some(tape => this._fits(id, tape)));
      const fresh = possible.filter(([id]) => id !== previous);
      const penalty = 4 + 2 * this.act;
      if (possible.length) {
        const [id, name, rule, base] = random.draw(fresh.length ? fresh : possible);
        return { id, name, rule, reward: base + 3 * (this.act - 1), penalty };
      }
      const tape = random.draw(options);
      const at = tape.findIndex((n, j) => n !== this.original[j]);
      const value = tape[at];
      const rule = "把第 " + (at + 1) + " 根变成 " + (value >= 0 ? "+" : "") + value;
      return { id: "pin", name: "定点", rule, reward: 10 + 3 * this.act, penalty, at, value };
    }

    _draft(rows, kind, count, previous) {
      const pool = [], repeats = [];
      for (const row of rows) {
        if (this._owned.has(row[0])) continue;
        const item = this._item(row, kind);
        (previous.some(p => p.id === item.id) ? repeats : pool).push(item);
      }
      for (let i = 0; i < count; ++i) this.rewards.push(this._rng.draw(pool.length ? pool : repeats));
    }

    _offer(previous = []) {
      this.rewards = [];
      const hasSlot = this.relics.length < C.MAX_RELICS && (this._version < 5 || this._relic_nights.includes(this.day));
      this._draft(C.CARDS, "card", hasSlot ? 2 : 3, previous);
      if (hasSlot) this._draft(C.RELICS, "relic", 1, previous);
    }

    can_reroll() {
      return this.bells && this.phase === "reward" && !this.rerolled && !this.bounty_active && this.win_chain >= C.REROLL_COST;
    }

    supports_bounty() {
      return this._version >= 4;
    }

    can_bounty() {
      return this.supports_bounty() && this.phase === "reward" && !this.rerolled && !this.bounty_active && this.win_chain >= C.BOUNTY_COST;
    }

    bounty() {
      if (!this.can_bounty()) return false;
      this.win_chain -= C.BOUNTY_COST;
      this.bounty_active = true;
      this._moves.push(C.BOUNTY_MOVE);
      return true;
    }

    reroll() {
      if (!this.can_reroll()) return false;
      this._offer(this.rewards);
      this.win_chain -= C.REROLL_COST;
      this.rerolled = true;
      this._moves.push(C.REROLL_MOVE);
      return true;
    }

    inspect_card(card, i) {
      if (this.phase !== "trade" || !inRange(card, 0, this.hand.length - 1) || !inRange(i, 0, this.candles - 1)) return [];
      if (this.used.includes(card) || this.used.length >= this.play_limit()) return [];
      const n = this.candles, left = (i + n - 1) % n, right = (i + 1) % n;
      const tape = this.deltas.slice();
      const v = tape[i], d = sign(v);
      switch (this.hand[card].id) {
        case "flip": tape[i] = -v; break;
        case "double": tape[i] = grow(v, abs(v)); break;
        case "echo": tape[right] = v; break;
        case "follow":
          tape[left] = d * abs(tape[left]);
          tape[right] = d * abs(tape[right]);
          break;
        case "pivot": return tape.map((a, j) => j >= i ? -a : a);
        case "mirror": return tape.map(a => abs(a) < abs(v) ? -a : a);
        case "limit":
          tape[i] = d * 9;
          tape[right] *= -1;
          break;
        case "rally": return tape.map(a => sign(a) === d ? grow(a, 2) : a);
        case "absorb":
          tape[i] = grow(v, abs(tape[right]));
          tape[right] = sign(tape[right]);
          break;
        case "invert": tape[i] = tape[right] = -v; break;
        case "front":
          tape.splice(i, 1);
          tape.unshift(grow(v, 4));
          break;
        case "spread": tape[left] = tape[right] = v; break;
        case "pair":
          tape[i] = grow(v, abs(v));
          tape[right] = grow(tape[right], abs(tape[right]));
          break;
        case "damp": return tape.map(a => sign(a) === d ? a : -d);
        case "ends": tape[0] = tape[n - 1] = v; break;
        case "twins":
          tape[i] = grow(-v, 3);
          tape[left] = grow(-tape[left], 3);
          break;
        case "fix": tape[i] = tape[right] = d * 6; break;
        default: return [];
      }
      return tape;
    }

    play(card, candle) {
      const tape = this.inspect_card(card, candle);
      if (!tape.length) return false;
      this._snapshots.push(this.deltas);
      this.deltas = tape;
      this.used.push(card);
      this._moves.push((this._version >= 4 ? C.PLAY_BASE : 0) + card * this.candles + candle);
      return true;
    }

    undo() {
      if (this.phase !== "trade" || !this.used.length) return false;
      this.deltas = this._snapshots.pop();
      this.used.pop();
      this._moves.pop();
      return true;
    }

    margin_fee(repeats) {
      return C.MARGIN_FEE + repeats * C.STREAK_FEE - (this._owned.has("rebate") ? 5 : 0);
    }

    preview(side, stake) {
      return this.preview_deltas(this.deltas, side, stake);
    }

    preview_deltas(values, side, stake) {
      if (!Array.isArray(values) || values.length !== this.candles ||
          (side !== 1 && side !== -1) || (stake !== 1 && stake !== 2)) return {};
      const stop = C.STOP[stake - 1] + (this._owned.has("buffer") ? 2 : 0);
      const fee = stake === 2 ? this.margin_fee(this.streak) : 0;
      // Draw the entire path. All calculations for the account stop at exit.
      let exit = this.candles - 1, liquidated = false, cumulative = 0;
      const path = [];
      let counter = 0, large = 0, peaks = 0, turns = 0, pairs = 0;
      for (let i = 0; i < this.candles; ++i) {
        const delta = values[i];
        cumulative += side * delta;
        path.push(cumulative);
        if (liquidated) continue;
        if (delta * side < 0) ++counter;
        if (abs(delta) > 6) ++large;
        if (abs(delta) === 9) ++peaks;
        if (i && sign(delta) !== sign(values[i - 1])) ++turns;
        if (i && abs(delta) === abs(values[i - 1])) ++pairs;
        if (cumulative <= -stop) {
          liquidated = true;
          exit = i;
        }
      }

      const details = [];
      if (fee > 0) details.push({ name: "手续费", value: -fee });
      let extra = 0;
      if (this.day === 4) extra -= 5 * counter;
      if (this.day === 8) extra -= 9 * large;
      if (this.day === 12) extra = 8 * (2 * turns - exit);
      if (extra) details.push({ name: this.boss, value: extra });

      // A proposed edit counts as one play even when it leaves prices unchanged.
      const plays = this.used.length + Number(values !== this.deltas);
      const full = exit === this.candles - 1;
      const last = values[this.candles - 1];
      for (const relic of this.relics) {
        let value = 0;
        switch (relic.id) {
          case "dividend": value = stake === 1 ? 10 : 0; break;
          case "bull": value = side === 1 ? 6 : 0; break;
          case "bear": value = side === -1 ? 6 : 0; break;
          case "swing": value = 3 * turns; break;
          case "bookend": value = full && values[0] === last ? 10 : 0; break;
          case "ceiling": value = 4 * peaks; break;
          case "wave": value = full && turns === 0 ? 10 : 0; break;
          case "match": value = 4 * pairs; break;
          case "rebound": value = full && values[0] * side < 0 && last * side > 0 ? 10 : 0; break;
          case "watch": value = plays === 1 ? 7 : 0; break;
        }
        if (value) {
          details.push({ name: relic.name, value });
          extra += value;
        }
      }

      const contract_met = !!this.contract.id && !liquidated && this._fits(this.contract.id, values);
      let contract_bonus = 0;
      if (this.signed_contract) {
        contract_bonus = contract_met ? this.contract.reward : -this.contract.penalty;
        details.push({ name: contract_met ? "密约" : "违约", value: contract_bonus });
        extra += contract_bonus;
      }
      let bounty_bonus = 0;
      if (this.bounty_active && this.phase === "trade" && this.signed_contract && contract_met) {
        bounty_bonus = C.BOUNTY_PRIZE;
        details.push({ name: "追赏", value: bounty_bonus });
        extra += bounty_bonus;
      }

      let bell_goal = 0, bell_step = 0, bell_bonus = 0;
      if (this.bells && this.day === 1) {
        bell_goal = plays === 0 ? C.BELL_FIRST : C.BELL_FINAL;
        if (plays > 0 && !liquidated) {
          const first = plays === 1 ? values : this.used.length === 1 ? this.deltas : this._snapshots[1];
          if (sum(first) === C.BELL_FIRST) bell_step = 1;
          if (plays === 2 && sum(values) === C.BELL_FINAL) {
            bell_step = 2;
            bell_bonus = C.BELL_PRIZE;
            details.push({ name: "金铃", value: bell_bonus });
            extra += bell_bonus;
          }
        }
      }
      const pnl = path[exit] * stake + extra - fee;
      return {
        side, stake, path, stop, exit, liquidated, fee, extra, bonus: extra - fee,
        contract_met, contract_bonus, bounty_bonus, bell_goal, bell_step, bell_bonus, details,
        pnl, capital: this.capital + pnl
      };
    }

    settle(side, stake) {
      if (this.phase !== "trade") return {};
      const result = this.preview(side, stake);
      if (result.pnl === undefined) return {};
      this._moves.push(20 + (side < 0 ? 2 : 0) + stake - 1);
      this.bounty_active = false;
      this.last = result;
      this.capital = result.capital;
      this.streak = stake === 2 ? this.streak + 1 : 0;
      this.win_chain = this.bells && result.pnl > 0 ? this.win_chain + 1 : 0;
      if (this.capital <= 0 || (this.day % 4 === 0 && this.capital < this.target)) {
        this.phase = "lost";
      } else if (this.day === C.LAST_DAY) {
        this.phase = "won";
      } else {
        this.phase = "reward";
        this._offer();
      }
      return result;
    }

    pick(index) {
      if (this.phase !== "reward" || !inRange(index, 0, this.rewards.length - 1)) return false;
      const chosen = this.rewards[index];
      this._acquire(chosen);
      if (chosen.kind === "card") this.capital += C.CARD_CASH;
      this._moves.push(30 + index);
      ++this.day;
      this._open_day(chosen.kind === "card" ? chosen : undefined);
      return true;
    }

    serialize() {
      const data = { version: this._version, seed: String(this.run_seed), moves: this._moves.slice() };
      if (this._version >= 4) {
        data.difficulty = this.difficulty;
        data.candles = this.candles;
      }
      return data;
    }

    restore(data) {
      if (!data || !inRange(data.version, 1, C.VERSION)) return false;
      const { version, seed, moves, difficulty, candles } = data;
      if (typeof seed !== "string" || !validSeed(seed) || !Array.isArray(moves)) return false;
      const spends = version >= 4 ? C.LAST_DAY - Math.min(C.REROLL_COST, C.BOUNTY_COST) :
        version === 3 ? C.MAX_REROLLS : 0;
      if (moves.length > C.MAX_MOVES + spends) return false;
      const candidate = new Market();
      const runSeed = Number.isSafeInteger(Number(seed)) ? Number(seed) : seed;
      if (version >= 4) {
        if (!Market.valid_setup(difficulty, candles) || !candidate._start_version(runSeed, difficulty, candles, version)) return false;
      } else {
        candidate.start_classic(runSeed, version === 1, version >= 3);
      }
      if (!candidate._replay(moves)) return false;
      Object.assign(this, candidate);
      return true;
    }

    _replay(moves) {
      const base = this._version >= 4 ? C.PLAY_BASE : 0;
      for (const code of moves) {
        if (!inRange(code, 0, C.PLAY_BASE + 3 * C.MAX_CANDLES - 1)) return false;
        if (code >= base && code < base + 3 * this.candles) {
          const action = code - base;
          if (!this.play(Math.floor(action / this.candles), action % this.candles)) return false;
        } else if (code === 15) {
          if (this.signed_contract || !this.toggle_contract()) return false;
        } else if (code === C.REROLL_MOVE) {
          if (!this.reroll()) return false;
        } else if (code === C.BOUNTY_MOVE) {
          if (!this.bounty()) return false;
        } else if (code >= 20 && code <= 23) {
          if (this.settle(code < 22 ? 1 : -1, 1 + code % 2).pnl === undefined) return false;
        } else if (code >= 30 && code <= 32) {
          if (!this.pick(code - 30)) return false;
        } else return false;
      }
      return true;
    }
  }

  globalThis.Market = Object.assign(Market, C, { Route });
})();
