class_name Arena
extends Node3D
## "7번 부두": an original dockyard map. The layout is point-symmetric, so both
## teams get identical geometry. x = west(-) to east(+), z = north(-) to south(+).

const HALF := Vector2(32, 21)
const SITE_RADIUS := 2.6
## hall: what the loading tips call the building both teams can walk through.
const MAPS := {
	"dock": {
		title = "7번 부두", art = "key_", stage = "부두로 이동하는 중", hall = "창고", step = "step",
		sites = {"A": Vector3(12, 0, -15.5), "B": Vector3(19.2, 0, 14.5)},
		patrol = [
			Vector3(-19, 0, -12), Vector3(-7, 0, -12.5), Vector3(0, 0, -13), Vector3(7, 0, -12), Vector3(20, 0, -12),
			Vector3(-20.5, 0, -1.8), Vector3(-9, 0, 0), Vector3(0, 0, 0), Vector3(9, 0, 0), Vector3(20.5, 0, 1.8),
			Vector3(-20, 0, 12), Vector3(-7, 0, 12), Vector3(0, 0, 13), Vector3(7, 0, 12.5), Vector3(19, 0, 12),
			Vector3(0, 2, -19.3), Vector3(0, 2, 19.3), Vector3(-11, 0, -7), Vector3(11, 0, 7),
		],
	},
	"station": {
		title = "설송역", art = "key_station_", stage = "역으로 이동하는 중", hall = "역사", step = "step_snow",
		sites = {"A": Vector3(14.5, 0, -15.5), "B": Vector3(16.5, 0, 14.5)},
		patrol = [
			Vector3(-20, 0, -17), Vector3(-15.5, 0, -10), Vector3(-6.5, 0, -10), Vector3(-6.5, 0, -15), Vector3(-1.5, 0, -18.5),
			Vector3(8.5, 1, -9.6), Vector3(6, 0, -18), Vector3(15, 0, -15), Vector3(20, 0, -11),
			Vector3(-20, 0, 0), Vector3(-9, 0, 0), Vector3(0, 0, -3.2), Vector3(0, 0, 3.2), Vector3(9, 0, 0), Vector3(20, 0, 0),
			Vector3(20, 0, 17), Vector3(15.5, 0, 10), Vector3(6.5, 0, 10), Vector3(6.5, 0, 15), Vector3(1.5, 0, 18.5),
			Vector3(-8.5, 1, 9.6), Vector3(-6, 0, 18), Vector3(-15, 0, 15), Vector3(-20, 0, 11),
		],
	},
}

const C_CONCRETE := Color("a3a29c")
const C_WALL := Color("7f8c94")
const C_RED := Color("a83e2a")
const C_TEAL := Color("1f6a78")
const C_YELLOW := Color("cf8f1f")
const C_GREEN := Color("46694c")
const C_WOOD := Color("9c7446")

var id := "dock"
var info: Dictionary = MAPS.dock
var sites: Dictionary = info.sites
var patrol: Array = info.patrol
var nav_map: RID
var solids: Array[Dictionary] = []  ## {rect, y0, y1} for the radar
var _region := NavigationRegion3D.new()
var _props := {}  ## group -> {id, xf: Array[Transform3D], tint: Array[Color]}
var _rng := RandomNumberGenerator.new()
var _prop_mat: Material


static func make(map: String) -> Arena:
	var a: Arena = Station.new() if map == "station" else Arena.new()
	a.id = map
	a.info = MAPS[map]
	a.sites = a.info.sites
	a.patrol = a.info.patrol
	return a


func _ready() -> void:
	_rng.seed = 11
	_prop_mat = Look.surface(0)
	add_child(_region)
	_build()
	_dress()
	_lighting()
	_bake_nav()
	MeshMerge.bake_static(self)
	_place_props()


func _box(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, m: Material, radar := true, surface := "concrete") -> void:
	var body := StaticBody3D.new()
	body.set_meta("surface", surface)
	body.collision_layer = Combatant.LAYER_WORLD
	body.position = Vector3((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	var size := Vector3(x1 - x0, y1 - y0, z1 - z0)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	if m:
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mi.mesh = mesh
		mi.material_override = m
		body.add_child(mi)
	_region.add_child(body)
	if radar and y0 < 1.5:
		solids.append({rect = Rect2(x0, z0, x1 - x0, z1 - z0), y1 = y1})


## Queues one instance of a generated model. Instances sharing a group are drawn together.
func _prop(group: String, id: String, xf: Transform3D, tint := Color.WHITE) -> void:
	if not _props.has(group):
		_props[group] = {id = id, xf = [], tint = []}
	var c := tint.srgb_to_linear()
	c.a = _rng.randf()
	_props[group].xf.append(xf)
	_props[group].tint.append(c)


func _place_props() -> void:
	for group: String in _props:
		var p: Dictionary = _props[group]
		var src: Node3D = load("res://assets/models/%s.glb" % p.id).instantiate()
		var part: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = part.mesh
		mm.instance_count = p.xf.size()
		for i in p.xf.size():
			mm.set_instance_transform(i, p.xf[i] * part.transform)
			mm.set_instance_custom_data(i, p.tint[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = Look.surface(0) if group.begins_with("bare") else _prop_mat
		if group.begins_with("far"):
			mi.lod_bias = 0.15
		add_child(mi)
		src.free()


## Solid block shown as shipping containers, stretched slightly to fill it exactly.
func _containers(x0: float, x1: float, z0: float, z1: float, y0: float, col: Color) -> void:
	_box(x0, x1, z0, z1, y0, y0 + 2.6, null, true, "steel")
	var size := Vector2(x1 - x0, z1 - z0)
	var best := {err = INF}
	for model in [["container", 6.0, 2.4], ["container_s", 3.5, 2.6]]:
		for turned in [false, true]:
			var l := size.x if turned else size.y
			var w := size.y if turned else size.x
			var nl := maxi(1, roundi(l / model[1]))
			var nw := maxi(1, roundi(w / model[2]))
			var sl: float = l / nl / model[1]
			var sw: float = w / nw / model[2]
			var err := absf(log(sl)) + absf(log(sw))
			if err < best.err - 0.001:
				best = {err = err, id = model[0], turned = turned, nl = nl, nw = nw, sl = sl, sw = sw}
	var nx: int = best.nl if best.turned else best.nw
	var nz: int = best.nw if best.turned else best.nl
	for i in nx:
		for k in nz:
			var at := Vector3(x0 + (i + 0.5) * size.x / nx, y0, z0 + (k + 0.5) * size.y / nz)
			var turn := (PI / 2 if best.turned else 0.0) + (PI if _rng.randf() < 0.5 else 0.0)
			var tint := col.lightened(_rng.randf_range(0.0, 0.08)).darkened(_rng.randf_range(0.0, 0.18))
			_prop("box %s %s %s" % [x0, z0, y0], best.id, Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(best.sw, 1, best.sl)), at), tint)


func _containers_pair(x0: float, x1: float, z0: float, z1: float, y0: float, c1: Color, c2: Color) -> void:
	_containers(x0, x1, z0, z1, y0, c1)
	_containers(-x1, -x0, -z1, -z0, y0, c2)


## Waist-high wooden cover: "crate", "pallets" or "barrels". Always a cube of side s.
func _cover_pair(x0: float, z0: float, s: float, kind: String, y := 0.0) -> void:
	_pair(x0, x0 + s, z0, z0 + s, y, y + s, null, "drum" if kind == "barrels" else "wood")
	for side: float in [1.0, -1.0]:
		var at := Vector3((x0 + s / 2) * side, y, (z0 + s / 2) * side)
		match kind:
			"crate":
				_prop("crates", "crate", Transform3D(Basis.from_scale(Vector3.ONE * s).rotated(Vector3.UP, PI / 2 * _rng.randi_range(0, 3)), at))
			"pallets":
				for level in 2:
					_prop("pallets", "pallets", Transform3D(Basis.from_scale(Vector3(s / 1.2, s / 1.5, s / 1.2)), at + Vector3.UP * level * s / 2))
			"barrels":
				var deck := s - 0.99
				_prop("pallets", "pallets", Transform3D(Basis.from_scale(Vector3(s / 1.2, deck / 0.75, s / 1.2)), at))
				for k in 4:
					var o := Vector3((k % 2) - 0.5, 0, (k >> 1) - 0.5) * (s - 0.68)
					_prop("barrels", "barrel", Transform3D(Basis.from_scale(Vector3.ONE * 1.1).rotated(Vector3.UP, _rng.randf() * TAU), at + o + Vector3.UP * deck), [C_TEAL, C_RED, C_YELLOW][_rng.randi() % 3])


## Adds a box and its 180-degree rotated twin.
func _pair(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, m: Material, surface := "concrete") -> void:
	_box(x0, x1, z0, z1, y0, y1, m, true, surface)
	_box(-x1, -x0, -z1, -z0, y0, y1, m, true, surface)


func _ramp(x0: float, x1: float, z0: float, z1: float, h: float, up_east: bool, m: Material) -> void:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(x1 - x0, h, z1 - z0)
	mesh.left_to_right = 1.0 if up_east else 0.0
	var body := StaticBody3D.new()
	body.collision_layer = Combatant.LAYER_WORLD
	body.position = Vector3((x0 + x1) / 2, h / 2, (z0 + z1) / 2)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_convex_shape()
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	body.add_child(mi)
	_region.add_child(body)
	solids.append({rect = Rect2(x0, z0, x1 - x0, z1 - z0), y1 = 0.8})


func _build() -> void:
	var conc := Tex.ground("concrete", C_CONCRETE)
	var wall := Tex.ground("concrete", C_WALL)
	_box(-33, 33, -22, 22, -1, 0, Tex.ground("asphalt", Color("565c64")), false)
	# perimeter
	_pair(-33, 33, -22, -21, 0, 5, wall)
	_pair(-33, -32, -21, 21, 0, 5, wall)
	# spawn yard separators, three gates each
	for seg in [[-21.0, -16.5], [-11.0, -2.5], [2.5, 11.0], [16.5, 21.0]]:
		_pair(-23.5, -22.5, seg[0], seg[1], 0, 4, conc)
	_warehouse(conc, wall)
	# solid storage blocks
	_containers_pair(6, 17, -10, -4, 0, C_TEAL, C_RED)
	_containers_pair(7, 16, -9.6, -4.4, 2.6, C_GREEN, C_YELLOW)
	# mid
	_containers_pair(-4, -1.4, -3.2, 0.3, 0, C_YELLOW, C_GREEN)
	_cover_pair(-14, 1.0, 1.2, "crate")
	_cover_pair(-19.5, -1.0, 1.2, "pallets")
	# side lanes: raised loading platform with ramps
	_pair(-3.5, 3.5, -21, -17.5, 0, 2, conc)
	_ramp(-9, -3.5, -21, -18.5, 2, true, conc)
	_ramp(3.5, 9, -21, -18.5, 2, false, conc)
	_ramp(3.5, 9, 18.5, 21, 2, false, conc)
	_ramp(-9, -3.5, 18.5, 21, 2, true, conc)
	_pair(-3.5, -1.2, -17.8, -17.5, 2, 2.9, wall)
	_pair(1.2, 3.5, -17.8, -17.5, 2, 2.9, wall)
	# side lane cover
	_containers_pair(-13, -7, -16.4, -14.0, 0, C_RED, C_TEAL)
	_containers_pair(16.5, 18.9, -21, -15, 0, C_YELLOW, C_GREEN)
	_cover_pair(7.4, -13.6, 1.4, "barrels")
	_cover_pair(13.6, -18.8, 1.2, "crate")
	_pair(-1.0, 1.0, -12.6, -11.6, 0, 1.1, conc)
	_cover_pair(-21.5, 6.0, 1.4, "crate")
	_cover_pair(-26.5, -7.0, 1.4, "barrels")
	_pair(-26.5, -25.5, 7.0, 10.0, 0, 1.1, conc)


func _warehouse(conc: Material, wall: Material) -> void:
	# hollow building, rotated twin in the south-east
	for s in [[-17.0, -10.0], [-8.0, -6.0]]:
		_pair(s[0], s[1], -10, -9.5, 0, 3.4, conc)
	_pair(-10, -8, -10, -9.5, 2.4, 3.4, conc)
	for s in [[-17.0, -15.0], [-13.0, -10.0], [-8.0, -6.0]]:
		_pair(s[0], s[1], -4.5, -4, 0, 3.4, conc)
	_pair(-15, -13, -4.5, -4, 2.4, 3.4, conc)
	_pair(-10, -8, -4.5, -4, 0, 1.1, conc)
	_pair(-10, -8, -4.5, -4, 2.3, 3.4, conc)
	_pair(-17, -16.5, -9.5, -4.5, 0, 3.4, conc)
	_pair(-6.5, -6, -9.5, -4.5, 0, 3.4, conc)
	_pair(-17.2, -5.8, -10.2, -3.8, 3.4, 3.7, wall)


func _deco(size: Vector3, pos: Vector3, m: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _sign(text: String, pos: Vector3, rot: Vector3, size: int, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.rotation = rot
	l.shaded = true
	add_child(l)


func _mark_sites(col: Color) -> void:
	var paint := Tex.flat(col, 0.9)
	for k in sites:
		var p: Vector3 = sites[k]
		var r := SITE_RADIUS * 0.85
		for s in [-1.0, 1.0]:
			_deco(Vector3(r * 2, 0.02, 0.14), p + Vector3(0, 0.011, r * s), paint, false)
			_deco(Vector3(0.14, 0.02, r * 2), p + Vector3(r * s, 0.011, 0), paint, false)
		_sign(k, p + Vector3(0, 0.03, 0), Vector3(-PI / 2, -PI / 2, 0), 260, col)


func _dress() -> void:
	_mark_sites(Color("e6b52c"))
	_sign("A", Vector3(22.45, 2.9, -8.5), Vector3(0, -PI / 2, 0), 200, Color("f3ead2"))
	_sign("B", Vector3(22.45, 2.9, 8.5), Vector3(0, -PI / 2, 0), 200, Color("f3ead2"))
	_sign("7번 부두", Vector3(-31.95, 3.4, 0), Vector3(0, PI / 2, 0), 180, Color("f3ead2"))
	_sign("7번 부두", Vector3(31.95, 3.4, 0), Vector3(0, -PI / 2, 0), 180, Color("f3ead2"))
	# lane paint
	var white := Tex.flat(Color("b9bab4"), 0.95)
	for i in range(-7, 8):
		_deco(Vector3(1.4, 0.02, 0.12), Vector3(i * 3.0, 0.008, 0), white, false)
	# warehouse lamps
	for s in [-1.0, 1.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(11.5 * s, 3.0, 7 * s)
		lamp.light_color = Color("ffd9a0")
		lamp.light_energy = 2.2
		lamp.omni_range = 9.0
		add_child(lamp)
		_deco(Vector3(1.4, 0.08, 0.2), Vector3(11.5 * s, 3.35, 7 * s), Tex.glow(Color("ffe6bf"), 2.0), false)
	# scenery outside the walls, no collision needed
	var cols := [C_RED, C_TEAL, C_YELLOW, C_GREEN]
	for i in 13:
		for side: float in [-1.0, 1.0]:
			for level in _rng.randi_range(2, 4):
				var turn := PI / 2 if _rng.randf() < 0.5 else -PI / 2
				_prop("far%d" % side, "container", Transform3D(Basis(Vector3.UP, turn), Vector3(-36.0 + i * 6.3, level * 2.6, 25.5 * side)), cols[_rng.randi() % 4])
	for cx in [-20.0, 24.0]:
		_prop("far crane", "crane", Transform3D(Basis.IDENTITY, Vector3(cx, 0, -41)))
	_prop("far ship", "ship", Transform3D(Basis.IDENTITY, Vector3(8, -5.5, -68)))
	for side: float in [-1.0, 1.0]:
		var face := Basis(Vector3.UP, PI if side < 0.0 else 0.0)
		for x in [-28.0, -10.0, 10.0, 28.0]:
			_prop("masts", "mast", Transform3D(face, Vector3(x, 0, 22.7 * side)))
		_prop("vents", "vent", Transform3D(face, Vector3(13.6 * side, 3.7, 7.0 * side)))
		_prop("vents", "vent", Transform3D(face, Vector3(9.0 * side, 3.7, 6.2 * side)))
		# wall lamps on the yard walls, facing the arena
		for z in [-14.0, -8.0, 8.0, 14.0]:
			_prop("lamps", "lamp", Transform3D(Basis(Vector3.UP, PI / 2 * side), Vector3(31.98 * side, 3.6, z)))
	var sea_mat := ShaderMaterial.new()
	sea_mat.shader = load("res://src/world/sea.gdshader")
	sea_mat.set_shader_parameter("grime", load("res://assets/textures/grime.png"))
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	sea.mesh = pm
	sea.material_override = sea_mat
	sea.position.y = -2.5
	add_child(sea)


const SKY := """
shader_type sky;
float h(vec2 p){ // scramble the two cell numbers as integers
	uint k = uint(int(p.x) + 9000) * 60013u + uint(int(p.y) + 9000) * 7919u;
	for (int i = 0; i < 3; i++) { k = (k ^ (k >> 13u)) * 40503u + 12011u; }
	return float((k >> 7u) & 65535u) / 65535.0; }
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p){ float v = 0.0, a = 0.5; for (int i = 0; i < 5; i++){ v += a*n(p); p = p*2.03 + 7.1; a *= 0.5; } return v; }
void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(vec3(0.93, 0.56, 0.32), vec3(0.36, 0.46, 0.60), smoothstep(0.0, 0.24, y));
	c = mix(c, vec3(0.07, 0.17, 0.34), smoothstep(0.15, 0.85, y));
	float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += vec3(1.0, 0.55, 0.22) * (pow(s, 7.0) * 0.32 + pow(s, 180.0) * 1.2);
	if (EYEDIR.y > 0.015) {
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.14) * 1.25;
		float d = smoothstep(0.46, 0.82, fbm(uv));
		vec3 lit = mix(vec3(0.33, 0.33, 0.42), vec3(1.0, 0.72, 0.50), clamp(fbm(uv + 0.35) * 1.3 - 0.1 + s * 0.4, 0.0, 1.0));
		c = mix(c, lit, d * smoothstep(0.015, 0.2, EYEDIR.y) * 0.85);
	}
	if (EYEDIR.y < 0.0) c = mix(c, vec3(0.10, 0.17, 0.23), smoothstep(0.0, -0.12, EYEDIR.y));
	COLOR = c;
}
"""


const NIGHT := """
shader_type sky;
float h(vec2 p){ // scramble the two cell numbers as integers
	uint k = uint(int(p.x) + 9000) * 60013u + uint(int(p.y) + 9000) * 7919u;
	for (int i = 0; i < 3; i++) { k = (k ^ (k >> 13u)) * 40503u + 12011u; }
	return float((k >> 7u) & 65535u) / 65535.0; }
void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(vec3(0.050, 0.085, 0.100), vec3(0.006, 0.012, 0.030), smoothstep(0.0, 0.55, y));
	float m = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += vec3(0.30, 0.38, 0.46) * pow(m, 40.0) * 0.22;
	c = mix(c, vec3(1.5, 1.6, 1.6), smoothstep(0.99925, 0.9994, m));
	vec2 g = EYEDIR.xz / (EYEDIR.y + 0.35) * 46.0;
	vec2 f = fract(g) - 0.5;
	float r = h(floor(g));
	c += vec3(0.8, 0.9, 1.0) * step(0.955, r) * smoothstep(0.13, 0.02, length(f)) * smoothstep(0.08, 0.4, EYEDIR.y) * (r - 0.93) * 9.0;
	if (EYEDIR.y < 0.0) c = vec3(0.030, 0.045, 0.055);
	COLOR = c;
}
"""


## Zombie mode: moonlight and thin fog, bright enough to see what is coming.
func night() -> void:
	var sun: DirectionalLight3D = find_children("*", "DirectionalLight3D", true, false)[0]
	sun.light_color = Color("a9c4ff")
	sun.light_energy = 0.55
	var env: Environment = find_children("*", "WorldEnvironment", true, false)[0].environment
	var sh := Shader.new()
	sh.code = NIGHT
	(env.sky.sky_material as ShaderMaterial).shader = sh
	env.ambient_light_color = Color("6f8fb8")
	env.ambient_light_energy = 0.72
	env.tonemap_exposure = 1.0
	env.fog_light_color = Color("20313a")
	env.fog_density = 0.016
	env.glow_hdr_threshold = 1.0
	env.glow_intensity = 0.7
	env.adjustment_saturation = 0.9


func _lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-33, -38, 0)
	sun.light_color = Color("ffc58c")
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var env := Environment.new()
	var sky := Sky.new()
	var sh := Shader.new()
	sh.code = SKY
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9db8d6")
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_intensity = 2.0
	env.fog_enabled = true
	env.fog_light_color = Color("a98f86")
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_hdr_threshold = 1.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Combatant.LAYER_WORLD
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	nm.agent_max_slope = 40.0
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, _region)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	_region.navigation_mesh = nm
	nav_map = get_world_3d().navigation_map


func spawn_points(side: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var s := -1.0 if side == 0 else 1.0
	for x in [30.0, 28.0]:
		for z in [-8.0, -4.0, 0.0, 4.0, 8.0]:
			out.append(Transform3D(Basis(Vector3.UP, s * PI / 2), Vector3(s * x, 0.05, z)))
	return out


func site_at(pos: Vector3) -> String:
	for k in sites:
		if Vector2(pos.x - sites[k].x, pos.z - sites[k].z).length() <= SITE_RADIUS and pos.y < 1.0:
			return k
	return ""


## Footstep sound for the ground at this spot.
func step_at(_pos: Vector3) -> String:
	return info.step
