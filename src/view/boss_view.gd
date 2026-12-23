class_name BossView
extends Node3D
## Everything seen and heard of the crusher beyond its body. Reads its state only, so it
## works the same for the host and for guests.

const LANE := 13.0

var game: Game
var view: PlayerView
var fx: Fx
var sfx: Sfx

var _was := 0
var _step := 0.0
var _beat := 0.0
var _lane := MeshInstance3D.new()
var _lane_mat := ShaderMaterial.new()
var _core := OmniLight3D.new()
var _waves: Array[Dictionary] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lane_mat.shader = load("res://src/view/boss_lane.gdshader")
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	_lane.mesh = q
	_lane.material_override = _lane_mat
	_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lane.visible = false
	add_child(_lane)
	_core.light_color = Color("ff8a24")
	_core.omni_range = 5.0
	_core.visible = false
	add_child(_core)
	for i in 3:
		var m := MeshInstance3D.new()
		var p := PlaneMesh.new()
		p.size = Vector2.ONE * Game.RING_REACH * 2.0
		m.mesh = p
		var mat := ShaderMaterial.new()
		mat.shader = load("res://src/view/boss_ring.gdshader")
		mat.set_shader_parameter("reach", Game.RING_REACH)
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_waves.append({node = m, mat = mat, r = 99.0})
	game.shock.connect(_on_shock)


## Drawn once behind the loading screen, so that nothing compiles in the fight.
func warm(p: Vector3, on: bool) -> void:
	set_process(not on)
	for n: MeshInstance3D in [_lane, _waves[0].node]:
		n.global_position = p
		n.visible = on
	_lane_mat.set_shader_parameter("fill", 0.6)
	_waves[0].mat.set_shader_parameter("r", 1.0)


func _shake(at: Vector3, power: float, reach: float) -> void:
	view.shake(power * clampf(1.0 - view.cam.global_position.distance_to(at) / reach, 0.0, 1.0))


func _on_shock(p: Vector3) -> void:
	var w: Dictionary = _waves[0]
	for k in _waves:
		if k.r > w.r:
			w = k
	w.r = 0.0
	w.node.global_position = Vector3(p.x, p.y + 0.05, p.z)
	w.node.visible = true
	fx.shock(p, Game.RING_SPEED, Game.RING_REACH)
	sfx.at("slam", p, 11.0)
	_shake(p, 0.9, 22.0)


func _process(dt: float) -> void:
	for w in _waves:
		if w.node.visible:
			w.r += Game.RING_SPEED * dt
			w.mat.set_shader_parameter("r", w.r)
			if w.r > Game.RING_REACH:
				w.node.visible = false
				w.r = 99.0
	var b := game.boss()
	_core.visible = b != null
	if b == null:
		_lane.visible = false
		_was = 0
		return
	var at := b.global_position
	var head := at + Vector3.UP * 2.5
	if b.stunt != _was:
		_was = b.stunt
		match b.stunt:
			Combatant.Stunt.ROAR:
				sfx.at("roar", head, 13.0)
				_shake(at, 0.55, 30.0)
			Combatant.Stunt.WIND:
				sfx.at("roar", head, 5.0, 1.45)
			Combatant.Stunt.SLAM:
				sfx.at("snarl", head, 8.0, 0.45)
			Combatant.Stunt.STUN:
				sfx.at("slam", at, 9.0, 1.25)
				sfx.at("impact_steel", head, 8.0, 0.35)
				_shake(at, 0.6, 20.0)
				fx.crash(at + Combatant.dir_from(b.yaw, 0.0) * 0.8 + Vector3.UP * 1.4, -Combatant.dir_from(b.yaw, 0.0))
	# heavy feet
	_step += Vector2(b.velocity.x, b.velocity.z).length() * dt
	if _step > (1.9 if b.stunt == Combatant.Stunt.RUSH else 1.5):
		_step = 0.0
		sfx.at("stomp", at, 6.0 if b.stunt == Combatant.Stunt.RUSH else 1.0)
		_shake(at, 0.34 if b.stunt == Combatant.Stunt.RUSH else 0.13, 13.0)
		fx.stomp(at)
	# a drum under the fight, quicker once it is angry
	_beat -= dt
	if _beat <= 0.0:
		_beat = 0.62 if b.hp <= 50.0 else 0.86
		sfx.ui("drum", -13.0)
	_core.global_position = at + Vector3.UP * 2.15 - Combatant.dir_from(b.yaw, 0.0) * 0.75
	var t := Time.get_ticks_msec() * 0.001
	_core.light_energy = 2.4 + 1.6 * sin(t * 16.0) if b.stunt == Combatant.Stunt.STUN else 0.9 + 0.25 * sin(t * 3.0)
	_draw_lane(b)


func _draw_lane(b: Combatant) -> void:
	_lane.visible = b.stunt == Combatant.Stunt.WIND
	if not _lane.visible:
		return
	var fwd := Combatant.dir_from(b.yaw, 0.0)
	var from := b.global_position + Vector3.UP * 0.8
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * LANE, Combatant.LAYER_WORLD)
	var hit := b.get_world_3d().direct_space_state.intersect_ray(q)
	var l := LANE if hit.is_empty() else maxf(1.5, from.distance_to(hit.position))
	_lane.global_transform = Transform3D(Basis(Vector3.UP, b.yaw) * Basis.from_scale(Vector3(2.2, 1.0, l)), b.global_position + fwd * l * 0.5 + Vector3.UP * 0.04)
	_lane_mat.set_shader_parameter("len", l)
	_lane_mat.set_shader_parameter("wide", 2.2)
	_lane_mat.set_shader_parameter("fill", clampf(b.stunt_t / (BossMoves.WIND_TIME * (0.8 if b.hp <= 50.0 else 1.0)), 0.0, 1.0))
