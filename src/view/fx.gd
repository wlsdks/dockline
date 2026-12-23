class_name Fx
extends Node3D
## Tracers, impacts, flashes, cases, explosions. Purely cosmetic. Particles are written
## once when born and moved by their shaders, so a firefight costs no script time.

const GRAVITY := 9.8
const HOLE := {"steel": 5, "drum": 5, "wood": 6}  ## atlas cells, otherwise 4 (masonry)

var _now := 0.0
var _pools := {}  ## name -> {mm, next, node}
var _mats: Array[ShaderMaterial] = []
var _tracers: Array[Dictionary] = []
var _lights: Array[Dictionary] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var quad := QuadMesh.new()
	_pool("puff", quad, 260)
	_pool("spark", quad, 260)
	var bit := BoxMesh.new()
	bit.size = Vector3(1.0, 0.35, 0.7)
	_pool("chip", bit, 160)
	var shell := CylinderMesh.new()
	shell.top_radius = 0.10
	shell.bottom_radius = 0.13
	shell.height = 1.0
	shell.radial_segments = 10
	shell.rings = 0
	var turned := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.append_from(shell, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.13, 0)))
	st.commit(turned)
	_pool("case", turned, 60, "chip")
	_pools.case.mat.set_shader_parameter("metal", 0.85)
	_pools.case.mat.set_shader_parameter("rough", 0.3)
	_pool("mark", quad, 140)
	_pools.mark.mm.visible_instance_count = 0
	var tm := BoxMesh.new()
	tm.size = Vector3(0.016, 0.016, 1.0)
	for i in 24:
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.material_override = Tex.glow(Color(1.0, 0.86, 0.5, 0.85), 2.5)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_tracers.append({node = mi, t = 1.0, from = Vector3.ZERO, to = Vector3.ZERO})
	for i in 10:
		var l := OmniLight3D.new()
		l.light_color = Color("ffc070")
		l.visible = false
		add_child(l)
		_lights.append({node = l, t = 1.0, life = 0.07, energy = 1.3})


func _pool(id: String, mesh: Mesh, count: int, shader := "") -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/view/fx_%s.gdshader" % (shader if shader else id))
	m.set_shader_parameter("atlas", load("res://assets/textures/effects.png"))
	_mats.append(m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0, 0, 0)), Vector3.ZERO))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-80, -20, -80), Vector3(160, 80, 160))
	add_child(n)
	_pools[id] = {mm = mm, next = 0, mat = m}


func _emit(id: String, pos: Vector3, vel: Vector3, y: Vector3, z: Vector3, color: Color, cell := 0.0, kind := 0.0) -> void:
	var p: Dictionary = _pools[id]
	var mm: MultiMesh = p.mm
	var i: int = p.next
	p.next = (i + 1) % mm.instance_count
	mm.set_instance_transform(i, Transform3D(Basis(vel, y, z), pos))
	mm.set_instance_color(i, color)
	mm.set_instance_custom_data(i, Color(cell, randf(), 0.0, kind))


func _smoke(pos: Vector3, vel: Vector3, s0: float, s1: float, life: float, color: Color, kind := 0.0, drag := 3.0, rise := 0.4, wait := 0.0) -> void:
	_emit("puff", pos, vel, Vector3(s0, s1, life), Vector3(drag, -rise, _now + wait), color, randi() % 4, kind)


func _spark(pos: Vector3, vel: Vector3, life: float, color := Color(1.0, 0.62, 0.22), width := 0.012) -> void:
	_emit("spark", pos, vel, Vector3(width, 0.028, life), Vector3(2.0, GRAVITY, _now), color)


func _chip(pos: Vector3, vel: Vector3, size: float, life: float, color: Color, floor_y := 0.012) -> void:
	_emit("chip", pos, vel, Vector3(size, randf_range(8, 22), life), Vector3(minf(floor_y, pos.y), GRAVITY, _now), color)


func _mark(pos: Vector3, normal: Vector3, size: float, cell: int, color: Color) -> void:
	var p: Dictionary = _pools.mark
	var i: int = p.next
	var mm: MultiMesh = p.mm
	p.next = (i + 1) % mm.instance_count
	mm.visible_instance_count = maxi(mm.visible_instance_count, i + 1)
	var up := Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
	var b := Basis.looking_at(-normal, up)
	if cell != 6:  # wood splits along the grain, the rest can face any way
		b = b * Basis(Vector3.BACK, randf() * TAU)
	mm.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(size, size, 1)), pos + normal * (0.008 + 0.00003 * i)))
	mm.set_instance_color(i, color)
	mm.set_instance_custom_data(i, Color(cell, 0, 0, 0))


## Unit vector within a cone around dir; wide = 1 is a half sphere.
static func _cone(dir: Vector3, wide: float) -> Vector3:
	var r := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
	return (dir + r * wide).normalized()


func _light(pos: Vector3, energy: float, reach: float, life: float) -> void:
	var l: Dictionary = _lights[0]
	for x in _lights:
		if x.t / x.life > l.t / l.life:
			l = x
	l.t = 0.0
	l.life = life
	l.energy = energy
	l.node.omni_range = reach
	l.node.light_energy = energy
	l.node.global_position = pos
	l.node.visible = true


func tracer(from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 2.0:
		return
	for t in _tracers:
		if not t.node.visible:
			t.from = from
			t.to = to
			t.t = 0.0
			t.node.visible = true
			var up := Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT
			t.node.look_at_from_position(from, to, up)
			return


func muzzle(pos: Vector3, dir: Vector3, first: bool) -> void:
	_light(pos, 0.4 if first else 0.7, 6.0, 0.06)
	var s := randf_range(0.17, 0.27) * (1.0 if first else 1.9)
	var hot := Color(3.2, 1.9, 0.75)
	_emit("puff", pos + dir * 0.03, dir * 0.5, Vector3(s, s * 1.15, 0.045), Vector3(1, 0, _now), hot, 8 + randi() % 3, 2.0)
	_emit("puff", pos + dir * 0.13, dir * 1.5, Vector3(s * 0.55, s * 0.7, 0.035), Vector3(1, 0, _now), hot, 8 + randi() % 3, 2.0)
	_smoke(pos + dir * 0.08, dir * randf_range(0.8, 1.6) + Vector3.UP * 0.2, 0.05, 0.32, 0.5, Color(0.75, 0.73, 0.70, 0.13))
	for i in 2:
		_spark(pos, _cone(dir, 0.35) * randf_range(5, 11), 0.09, Color(1.0, 0.7, 0.3), 0.006)


func casing(from: Transform3D, carry: Vector3, floor_y: float, id: String) -> void:
	var out := from.basis * Vector3(randf_range(1.5, 2.3), randf_range(1.1, 1.8), randf_range(-0.1, 0.5))
	var size: float = {"sniper": 0.075, "rifle": 0.045, "shotgun": 0.055}.get(id, 0.024)
	_emit("case", from.origin, out + carry, Vector3(size, randf_range(18, 30), 6.0), Vector3(floor_y + 0.002, GRAVITY, _now), Color("b5402a") if id == "shotgun" else Color("d9a441"))


func impact(pos: Vector3, normal: Vector3, surface: String) -> void:
	var at := pos + normal * 0.02
	if surface == "flesh":
		for i in 3:
			_smoke(at, _cone(normal, 0.7) * randf_range(0.3, 1.1), 0.05, 0.26, 0.32, Color(0.34, 0.09, 0.08, 0.5), 0.0, 4.0, -1.5)
		return
	if surface == "snow":
		for i in 4:
			_smoke(at, _cone(normal, 0.3) * randf_range(0.8, 3.4), 0.05, randf_range(0.3, 0.6), randf_range(0.4, 0.8), Color(0.88, 0.92, 0.98, 0.5), 0.0, 4.0, -1.0)
		for i in 7:
			_chip(at, _cone(normal, 0.6) * randf_range(1.2, 3.6), randf_range(0.008, 0.022), randf_range(0.5, 1.0), Color(0.86, 0.91, 0.98))
		_mark(pos, normal, randf_range(0.12, 0.18), 4, Color(0.62, 0.68, 0.78))
		return
	var cell: int = HOLE.get(surface, 4)
	if cell == 5:
		for i in 9:
			_spark(at, _cone(normal, 0.8) * randf_range(2.5, 8.0), randf_range(0.12, 0.34))
		_smoke(at, normal * 0.5, 0.04, 0.28, 0.4, Color(0.5, 0.5, 0.5, 0.22))
		_mark(pos, normal, 0.13, 5, Color(0.8, 0.8, 0.82))
	elif cell == 6:
		for i in 7:
			_chip(at, _cone(normal, 0.7) * randf_range(1.2, 3.8), randf_range(0.012, 0.034), randf_range(0.7, 1.4), Color("a98152").lerp(Color("6e4f2e"), randf()))
		_smoke(at, normal * 0.9, 0.06, 0.38, 0.5, Color(0.62, 0.50, 0.34, 0.40))
		_mark(pos, normal, 0.17, 6, Color(0.92, 0.74, 0.50))
	else:
		var ground := normal.y > 0.8
		var dust := Color(0.42, 0.40, 0.38) if ground else Color(0.72, 0.69, 0.64)
		for i in 3:
			_smoke(at, _cone(normal, 0.35) * randf_range(0.5, 2.6), 0.06, randf_range(0.35, 0.65), randf_range(0.45, 0.85), Color(dust, 0.38))
		for i in 5:
			_chip(at, _cone(normal, 0.8) * randf_range(1.2, 4.2), randf_range(0.008, 0.026), randf_range(0.6, 1.3), dust * randf_range(0.75, 1.05))
		for i in 2:
			_spark(at, _cone(normal, 0.9) * randf_range(3, 7), 0.10)
		_mark(pos, normal, randf_range(0.15, 0.21), 4, dust * 1.1)


func explosion(pos: Vector3, big: bool) -> void:
	var k := 2.4 if big else 1.0
	var mid := pos + Vector3.UP * 0.35 * k
	_light(mid, 9.0, 14.0 * k, 0.4)
	_emit("puff", mid, Vector3.ZERO, Vector3(3.4 * k, 4.6 * k, 0.09), Vector3(1, 0, _now), Color(4.0, 2.7, 1.4), 11, 2.0)
	for i in 14:
		_smoke(mid, _cone(Vector3.UP, 0.9) * randf_range(1.0, 5.0) * k, 0.7 * k, randf_range(2.0, 3.2) * k, randf_range(1.4, 2.8), Color(0.23, 0.22, 0.21, 0.62), 0.0, 3.0, 0.7, randf_range(0.03, 0.16))
	for i in 14:
		var a := i * TAU / 14 + randf() * 0.3
		_smoke(pos + Vector3.UP * 0.15, Vector3(cos(a), 0.06, sin(a)) * randf_range(7, 10) * k, 0.4 * k, 1.6 * k, randf_range(0.6, 1.0), Color(0.50, 0.47, 0.43, 0.42), 0.0, 4.5, 0.1)
	for i in 16:
		_smoke(mid, _cone(Vector3.UP * 0.5, 1.0) * randf_range(1.5, 7.5) * k, 0.5 * k, randf_range(1.5, 2.4) * k, randf_range(0.45, 0.8), Color(0.16, 0.14, 0.13, 0.95), 1.0, 4.5, 1.2)
	for i in 36:
		_spark(mid, _cone(Vector3.UP * 0.7, 1.0) * randf_range(6, 19) * sqrt(k), randf_range(0.25, 0.8), Color(1.0, 0.55, 0.18), 0.022)
	for i in 18:
		_chip(mid, _cone(Vector3.UP, 0.9) * randf_range(3, 9) * sqrt(k), randf_range(0.03, 0.08), randf_range(1.4, 2.4), Color(0.24, 0.23, 0.22) * randf_range(0.7, 1.4))
	if pos.y < 0.5:
		_mark(Vector3(pos.x, 0.0, pos.z), Vector3.UP, 2.6 * k, 7, Color(1, 1, 1, 0.9))


## Dust thrown up as the shock wave passes, further out later.
func shock(pos: Vector3, speed: float, reach: float) -> void:
	_light(pos + Vector3.UP * 0.6, 5.0, 9.0, 0.3)
	for k in 5:
		var r := 0.6 + k * (reach - 1.4) / 4.0
		for i in 8 + k * 4:
			var a := i * TAU / (8 + k * 4) + randf() * 0.4
			var out := Vector3(cos(a), 0, sin(a))
			_smoke(pos + out * r + Vector3.UP * 0.1, out * 1.8 + Vector3.UP * randf_range(0.6, 1.5), 0.25, randf_range(0.7, 1.2), randf_range(0.4, 0.7), Color(0.46, 0.43, 0.40, 0.42 - k * 0.05), 0.0, 3.0, 0.1, r / speed)
	for i in 26:
		_chip(pos + Vector3.UP * 0.1, _cone(Vector3.UP, 0.8) * randf_range(2.5, 6.5), randf_range(0.025, 0.07), randf_range(1.0, 1.9), Color(0.33, 0.32, 0.31) * randf_range(0.7, 1.4))
	if pos.y < 0.5:
		_mark(Vector3(pos.x, 0.0, pos.z), Vector3.UP, 2.2, 7, Color(1, 1, 1, 0.75))


## Something very heavy ran into a wall. normal points back into the room.
func crash(pos: Vector3, normal: Vector3) -> void:
	for i in 14:
		_smoke(pos, _cone(normal, 0.9) * randf_range(0.8, 4.0), 0.3, randf_range(1.0, 1.7), randf_range(0.6, 1.2), Color(0.58, 0.55, 0.51, 0.5))
	for i in 22:
		_chip(pos, _cone(normal, 0.8) * randf_range(2.0, 6.5), randf_range(0.02, 0.07), randf_range(1.0, 2.0), Color(0.5, 0.48, 0.45) * randf_range(0.7, 1.2))
	for i in 14:
		_spark(pos, _cone(normal, 0.9) * randf_range(4, 11), randf_range(0.15, 0.4))


func stomp(pos: Vector3) -> void:
	for i in 4:
		var a := randf() * TAU
		_smoke(pos + Vector3.UP * 0.06, Vector3(cos(a), 0.15, sin(a)) * randf_range(0.6, 1.3), 0.15, 0.6, 0.5, Color(0.48, 0.45, 0.42, 0.25))


## Forget everything drawn so far (after the warm-up).
func clear() -> void:
	_now += 100.0
	_pools.mark.mm.visible_instance_count = 0
	_pools.mark.next = 0


func _process(dt: float) -> void:
	_now += dt
	for m in _mats:
		m.set_shader_parameter("now", _now)
	for t in _tracers:
		if not t.node.visible:
			continue
		var length: float = t.from.distance_to(t.to)
		t.t += dt * 220.0
		if t.t >= length:
			t.node.visible = false
			continue
		var seg := minf(4.0, length - t.t)
		t.node.global_position = t.from + (t.to - t.from).normalized() * (t.t + seg / 2)
		t.node.scale = Vector3(1, 1, seg)
	for l in _lights:
		if l.node.visible:
			l.t += dt
			l.node.light_energy = l.energy * maxf(0.0, 1.0 - l.t / l.life)
			l.node.visible = l.t < l.life
