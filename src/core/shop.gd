class_name Shop
extends RefCounted
## Cosmetics bought with points earned in matches. Nothing here changes how a weapon
## behaves, there is no way to pay with money, and every item shows exactly what it is.

const KINDS := {"skin": "총 도색", "cross": "조준점", "badge": "처치 문양", "title": "칭호"}
const START_COINS := 300

## Order matters: the network sends an item as its position in this list.
const ITEMS := {
	"skin_plain": {kind = "skin", name = "기본", price = 0, paint = {}},
	"skin_ink": {kind = "skin", name = "먹빛", price = 300, paint = {poly = "17191b", tan = "202326", wood = "26211d", steel_dark = "141517"}},
	"skin_dune": {kind = "skin", name = "모래톱", price = 300, paint = {poly = "a08a62", tan = "c2a878", wood = "b18b57", steel_dark = "6e6048"}},
	"skin_moss": {kind = "skin", name = "이끼", price = 400, paint = {poly = "3f5a2c", tan = "5d7a3a", wood = "55602f", steel_dark = "2b3a24"}},
	"skin_ice": {kind = "skin", name = "살얼음", price = 600, paint = {poly = "5d9dbd", tan = "a9d3e4", wood = "7fb2c8", steel_dark = "35505f"}},
	"skin_ember": {kind = "skin", name = "노을", price = 600, paint = {poly = "7a1f18", tan = "d8501f", wood = "b23a18", steel_dark = "2b1a18"}},
	"skin_dancheong": {kind = "skin", name = "단청", price = 900, paint = {poly = "1f6d5c", tan = "1f7d69", wood = "b5342a", steel_dark = "1d2b2a", paint = "e8b530"}},
	"skin_brass": {kind = "skin", name = "황동", price = 1200, paint = {poly = "2a2119", tan = "33281d", wood = "3a2416", steel_dark = "b0802c", steel = "e6c266"}},
	"cross_plus": {kind = "cross", name = "십자", price = 0},
	"cross_dot": {kind = "cross", name = "점", price = 0},
	"cross_tee": {kind = "cross", name = "티 자", price = 150},
	"cross_ring": {kind = "cross", name = "고리", price = 250},
	"cross_corner": {kind = "cross", name = "모서리", price = 250},
	"cross_wing": {kind = "cross", name = "갈매기", price = 400},
	"badge_hex": {kind = "badge", name = "육각", price = 0, color = "ffc629"},
	"badge_diamond": {kind = "badge", name = "마름모", price = 250, color = "6fd3ff"},
	"badge_shield": {kind = "badge", name = "방패", price = 350, color = "7fe39a"},
	"badge_star": {kind = "badge", name = "별", price = 500, color = "ffd9f0"},
	"badge_gear": {kind = "badge", name = "톱니", price = 700, color = "c79bff"},
	"title_rookie": {kind = "title", name = "신병", price = 0},
	"title_dawn": {kind = "title", name = "새벽 교대조", price = 100},
	"title_dock": {kind = "title", name = "부두지기", price = 200},
	"title_snow": {kind = "title", name = "설원의 눈", price = 300},
	"title_wire": {kind = "title", name = "전선 감별사", price = 400},
	"title_wall": {kind = "title", name = "벽 너머의 그림자", price = 600},
	"title_one": {kind = "title", name = "한 발 장인", price = 800},
	"title_gull": {kind = "title", name = "전설의 갈매기", price = 1500},
}
const DEFAULTS := {"skin": "skin_plain", "cross": "cross_plus", "badge": "badge_hex", "title": "title_rookie"}

static var coins := START_COINS
static var owned := {}  ## id -> true, free items are not listed
static var worn := DEFAULTS.duplicate()


static func of_kind(kind: String) -> Array:
	return ITEMS.keys().filter(func(k): return ITEMS[k].kind == kind)


static func has(id: String) -> bool:
	return ITEMS.has(id) and (ITEMS[id].price == 0 or owned.has(id))


static func buy(id: String) -> bool:
	if not ITEMS.has(id) or has(id) or coins < ITEMS[id].price:
		return false
	coins -= ITEMS[id].price
	owned[id] = true
	return true


static func wear(id: String) -> bool:
	if not has(id):
		return false
	worn[ITEMS[id].kind] = id
	return true


static func paint(id: String) -> Dictionary:
	return ITEMS[id].paint if ITEMS.has(id) and ITEMS[id].kind == "skin" else {}


static func title(id: String) -> String:
	return ITEMS[id].name if ITEMS.has(id) and ITEMS[id].kind == "title" else ""


static func index(id: String) -> int:
	return maxi(0, ITEMS.keys().find(id))


## The item at a position received from the network, or the default if it is not of that kind.
static func at(i: int, kind: String) -> String:
	var keys := ITEMS.keys()
	return keys[i] if i >= 0 and i < keys.size() and ITEMS[keys[i]].kind == kind else DEFAULTS[kind]


static func read(f: ConfigFile) -> void:
	coins = START_COINS
	owned = {}
	worn = DEFAULTS.duplicate()
	if f == null:
		return
	coins = clampi(int(f.get_value("shop", "coins", START_COINS)), 0, 9999999)
	var list = f.get_value("shop", "owned", [])
	if list is Array:
		for id in list:
			if id is String and ITEMS.has(id):
				owned[id] = true
	for k in DEFAULTS:
		wear(str(f.get_value("shop", k, DEFAULTS[k])))


static func write(f: ConfigFile) -> void:
	f.set_value("shop", "coins", coins)
	f.set_value("shop", "owned", owned.keys())
	for k in worn:
		f.set_value("shop", k, worn[k])
