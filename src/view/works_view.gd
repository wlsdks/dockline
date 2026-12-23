class_name WorksView
extends Node3D
## Barricades and turrets as they look and sound, and the outline that shows where the next
## one would go. Listens to the game only, so it is the same for the host and for guests.

var game: Game
var fx: Fx
var sfx: Sfx
var spot := {}  ## where the player would build right now, see Game.build_spot()

var _shown := {}  ## Build -> {body, head, kick, jolt, hp}
var _ghosts := {}
var _ghost_mat := StandardMaterial3D.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.albedo_color = Color(0.4, 1.0, 0.6, 0.35)
	for kind in Build.DEFS:
		var g := _model(kind)
		for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			m.material_override = _ghost_mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visible = false
		add_child(g)
		_ghosts[kind] = g
	game.built.connect(_on_built)
	game.unbuilt.connect(_on_unbuilt)
	game.build_hurt.connect(_on_hurt)
	game.turret_shot.connect(_on_shot)


static func _model(kind: String) -> Node3D:
	if kind == "wall":
		return GunModel.piece("barricade", Look.surface(0))
	var n := GunModel.piece("turret", Look.surface(0))
	var head := GunModel.piece("turret_head", Look.surface(0))
	head.name = "Head"
	head.position.y = Build.PIVOT
	n.add_child(head)
	return n


## Drawn once behind the loading screen.
func warm(p: Vector3, on: bool) -> void:
	set_process(not on)
	for k in _ghosts:
		_ghosts[k].visible = on
		_ghosts[k].global_position = p


func _on_built(b: Build) -> void:
	var m := _model(b.kind)
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	b.add_child(m)
	_shown[b] = {body = m, head = m.get_node_or_null("Head"), kick = 0.0, jolt = 1.0, hp = b.hp}
	sfx.at("impact_wood" if b.kind == "wall" else "bolt", b.global_position + Vector3.UP * 0.5, 4.0, 0.8)
	sfx.at("stomp", b.global_position, -4.0, 1.5)
	fx.stomp(b.global_position)


func _on_hurt(b: Build) -> void:
	var s: Dictionary = _shown[b]
	if b.hp < s.hp:
		s.jolt = 1.0
		sfx.at("impact_wood" if b.kind == "wall" else "impact_steel", b.global_position + Vector3.UP * 0.5, 5.0, randf_range(0.7, 0.9))
		fx.impact(b.global_position + Vector3(randf_range(-0.3, 0.3), 0.6, randf_range(-0.1, 0.1)), Vector3.UP, b.def.surface)
	s.hp = b.hp


func _on_unbuilt(b: Build) -> void:
	_shown.erase(b)
	var p := b.global_position + Vector3.UP * 0.4
	sfx.at("impact_wood" if b.kind == "wall" else "impact_steel", p, 9.0, 0.5)
	sfx.at("slam", p, -2.0, 1.6)
	for i in 5:
		fx.impact(p + b.global_basis.x * randf_range(-0.8, 0.8) * float(b.def.size.x) * 0.5, (Vector3.UP + b.global_basis.z * randf_range(-1, 1)).normalized(), b.def.surface)
	fx.crash(p, Vector3.UP)


func _on_shot(b: Build, to: Vector3) -> void:
	var s: Dictionary = _shown[b]
	s.kick = 1.0
	var fwd := Combatant.dir_from(b.aim, 0.0)
	var side := fwd.cross(Vector3.UP) * (0.045 if b.ammo % 2 == 0 else -0.045)
	var from := b.gun_pos() + fwd * 0.55 + side
	fx.muzzle(from, (to - from).normalized(), false)
	fx.tracer(from, to)
	fx.impact(to, (from - to).normalized(), "flesh")
	sfx.at("smg", from, -1.0, 1.25)


func _process(dt: float) -> void:
	for b: Build in _shown:
		var s: Dictionary = _shown[b]
		s.jolt = move_toward(s.jolt, 0.0, dt * 5.0)
		s.kick = move_toward(s.kick, 0.0, dt * 12.0)
		# the more it has taken, the more it leans
		var worn := 1.0 - clampf(b.hp / float(b.def.hp), 0.0, 1.0)
		s.body.rotation = Vector3(worn * 0.10 + sin(s.jolt * 20.0) * 0.03 * s.jolt, 0, worn * 0.05)
		if s.head:
			s.head.rotation.y = lerp_angle(s.head.rotation.y, b.aim - b.rotation.y, 1.0 - exp(-20.0 * dt))
			s.head.position = Vector3(0, Build.PIVOT, 0) + Basis(Vector3.UP, s.head.rotation.y).z * 0.035 * s.kick
			s.head.rotation.x = 0.0 if b.ammo > 0 else -0.35  # muzzles down: nothing left
	var h := game.human
	var kind: String = Build.KINDS[h.building] if h and h.alive else ""
	spot = game.build_spot(h, kind) if kind != "" else {}
	for k in _ghosts:
		_ghosts[k].visible = k == kind
	if kind != "":
		_ghosts[kind].global_transform = Transform3D(Basis(Vector3.UP, spot.yaw), spot.pos + Vector3.UP * 0.01)
		_ghost_mat.albedo_color = Color(0.4, 1.0, 0.6, 0.34) if spot.why == "" else Color(1.0, 0.3, 0.2, 0.30)
