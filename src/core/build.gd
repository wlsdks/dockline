class_name Build
extends StaticBody3D
## Something the squad puts up in zombie mode. Waist high, so that people hop over it and
## shoot across it, while the infected have to break it down.

const KINDS := ["", "wall", "turret"]
const DEFS := {
	"wall": {name = "바리케이드", cost = 1, hp = 280.0, size = Vector3(1.9, 0.75, 0.36), surface = "wood", most = 10},
	"turret": {name = "자동 포탑", cost = 3, hp = 170.0, size = Vector3(0.62, 0.75, 0.62), surface = "steel", most = 3},
}
const ROUNDS := 120
const RANGE := 16.0
const DAMAGE := 8.0
const INTERVAL := 0.2
const TURN := 5.0
const PIVOT := 0.98  ## height of the gun

var kind := "wall"
var def: Dictionary = DEFS.wall
var id := 0
var hp := 0.0
var ammo := 0
var aim := 0.0  ## where the gun points, world yaw
var target: Combatant
var _cool := 0.0
var _look := 0.0


static func make(p_kind: String, p_id: int, p_yaw: float) -> Build:
	var b := Build.new()
	b.kind = p_kind
	b.def = DEFS[p_kind]
	b.id = p_id
	b.rotation.y = p_yaw
	b.aim = p_yaw
	b.renew()
	b.collision_layer = Combatant.LAYER_WORLD
	b.collision_mask = 0
	b.set_meta("surface", b.def.surface)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = b.def.size
	cs.shape = box
	cs.position.y = b.def.size.y / 2.0
	b.add_child(cs)
	return b


## Whole again, magazine full.
func renew() -> void:
	hp = def.hp
	ammo = ROUNDS if kind == "turret" else 0


func gun_pos() -> Vector3:
	return global_position + Vector3.UP * PIVOT


## From p, level, to the nearest point of the footprint.
func offset_from(p: Vector3) -> Vector3:
	var l := global_transform.affine_inverse() * p
	var h: Vector3 = def.size / 2.0
	var near := Vector3(clampf(l.x, -h.x, h.x), l.y, clampf(l.z, -h.z, h.z))
	return global_basis * (near - l)


## Turns to the nearest of the infected in sight. True when a round leaves the barrel.
func think(game: Node, dt: float) -> bool:
	_cool -= dt
	_look -= dt
	if _look <= 0.0 or (target and not target.alive):
		_look = 0.25
		target = _pick(game)
	if target == null or ammo <= 0:
		return false
	var d := target.chest_pos() - gun_pos()
	var off := wrapf(atan2(-d.x, -d.z) - aim, -PI, PI)
	aim = wrapf(aim + clampf(off, -TURN * dt, TURN * dt), -PI, PI)
	if absf(off) > 0.12 or _cool > 0.0:
		return false
	_cool = INTERVAL
	ammo -= 1
	return true


func _pick(game: Node) -> Combatant:
	var best: Combatant = null
	var best_d := RANGE
	for c: Combatant in game.combatants:
		if not c.beast or not c.alive:
			continue
		var d := gun_pos().distance_to(c.chest_pos())
		if d >= best_d:
			continue
		var q := PhysicsRayQueryParameters3D.create(gun_pos(), c.chest_pos(), Combatant.LAYER_WORLD, [get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			best_d = d
			best = c
	return best
