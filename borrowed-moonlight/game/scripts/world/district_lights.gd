extends RefCounted

## Original art IDs (not the display order). The chart, basin, cutaway and
## full courtyard sample the same five inks. The seventh ID is retired.
## Tideport, Dusk, Orbit, Brass, North, Echo, Aurora, spare, Kiln, Frost.
const DEEP: Array[Color] = [
	Color("#10274a"), Color("#30234d"), Color("#1c2056"), Color("#232147"),
	Color("#0c2942"), Color("#341e50"), Color("#0b333e"), Color("#152640"),
	Color("#391d34"), Color("#1b305b")
]
const SHALLOWS: Array[Color] = [
	Color("#3189af"), Color("#bf697e"), Color("#5b60c9"), Color("#905884"),
	Color("#2371c3"), Color("#a352ad"), Color("#239e90"), Color("#428298"),
	Color("#b34451"), Color("#628ed1")
]
const BUS: Array[Color] = [
	Color("#54f2db"), Color("#ff97ac"), Color("#a59aff"), Color("#ffbb59"),
	Color("#53caff"), Color("#ff87d1"), Color("#63fac3"), Color("#77cfcf"),
	Color("#ff8154"), Color("#a0eaff")
]
const RELAY: Array[Color] = [
	Color("#ffc082"), Color("#8adcff"), Color("#61dfef"), Color("#5beadb"),
	Color("#ffd087"), Color("#93b2ff"), Color("#b69aff"), Color("#ffcc92"),
	Color("#ffd682"), Color("#cdacff")
]
const STONE: Array[Color] = [
	Color("#719cc4"), Color("#998ac1"), Color("#858cd3"), Color("#9c95be"),
	Color("#7099c9"), Color("#a086c3"), Color("#679fbb"), Color("#7296b8"),
	Color("#ad8692"), Color("#849ed2")
]


static func upper(id: int) -> bool:
	return id in [4, 6, 9]
