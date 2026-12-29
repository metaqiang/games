extends RefCounted

## Stable Steam API names. Each entry has a short title and a concrete goal.
const BOOK: Dictionary = {
	"FIRST_CLEAR": ["第一滴水", "First Drop", "完成任意一关", "Solve a puzzle"],
	"SHADOW": ["借月", "Borrowed Moonlight", "用影子灭火", "Put out a flame with a shadow"],
	"MEETING": ["叠影", "Meeting Point", "让水影和火影相遇", "Bring the water and fire shadows together"],
	"LIGHT_GATE": ["光的捷径", "A Shortcut for Light", "让影子穿过传送门灭火", "Send a shadow through a portal to put out a flame"],
	"COURTYARD": ["别有洞天", "A World Within", "走进金色小院", "Enter a golden courtyard"],
	"DRIVE": ["小院出海", "Set Sail", "从里面推动小院", "Move a courtyard from the inside"],
	"MIRROR": ["镜中水", "Still Water", "用镜像水晶灭火", "Put out a flame with a reflection"],
	"BLAST": ["天降一步", "Ground Shift", "用炸弹炸低地形", "Lower a ledge with a bomb"],
	"GLIDE": ["破冰", "On Thin Ice", "让方块在冰面滑行", "Slide a block across ice"],
	"ISLAND": ["环岛", "Island Tour", "完成一座岛的全部关卡", "Solve every puzzle on one island"],
	"ALL_CLEAR": ["归航", "Homeward", "完成所有关卡", "Solve every puzzle"]
}


static func from_action(op: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	match op.get("type", ""):
		"enter": ids.append("COURTYARD")
		"drive": ids.append("DRIVE")
		"blast":
			if not op["blast"]["lowered"].is_empty():
				ids.append("BLAST")
	for move: Dictionary in op.get("moves", []):
		if int(move.get("glide", 0)) > 0:
			ids.append("GLIDE")
			break
	for frame: Dictionary in op.get("auto", {}).get("frames", []):
		for wave: Dictionary in frame["waves"]:
			if wave.get("mirror", false):
				ids.append("MIRROR")
			if wave.get("shadow", false):
				ids.append("SHADOW")
				if wave.get("via") != null:
					ids.append("LIGHT_GATE")
				# A fire shadow can return to a retained water mark. A flame
				# pushed onto the mark itself has the same source and target.
				var retained: bool = wave.get("special") == "memory" and wave.from != wave.to
				if wave.get("meet") != null or retained:
					ids.append("MEETING")
	return ids
