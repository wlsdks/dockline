class_name WeaponState
extends RefCounted
## Ammo, timing, bloom and recoil for one carried weapon. No scene access.

var id: String
var def: Dictionary
var ammo := 0
var reserve := 0
var cooldown := 0.0
var reload_left := 0.0
var bloom := 0.0
var burst := 0
var since_shot := 10.0


func _init(weapon_id: String) -> void:
	id = weapon_id
	def = WeaponDefs.get_def(weapon_id)
	ammo = def.mag
	reserve = def.reserve


func tick(dt: float) -> bool:
	## Returns true on the tick a reload completes.
	cooldown = maxf(0.0, cooldown - dt)
	since_shot += dt
	if since_shot > def.interval * 1.6:
		bloom = maxf(0.0, bloom - dt * 5.0)
		if since_shot > 0.35:
			burst = 0
	if reload_left > 0.0:
		reload_left -= dt
		if reload_left <= 0.0:
			reload_left = 0.0
			var n := mini(1 if def.has("shells") else int(def.mag) - ammo, reserve)
			ammo += n
			reserve -= n
			if def.has("shells"):
				start_reload()  # keep feeding until full or interrupted
			return true
	return false


func can_fire() -> bool:
	return cooldown <= 0.0 and (reload_left <= 0.0 or (def.has("shells") and ammo > 0)) and (def.kind == "melee" or ammo > 0)


func fire() -> bool:
	if not can_fire():
		return false
	cooldown = def.interval
	reload_left = 0.0
	since_shot = 0.0
	if def.kind != "melee":
		ammo -= 1
	burst += 1
	if def.kind == "gun":
		bloom = minf(def.bloom_max, bloom + def.bloom)
	return true


func start_reload() -> bool:
	if def.kind != "gun" or reload_left > 0.0 or ammo >= def.mag or reserve <= 0:
		return false
	reload_left = def.reload
	return true


func cancel_reload() -> void:
	reload_left = 0.0


func spread_deg(speed_ratio: float, airborne: bool, crouched: bool, scoped: bool) -> float:
	if def.kind != "gun":
		return 0.0
	var s: float = def.scoped_spread if scoped and def.has("scoped_spread") else def.spread
	# jump shots: a fixed per-weapon penalty replaces the running one
	s += float(def.air_spread) if airborne else def.move_spread * clampf((speed_ratio - 0.35) / 0.65, 0.0, 1.0)
	s += bloom
	return s * (0.7 if crouched and not airborne else 1.0)


func recoil_kick() -> Vector2:
	## (yaw, pitch) degrees for the latest shot. Fixed pattern, so it can be learned.
	# gentle for the first taps, steep in the middle, then it levels off
	var up: float = def.recoil_up * (0.75 if burst <= 2 and def.auto else (1.0 if burst < 10 else 0.42))
	var side: float = def.recoil_side * sin(burst * 0.62) * clampf(burst / 5.0, 0.2, 1.0)
	return Vector2(side, up)
