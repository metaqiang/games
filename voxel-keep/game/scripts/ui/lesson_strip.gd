class_name LessonStrip
extends Control

const UI = preload("res://scripts/ui/keep_ui.gd")
# Key, action to demonstrate, and the result the player should look for.
const STEPS: Dictionary = {
	"gold": ["move", "跟着箭头走近金晶", "碰到金晶就能收取一枚圣物", "Walk up to the gold crystal", "Touch gold to collect it as a relic."],
	"crate": ["attack", "靠近木箱，挥剑击碎它", "木箱能给你金币，受伤时还有机会补血", "Move close and slash the crate", "Crates give coins or a chance to heal when hurt."],
	"blue": ["move", "碰一下蓝晶，点亮它", "蓝晶先留下标记，回溯时才能收取", "Touch the blue crystal", "It lights up now. Rewind to collect it."],
	"blue_q": ["rewind", "回溯，收回蓝晶", "骑士沿足迹退回起点，路线两端各留一扇门", "Rewind to claim blue", "Retrace your steps and leave a gate at each end."],
	"reverse": ["", "骑士正在沿足迹回溯", "只有位置会倒退，生命和战果都会保留", "Rewinding your trail", "Only your position rewinds. Health and loot stay as they are."],
	"warp": ["cross", "站在门里，穿到另一端", "你会瞬间到达，残影会沿原路追上来", "Warp through the gate", "You arrive instantly. Your echo follows the trail."],
	"return_gate": ["move", "跟着箭头回到门边", "两扇门都能用，靠近任意一扇再穿越", "Return to either gate", "Follow the arrow. You can cross in either direction."],
	"echo_1": ["", "看，残影正沿原路赶来", "冷却后可以反向穿门，残影会攻击沿途的敌人", "Watch your echo follow", "Cross back after cooldown. The echo strikes foes along its path."],
	"dash": ["dash", "朝北面的台阶冲刺", "冲刺可躲过攻击，左上方能量条充满就能再用", "Dash toward the stairs", "Dodge attacks as you dash. The blue bar shows your cooldown."],
	"jump": ["jump", "向前跳上北侧高台", "收下高台上的金晶，北门就会开启", "Jump forward onto the terrace", "Collect the gold crystal to open the north gate."],
	"stairs": ["jump", "走向北侧台阶，向前跳", "北门已开，跳上高台就能进入", "Jump up the north steps", "The gate is open. Head for the glowing arch."],
	"gate": ["move", "走进发光的北门", "收齐圣物就能离开，无需清空普通敌人", "Enter the glowing north gate", "You can leave ordinary enemies behind."],
	"violet": ["move", "沿金色虚线走到第一枚紫晶", "一条足迹要经过两枚紫晶。先别回溯", "Follow the gold dots to violet", "Touch both violet crystals on one trail before rewinding."],
	"pair": ["move", "沿虚线走到另一枚紫晶", "绕开中间的金晶和地刺，把它们留在内侧", "Touch the other violet crystal", "Keep the spikes and gold inside the bend."],
	"corner": ["move", "沿虚线走到下方金圈", "走出三条边，让双门补上最后一边", "Walk down to the gold ring", "Walk three sides. The gates will close the fourth."],
	"loop_q": ["rewind", "回溯，看看合围范围", "浅绿色光点标出圈内区域，穿门时才会生效", "Rewind to preview the loop", "Mint dots mark the inside. Warp to activate it."],
	"harvest": ["cross", "穿门合围，让残影收走紫晶", "合围能收取圈内的金晶，让地刺开花", "Warp to close the loop", "Collect enclosed gold, turn spikes into flowers and send your echo for violet."],
	"echo_2": ["", "看残影依次收取两枚紫晶", "合围影响圈内的金晶和地刺，残影攻击它碰到的敌人", "Watch the echo collect violet", "The loop affects gold and spikes. The echo strikes enemies on its trail."],
	"redraw": ["retry", "没有圈住中间的地刺，再试一次", "按键重练本层，沿金色虚线走完三边再回溯", "Missed the center. Retry this floor", "Follow all three sides of the gold path before rewinding."],
	"garden_gold": ["move", "收取剩下的金晶", "合围可以远距离收取金晶，走过去也可以", "Pick up the remaining gold", "Gold can be enclosed or collected by touch."],
	"parry": ["attack", "等火球靠近，再挥剑弹反", "反弹的火球会飞回法师。练习时会保留最后一颗心", "Slash when the fireball is close", "Send it back at the mage. You keep your last heart in training."],
	"warden": ["move", "走近巨像，点亮紫晶", "剑砍不破护盾。让足迹从巨像身边经过", "Touch violet by the Warden", "A sword cannot break the shield. Leave a trail near the Warden."],
	"boss_q": ["rewind", "在巨像身边回溯", "下一步穿门，让残影沿这条路撞破护盾", "Rewind beside the Warden", "Then warp so the echo hits the shield."],
	"seal": ["cross", "穿门，让残影破盾", "用双门把巨像围在里面也能破盾", "Warp to break the shield", "An echo hit or a loop around the Warden breaks the shield."],
	"echo_3": ["", "残影正冲向巨像", "护盾消失后，挥剑和残影都能造成伤害", "The echo is closing in", "Once the shield breaks, both sword and echo can deal damage."],
	"retry_shield": ["retry", "残影擦肩而过，重练本层", "靠近巨像再回溯，或把它圈在合围范围内", "The echo missed. Retry this floor", "Rewind closer to the Warden or enclose it with your trail."],
	"combat": ["attack", "靠近巨像，连续挥剑", "第三击是旋风斩。冲刺后立刻挥剑能打出暴击", "Stay close and slash repeatedly", "The third strike spins. Slash just after a dash for a critical hit."],
	"slam": ["jump", "巨像要重击了，跳过冲击波", "看到橙色光圈就准备起跳", "Jump over the shockwave", "The orange ring warns of a slam."],
}
const KEYS: Dictionary = {
	"": ["", ""], "move": ["WASD", "LS / D-pad"], "attack": ["J", "X / RB"],
	"rewind": ["Q", "LT"], "cross": ["E", "RT"], "jump": ["Space", "A"],
	"dash": ["Shift / K", "B / LB"], "retry": ["R", "Select"]
}

var _status: Label
var _key: Label
var _task: Label
var _detail: Label
var _watch: Button
var _step: String = ""


func _ready() -> void:
	name = "LessonStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var status_panel: Panel = UI.panel(self, Rect2(903, 22, 244, 46))
	_status = UI.text(status_panel, Rect2(0, 0, 244, 44), "", 18, UI.JADE)
	var card: Panel = UI.panel(self, Rect2(126, 594, 1028, 104), "slate")
	var input: Panel = UI.panel(card, Rect2(17, 19, 152, 66), "focus")
	_key = UI.text(input, Rect2(0, 0, 152, 64), "", 24, UI.GOLD)
	_task = UI.text(card, Rect2(191, 10, 630, 40), "", 24, UI.JADE, HORIZONTAL_ALIGNMENT_LEFT)
	_detail = UI.text(card, Rect2(191, 47, 630, 47), "", 18, UI.PAPER, HORIZONTAL_ALIGNMENT_LEFT)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_watch = UI.button(card, Rect2(839, 22, 170, 60), "", GameState.toggle_demo, 18)
	_watch.name = "WatchDemo"
	GameState.lesson_changed.connect(show_step)


func show_step(key: String) -> void:
	_step = key
	refresh()


func refresh() -> void:
	if _step.is_empty():
		return
	var pad: bool = GameState.using_gamepad
	_status.text = Loc.t("demo_badge") if GameState.demonstrating else Loc.t("practice_pad" if pad else "practice_keys")
	var lesson: Array = STEPS[_step]
	var first: int = 1 if Loc.current_lang == "zh" else 3
	_key.text = KEYS[lesson[0]][int(pad)]
	if _key.text.is_empty():
		_key.text = Loc.t("demo_badge") if GameState.demonstrating else "◆"
	_task.text = lesson[first]
	_detail.text = lesson[first + 1]
	_watch.text = Loc.t("demo_end" if GameState.demonstrating else "demo_watch") + ("  [RS]" if pad else "  [T]")
