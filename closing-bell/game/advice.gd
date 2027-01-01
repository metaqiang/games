extends RefCounted

## Draft advice uses only the visible inventory and calendar. In particular,
## looking at a reward must never draw tomorrow's hand or advance the RNG.
const BASICS := {
	"flip": "押涨时，先把开头的跌改成涨，免得太早停手。",
	"double": "先把 +3 加到 +6，再用复写让右边也变 +6。",
	"echo": "选最后一根，右边就是第一根。两根会变得一样。",
	"follow": "遇到跌、涨、跌，选中间就能让三根都涨。",
	"pivot": "押涨时，最后三根都跌，就选倒数第三根。",
	"mirror": "选 +4，+3 会变成 −3，−4 却不会变。",
	"limit": "押涨时找一涨一跌，选左边就能让两根都涨。",
	"rally": "押涨时，先用跟风把跌改成涨，再选涨的放量。",
	"absorb": "选 +4，右边是 −3，两根就变成 +7 和 −1。",
	"invert": "两根连跌时，选左边那根，两根就都涨。",
	"front": "押涨时，把涨得多的那根移到最前，能多扛几次跌。",
	"spread": "遇到 −2、+5、−3，选中间，三根都变 +5。",
	"pair": "两根 +4 挨在一起，选左边，两根都变 +8。",
	"damp": "押涨时，选一根涨的，每根跌的就只跌 1 点。",
	"ends": "押涨时，开头和结尾都跌，就选中间涨得最多的那根。",
	"twins": "两根连跌时，选右边那根，两根就都涨。",
	"fix": "选最后一根，右边就是第一根。它涨，两根都涨 6 点。",
	"buffer": "单倍亏 10 点才停手，双倍亏 5 点才停手。",
	"rebate": "连押双倍仍会加收手续费。中间押一次单倍就能重置。",
	"dividend": "连押双倍后改押单倍，能赚股息，下次双倍也少交手续费。",
	"bull": "涨跌差不多时，试试把开头的跌改成涨，再押涨。",
	"bear": "涨跌差不多时，试试把开头的涨改成跌，再押跌。",
	"swing": "三根连涨，把中间改成跌，摆锤就能多赚 $6。",
	"bookend": "用复写选最后一根，第一根就会跟它一样。",
	"ceiling": "用加码把 +5 变成 +9，就能拿到天台的 $4。",
	"wave": "只有两根跌，中间隔一根涨，就用跟风选中间那根。",
	"match": "+3 和 −3 挨在一起也算一对，能多赚 $4。",
	"rebound": "押涨时，第一根要跌，最后一根要涨。别提前停手。",
	"watch": "出第二张牌前想想，这张牌能多赚 $7 吗？",
}

# Warnings for guaranteed next-night draws. A card can be good in one
# audit and a liability in the next, especially at the last/first seam.
const AUDITS := {
	4: {
		"flip": "单边市每押错一根扣 $5。押涨就把跌改成涨。",
		"double": "单边市押错一根就扣 $5。加码只能让涨跌幅翻倍。",
		"echo": "单边市押涨时，找一涨一跌，选左边就能少扣 $5。",
		"follow": "单边市押涨时，遇到跌、涨、跌，选中间能少扣 $10。",
		"pivot": "单边市押涨时，若最后几根连跌，选这几根里的第一根。",
		"mirror": "单边市押涨时，先看看要翻的几根里，跌的是不是更多。",
		"limit": "单边市押涨时，选右边在跌的那根，别把涨翻成跌。",
		"rally": "单边市押涨时，给涨的放量，跌的仍每根扣 $5。",
		"absorb": "单边市押涨时，就算只跌 1 点，也会另扣 $5。",
		"invert": "单边市押涨时，两根连跌就选左边，让两根都涨。",
		"front": "单边市把涨的移到最前，跌的根数却不会少。",
		"spread": "单边市押涨，碰到跌、涨、跌，选中间让三根都涨。",
		"pair": "单边市押涨时，要选连涨的两根。跌的翻倍会亏更多。",
		"damp": "单边市押涨时，跌幅降到 1 点，也照样每根扣 $5。",
		"ends": "单边市押涨时，首尾都跌就选一根涨的，能同时改掉两根。",
		"twins": "单边市押涨时，两根连跌就选右边，让两根都涨。",
		"fix": "单边市押涨时，找一涨一跌，选左边，两根都涨 6 点。",
		"swing": "单边市押错一根扣 $5。摆锤每次变换涨跌只赚 $3。",
		"wave": "单边市若全涨就押涨，全跌就押跌。既免罚又赚 $10。",
		"rebound": "单边市拿回潮能赚 $10，但押错第一根也要扣 $5。",
	},
	8: {
		"flip": "熔断夜，+7 翻成 −7，还是会扣 $9。",
		"double": "熔断夜，选 3 点以内的。4 点翻倍要扣 $9。",
		"echo": "熔断夜，把左边的 +6 复制给右边的 +8 可免罚。",
		"follow": "熔断夜，跟风只改涨跌，不改变幅度和罚款。",
		"pivot": "熔断夜，拐点只改涨跌。超过 6 点的每根仍扣 $9。",
		"mirror": "熔断夜，镜像把 −7 改成 +7 也要扣 $9。",
		"limit": "熔断夜，变成 9 点就扣 $9。先看翻转右边值不值。",
		"rally": "熔断夜，选涨的，+5 和 +6 都会超过 6 点。",
		"absorb": "熔断夜，+4 和右边的 −3 合成 +7 也要受罚。",
		"invert": "熔断夜，选 −5 把右边的 +8 改成 +5 免罚。",
		"front": "熔断夜，抢跑加 4 点，选 2 点以内的能免罚。",
		"spread": "熔断夜，两边都超过 6 点，中间没超过，就选中间。",
		"pair": "熔断夜，两根都得看。翻倍前超过 3 点的会受罚。",
		"damp": "熔断夜，选涨的就能把跌幅都降到 1 点，跌的都免罚。",
		"ends": "熔断夜，选 6 点以内的，开头和结尾就都不用交罚款。",
		"twins": "熔断夜，两根各加 3 点，原来有 4 点的就会受罚。",
		"fix": "熔断夜，两根都改成 6 点，刚好不用扣钱。",
		"ceiling": "熔断夜，每根 9 点能赚 $4，却要扣 $9。",
		"match": "熔断夜，用复写选开头的 +6，前两根能凑一对又免罚。",
	},
	12: {
		"flip": "锯齿盘，三根连涨，把中间改成跌，就能连赚两次 $8。",
		"double": "锯齿盘，押涨就给涨的加码。涨跌顺序不变，奖罚也不变。",
		"echo": "锯齿盘，选最后一根能改掉第一根。算钱时首尾不算相邻。",
		"follow": "锯齿盘，涨、跌、涨能赚两次 $8，别改成三根连跌。",
		"pivot": "锯齿盘，两根连涨就从第二根翻起，变成一涨一跌。",
		"mirror": "锯齿盘，遇到 +6、+2、+6，选 +6 让中间跌。",
		"limit": "锯齿盘，三根连涨，选第一根就能改成涨、跌、涨。",
		"rally": "锯齿盘，放量只改幅度，不影响涨跌交替的奖励。",
		"absorb": "锯齿盘，选 +4，右边是 −3，合并后还是一涨一跌。",
		"invert": "锯齿盘，选最后一根可改第一根。首尾相同不扣钱。",
		"front": "锯齿盘，移到最前以后，看看还有几处涨跌交替。",
		"spread": "锯齿盘，三根连涨扣两次钱。试试选第一根或最后一根。",
		"pair": "锯齿盘，双押不改变涨跌顺序。押涨时小心把跌幅也翻倍。",
		"damp": "锯齿盘，选涨的，跌幅降到 1 点也有涨跌交替奖励。",
		"ends": "锯齿盘，首尾不算相邻。要看它们各自和谁挨着。",
		"twins": "锯齿盘，翻转两根后，再看它们与外侧两根是否一涨一跌。",
		"fix": "锯齿盘，选最后一根会让首尾一样。算钱时首尾不算相邻。",
		"swing": "锯齿盘，每次涨跌交替，加上摆锤共赚 $11。",
		"bookend": "锯齿盘，首尾相同能赚回环的 $10。首尾不算相邻。",
		"wave": "锯齿盘，全涨赚潮头的 $10，每两根连涨扣 $8。",
		"match": "锯齿盘，+3 紧挨 −3，加上双生共赚 $12。",
	},
}

# The contract isn't dealt yet. Give conditional, one-play suggestions,
# never implying that a named contract will be offered.
const BOUNTY := {
	"flip": "追赏若遇「拉锯」，试着把三根连涨的中间那根改成跌。",
	"double": "追赏若遇「孤峰」，选一根 +5 翻倍就能到 +9。",
	"echo": "追赏若遇「回声」，选最后一根，第一根就会跟它一样。",
	"follow": "追赏若遇「抢先」，选第二根，让前三根全涨或全跌。",
	"pivot": "追赏若遇「一边倒」，先涨后跌就选第一根跌的。",
	"mirror": "追赏若遇「窄门」，翻转后合计要在 −3 到 +3。",
	"limit": "追赏若遇「孤峰」，只能有一根涨或跌 9 点。",
	"rally": "追赏若遇「双响」，加 2 后要恰好两根达到 7 点。",
	"absorb": "追赏若遇「针眼」，只能让右边这一根变成 1 点。",
	"invert": "追赏若遇「回声」，选最后一根，翻面后会复制到第一根。",
	"front": "追赏若遇「退潮」，移走一根，让最后三根幅度逐个减小。",
	"spread": "追赏若遇「抢先」，选第二根，前三根就会完全一样。",
	"pair": "追赏若遇「双响」，试试把相邻两根 4 点都翻倍。",
	"damp": "追赏若遇「针眼」，若只有一根跌，选涨的试试。",
	"ends": "追赏若遇「回声」，复制到首尾后，留意会不会提前停手。",
	"twins": "追赏若遇「双响」，两个 −4，选右边都变 +7。",
	"fix": "追赏若遇「双影」，选第一根凑一对。首尾不算相邻。",
	"buffer": "提前停手就没追赏。气囊能让你多撑 2 点。",
	"rebate": "押双倍也只能多拿 $12 追赏，还要交手续费。",
	"dividend": "单倍不容易提前停手，拿追赏还能多赚 $10 股息。",
	"bull": "追赏若要连涨，可以试试押涨，牛角再加 $6。",
	"bear": "追赏若要连跌，可以试试押跌，熊爪再加 $6。",
	"swing": "追赏若遇「拉锯」，每次涨跌交替，摆锤再加 $3。",
	"bookend": "追赏若遇「回声」，首尾相同还能赚回环的 $10。",
	"ceiling": "追赏若遇「孤峰」，那根 9 点还能赚天台的 $4。",
	"wave": "追赏若遇「一边倒」，全涨或全跌还能赚潮头的 $10。",
	"match": "追赏若遇「双影」，相邻两根一样，双生还能多赚 $4。",
	"rebound": "追赏若遇「对手」，试试单倍，按最后一根的方向押。",
	"watch": "先签约，出一张牌完成密约。拿追赏还能多赚 $7。",
}

const PAIRS := {
	"bookend": {
		"ends": "有回环时，复制到首尾，走到最后能多赚 $10。",
		"invert": "有回环时，选最后一根。它翻面后会复制到第一根。",
		"fix": "有回环时，选最后一根。它若涨，首尾就都涨 6 点。",
	},
	"match": {
		"spread": "有双生时，选中间那根，三根一样就能凑两对。",
		"invert": "有双生时，选第一根，翻面后复制给第二根就能凑一对。",
		"fix": "有双生时，选第一根，前两根都变成 6 点，能凑一对。",
		"damp": "有双生时，选涨的，让相邻两根跌的都跌 1 点来凑对。",
	},
	"ceiling": {
		"limit": "有天台时，把靠前的改成 9 点，免得还没算到就停手。",
		"rally": "有天台时，选涨的，+7 和 +8 都会变成 +9。",
		"front": "有天台时，把 +5 移到最前，变成 +9 就有奖。",
		"absorb": "有天台时，+5 加上右边的 4 点，凑到 +9。",
		"pair": "有天台时，两个 +5 一起翻倍，都到 +9 就有奖。",
		"twins": "有天台时，两个 −6 挨着，选右边就都变 +9。",
	},
	"wave": {
		"spread": "有潮头时，若只有两根跌，中间隔一根涨，就选中间那根。",
		"ends": "有潮头时，若只有首尾在跌，选一根涨的就能全涨。",
	},
	"buffer": {"rebound": "有气囊时，单倍押涨，开头跌 9 点也能等到下一根。"},
	"rebound": {"buffer": "有回潮时，单倍押涨，开头跌 8 点也能等下一根。"},
}


const LEVERAGE := {
	"buffer": "气囊让停手线放宽 2 点，四倍亏 4 点才停手。",
	"rebate": "双倍和四倍连用会加收手续费，单倍可重置。",
	"dividend": "用单倍赚 $10 股息，还能重置杠杆手续费。",
}

static func pick_tip(game: RefCounted, item: Dictionary) -> String:
	var id: String = item.get("id", "")
	var audit: Dictionary = AUDITS.get(game.day + 1, {})
	if audit.has(id):
		return audit[id]
	if game.bounty_active and BOUNTY.has(id):
		return BOUNTY[id]
	for relic: Dictionary in game.relics:
		var pairs: Dictionary = PAIRS.get(relic.id, {})
		if pairs.has(id):
			return pairs[id]
	if id == "watch" and not game.legacy:
		return "先签密约，再出一张牌。完成密约还能多拿怀表的 $7。"
	if game.has_piles() and LEVERAGE.has(id): return LEVERAGE[id]
	return BASICS.get(id, "")


## Call only on committing a close, before settle() updates cash and fees.
## Keep this text off the live desk and reveal it on the loss screen only.
static func alternative(game: RefCounted, side: int, stake: int) -> String:
	if game.phase != "trade":
		return ""
	var audit: bool = game.day % 4 == 0
	var minimum: int = game.target if audit else 1
	var current: Dictionary = game.preview(side, stake)
	if current.is_empty() or current.capital >= minimum:
		return ""
	# Try single stakes first, then the current direction for equal payouts.
	var best := {}
	for size: int in game.stakes():
		for direction: int in [side, -side]:
			if direction == side and size == stake:
				continue
			var quote: Dictionary = game.preview(direction, size)
			if quote.capital >= minimum and (best.is_empty() or quote.capital > best.capital):
				best = quote
	if best.is_empty():
		return ""
	var order := "押涨" if best.side == 1 else "押跌"
	order += {1:"单倍",2:"双倍",4:"四倍"}[best.stake]
	var outcome := "能以 $%d 通过查账" if audit else "还能剩 $%d"
	return "出牌不变，改选%s，%s。" % [order, outcome % best.capital]
