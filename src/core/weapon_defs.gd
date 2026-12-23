class_name WeaponDefs
extends RefCounted
## Every weapon is fictional: names, stats and shapes are original to this project.
## spread/recoil are in degrees, time in seconds, distance in metres.
## pierce is the budget a bullet can spend going through cover (see Ballistics).

const PRIMARIES := ["rifle", "smg", "shotgun", "sniper"]

const ALL := {
	"rifle": {
		name = "범 돌격소총", kind = "gun", auto = true, damage = 30.0, head = 4.0, legs = 0.8,
		interval = 0.1, mag = 30, reserve = 90, reload = 2.2, draw = 0.55,
		spread = 0.25, air_spread = 1.9, move_spread = 2.6, bloom = 0.17, bloom_max = 1.9,
		recoil_up = 0.68, recoil_side = 0.36, falloff_start = 22.0, falloff_min = 0.72,
		range = 120.0, speed = 1.0, sound = "rifle", pierce = 0.9,
	},
	"smg": {
		name = "벌떼 기관단총", kind = "gun", auto = true, damage = 23.0, head = 3.5, legs = 0.85,
		interval = 0.072, mag = 34, reserve = 136, reload = 1.9, draw = 0.45,
		spread = 0.6, air_spread = 1.0, move_spread = 1.2, bloom = 0.13, bloom_max = 2.1,
		recoil_up = 0.42, recoil_side = 0.32, falloff_start = 11.0, falloff_min = 0.5,
		range = 90.0, speed = 1.1, sound = "smg", pierce = 0.55,
	},
	# damage is per pellet; reload is per shell and can be cut short by firing
	"shotgun": {
		name = "너구리 산탄총", kind = "gun", auto = false, damage = 14.0, head = 1.5, legs = 0.85,
		pellets = 9, shells = true, works = [[0.22, "pump"]],
		interval = 0.85, mag = 6, reserve = 30, reload = 0.52, draw = 0.55,
		spread = 2.7, air_spread = 0.8, move_spread = 0.5, bloom = 0.0, bloom_max = 0.0,
		recoil_up = 2.3, recoil_side = 0.5, falloff_start = 7.0, falloff_min = 0.2,
		range = 60.0, speed = 1.05, sound = "shotgun", pierce = 0.35,
	},
	"sniper": {
		name = "두루미 저격소총", kind = "gun", auto = false, damage = 108.0, head = 3.0, legs = 0.75,
		works = [[0.42, "bolt_open"], [0.70, "bolt_close"]], interval = 1.35, mag = 5, reserve = 25, reload = 2.9, draw = 0.8,
		spread = 5.0, scoped_spread = 0.02, air_spread = 3.5, move_spread = 4.5, bloom = 0.0, bloom_max = 0.0,
		recoil_up = 2.6, recoil_side = 0.4, falloff_start = 200.0, falloff_min = 1.0,
		range = 200.0, speed = 0.9, sound = "sniper", pierce = 1.5, scope_fov = 22.0,
	},
	"pistol": {
		name = "참새 권총", kind = "gun", auto = false, damage = 27.0, head = 4.0, legs = 0.8,
		interval = 0.15, mag = 12, reserve = 48, reload = 1.5, draw = 0.35,
		spread = 0.35, air_spread = 0.9, move_spread = 1.1, bloom = 0.45, bloom_max = 2.4,
		recoil_up = 0.9, recoil_side = 0.3, falloff_start = 14.0, falloff_min = 0.6,
		range = 80.0, speed = 1.08, sound = "pistol", pierce = 0.5,
	},
	"knife": {
		name = "작업용 단검", kind = "melee", auto = true, damage = 55.0, head = 1.6, legs = 1.0,
		interval = 0.6, mag = 0, reserve = 0, reload = 0.0, draw = 0.3,
		range = 2.1, speed = 1.18, sound = "knife",
	},
	"grenade": {
		name = "수류탄", kind = "grenade", auto = false, damage = 120.0, radius = 6.5,
		interval = 0.8, mag = 1, reserve = 0, reload = 0.0, draw = 0.45,
		range = 0.0, speed = 1.05, sound = "throw",
	},
}


## The infected carry nothing: what they are stands where a weapon would. tough = how many
## times a soldier's health they have in the first wave, size = of the body.
const CLAWS := {
	"z_walker": {
		name = "감염자", kind = "melee", auto = true, damage = 14.0, head = 1.0, legs = 1.0, windup = 0.42,
		interval = 1.0, mag = 0, reserve = 0, reload = 0.0, draw = 0.1,
		range = 1.9, speed = 0.46, sound = "claw", tough = 1.0, size = 1.0,
	},
	"z_runner": {
		name = "질주자", kind = "melee", auto = true, damage = 10.0, head = 1.0, legs = 1.0, windup = 0.30,
		interval = 0.75, mag = 0, reserve = 0, reload = 0.0, draw = 0.1,
		range = 1.9, speed = 0.86, sound = "claw", tough = 0.7, size = 0.95,
	},
	"z_brute": {
		name = "거구", kind = "melee", auto = true, damage = 34.0, head = 1.0, legs = 1.0, windup = 0.62,
		interval = 1.5, mag = 0, reserve = 0, reload = 0.0, draw = 0.1,
		range = 2.2, speed = 0.50, sound = "claw", tough = 6.0, size = 1.22,
	},
	"z_boss": {
		name = "파쇄자", kind = "melee", auto = true, damage = 40.0, head = 1.0, legs = 1.0, windup = 0.70,
		interval = 1.5, mag = 0, reserve = 0, reload = 0.0, draw = 0.1,
		range = 2.9, speed = 0.62, sound = "claw", tough = 34.0, size = 1.6,
	},
}


static func get_def(id: String) -> Dictionary:
	return CLAWS[id] if CLAWS.has(id) else ALL[id]


static func known(id: String) -> bool:
	return ALL.has(id) or CLAWS.has(id)


static func loadout(primary: String) -> Array[String]:
	if CLAWS.has(primary):
		return [primary]
	var p := primary if primary in PRIMARIES else "rifle"
	return [p, "pistol", "knife", "grenade"]


static func damage_at(def: Dictionary, zone: String, distance: float) -> float:
	var dmg: float = def.damage
	if zone == "head":
		dmg *= def.head
	elif zone == "legs":
		dmg *= def.legs
	if def.kind == "gun":
		var t := clampf((distance - def.falloff_start) / 30.0, 0.0, 1.0)
		dmg *= lerpf(1.0, def.falloff_min, t)
	return dmg
