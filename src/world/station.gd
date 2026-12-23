class_name Station
extends Arena
## "설송역": an original mountain freight station in the snow. Same footprint and the
## same point symmetry as the dockyard: rakes of wagons split the yard into three lanes,
## with a station house and a loading platform on each side.

const HOUSE := Rect2(-9, -21, 10, 8)
const C_FROST := Color("8d9399")
const C_PLASTER := Color("b7a88c")
const C_BRICK := Color("7a4636")
const C_WAGON := [Color("6e3426"), Color("2f5a4a"), Color("8a6a2c"), Color("39536b")]


func _build() -> void:
	_prop_mat = Look.snowy()
	var snow := Tex.ground("asphalt", Color("5a5f66"), 0.85)
	var conc := Tex.ground("concrete", C_FROST, 0.6)
	_box(-33, 33, -22, 22, -1, 0, snow, false, "snow")
	_pair(-33, 33, -22, -21, 0, 5, conc)
	_pair(-33, -32, -21, 21, 0, 5, conc)
	# spawn yard walls, three gates each
	for seg in [[-21.0, -17.5], [-13.5, -3.0], [1.0, 10.0], [14.5, 21.0]]:
		_pair(-23.5, -22.5, seg[0], seg[1], 0, 4, conc)
	_house()
	# two trains
	_wagon("boxcar", -19.0, -11.0, 3.8, 0)
	_wagon("boxcar", -8.5, -0.5, 3.8, 1)
	_wagon("flatcar", 4.0, 13.0, 1.15, 2)
	_pair(7.0, 9.2, -7.1, -4.9, 1.15, 2.55, null, "wood")
	for s: float in [-1.0, 1.0]:
		for k in 2:
			_prop("crates", "crate", Transform3D(Basis.from_scale(Vector3(1.1, 1.4, 2.2)), Vector3(7.55 + k * 1.1, 1.15, -6.0) * Vector3(s, 1, s)))
	# loading platform with a ramp at both ends
	_pair(4.5, 12.5, -11.6, -7.6, 0, 1, conc)
	_ramp(1.5, 4.5, -11.6, -7.6, 1, true, conc)
	_ramp(12.5, 15.5, -11.6, -7.6, 1, false, conc)
	_ramp(-4.5, -1.5, 7.6, 11.6, 1, false, conc)
	_ramp(-15.5, -12.5, 7.6, 11.6, 1, true, conc)
	_cover_pair(5.6, -11.4, 1.1, "crate", 1.0)
	# signal box in the middle of the yard
	_box(-1.6, 1.6, -1.6, 1.6, 0, 2.2, Tex.ground("concrete", C_BRICK, 0.6))
	_box(-1.6, 1.6, -1.6, 1.6, 2.2, 4.6, null, false)
	_prop("cabin", "signal_cabin", Transform3D(Basis.IDENTITY, Vector3(0, 2.2, 0)))
	# cover in the lanes
	_cover_pair(-14.5, 1.4, 1.2, "crate")
	_cover_pair(-19.6, -2.6, 1.2, "pallets")
	_cover_pair(-6.4, -3.4, 1.2, "barrels")
	_logs(-12.4, -18.6)
	_logs(9.6, -18.8)
	_pair(-12.6, -9.8, -11.6, -10.8, 0, 1.1, conc)
	_cover_pair(-21.6, -10.2, 1.3, "crate")
	_cover_pair(18.6, -20.2, 1.3, "pallets")
	_cover_pair(18.4, -12.0, 1.2, "barrels")
	_cover_pair(-27.0, -11.5, 1.3, "crate")
	_pair(-26.5, -25.5, 7.0, 10.0, 0, 1.1, conc)


## One wagon standing on the northern track, and its twin on the southern one.
func _wagon(model: String, x0: float, x1: float, h: float, tint: int) -> void:
	_pair(x0, x1, -7.4, -4.6, 0, h, null, "steel")
	for s: float in [-1.0, 1.0]:
		_prop(model, model, Transform3D(Basis(Vector3.UP, PI / 2 * s), Vector3((x0 + x1) / 2 * s, 0, -6.0 * s)), C_WAGON[(tint + (0 if s > 0.0 else 1)) % 4])


func _logs(x: float, z: float) -> void:
	_pair(x - 1.0, x + 1.0, z - 1.75, z + 1.75, 0, 1.5, null, "wood")
	for s: float in [-1.0, 1.0]:
		_prop("logs", "logs", Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3(x * s, 0, z * s)))


func _house() -> void:
	var wall := Tex.ground("concrete", C_PLASTER)
	var h := 3.4
	# west and east walls with a doorway each
	_pair(-9, -8.6, -21, -20, 0, h, wall)
	_pair(-9, -8.6, -18, -13, 0, h, wall)
	_pair(-9, -8.6, -20, -18, 2.4, h, wall)
	_pair(0.6, 1, -21, -16, 0, h, wall)
	_pair(0.6, 1, -14, -13, 0, h, wall)
	_pair(0.6, 1, -16, -14, 2.4, h, wall)
	# trackside wall: window, door, window
	for seg in [[-8.6, -8.0], [-6.0, -5.0], [-3.0, -2.0], [0.0, 0.6]]:
		_pair(seg[0], seg[1], -13.4, -13, 0, h, wall)
	for x in [-8.0, -2.0]:
		_pair(x, x + 2, -13.4, -13, 0, 1.1, wall)
		_pair(x, x + 2, -13.4, -13, 2.3, h, wall)
	_pair(-5, -3, -13.4, -13, 2.4, h, wall)
	_pair(-9.3, 1.3, -21, -12.7, h, h + 0.3, Tex.ground("concrete", Color("5b4a3c")))
	# inside of the back wall, and the ticket counter
	for s: float in [-1.0, 1.0]:
		_deco(Vector3(9.2, 3.4, 0.04), Vector3(-4.0 * s, 1.7, -20.98 * s), wall)
		_deco(Vector3(3.0, 0.06, 0.9), Vector3(-4.0 * s, 1.11, -17.45 * s), Tex.flat(Color("2f3a36"), 0.4))
		for k in 5:
			_deco(Vector3(0.46, 0.8, 0.03), Vector3((-5.1 + k * 0.55) * s, 0.55, -17.085 * s), Tex.flat(Color("7a5a3c"), 0.7))
	_pair(-5.4, -2.6, -17.8, -17.1, 0, 1.1, Tex.flat(Color("5f4630"), 0.75), "wood")


func _dress() -> void:
	_mark_sites(Color("c8371f"))
	var ink := Color("2b2f36")
	for s: float in [-1.0, 1.0]:
		var face := Basis(Vector3.UP, 0.0 if s > 0.0 else PI)
		var turn := 0.0 if s > 0.0 else PI
		# station house: floor, roof, name board, lamps
		_deco(Vector3(9.2, 0.02, 7.6), Vector3(-4.0, 0.011, -17.2) * Vector3(s, 1, s), Tex.ground("concrete", Color("7d6a55")), false)
		_prop("roof", "station_roof", Transform3D(face, Vector3(-4.0 * s, 3.7, -17.0 * s)))
		_deco(Vector3(3.4, 0.7, 0.08), Vector3(-4.0 * s, 2.95, -12.94 * s), Tex.flat(Color("e4e0d2"), 0.7))
		_sign("설송역", Vector3(-4.0 * s, 2.95, -12.89 * s), Vector3(0, turn, 0), 60, ink)
		_prop("bare benches", "bench", Transform3D(face, Vector3(-7.0 * s, 0, -20.4 * s)))
		_prop("bare benches", "bench", Transform3D(face, Vector3(-1.6 * s, 0, -20.4 * s)))
		for x: float in [-6.6, -1.4]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x * s, 2.9, -17.0 * s)
			lamp.light_color = Color("ffc67a")
			lamp.light_energy = 2.4
			lamp.omni_range = 6.5
			add_child(lamp)
			_deco(Vector3(0.9, 0.06, 0.16), Vector3(x * s, 3.36, -17.0 * s), Tex.glow(Color("ffdca6"), 2.0), false)
		_sign("설송역", Vector3(-31.95 * s, 3.4, 0), Vector3(0, PI / 2 * s, 0), 180, ink)
		# track under the train and out through the yard
		for i in 11:
			_prop("bare track", "track", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-20.0 + i * 4.0, 0, -6.0 * s)))
		_deco(Vector3(8.0, 0.03, 0.18), Vector3(8.5 * s, 1.005, -7.85 * s), Tex.flat(Color("d9a51f"), 0.8), false)
		for x in [-28.0, -10.0, 10.0, 28.0]:
			_prop("masts", "mast", Transform3D(Basis(Vector3.UP, PI if s < 0.0 else 0.0), Vector3(x, 0, 22.7 * s)))
		for z in [-14.0, -8.0, 8.0, 14.0]:
			_prop("lamps", "lamp", Transform3D(Basis(Vector3.UP, PI / 2 * s), Vector3(31.98 * s, 3.6, z)))
		_prop("semaphores", "semaphore", Transform3D(Basis(Vector3.UP, PI / 2 * s), Vector3(21.4 * s, 0, -3.4 * s)))
	_sign("A", Vector3(22.45, 2.9, -7.0), Vector3(0, -PI / 2, 0), 200, ink)
	_sign("B", Vector3(22.45, 2.9, 8.5), Vector3(0, -PI / 2, 0), 200, ink)
	# forest outside the walls
	for i in 190:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(1.0, 1.0 + 1.1 * _rng.randf())
		var at := Vector3(cos(a) * 42.0 * r, _rng.randf_range(-1.0, 0.0) + (r - 1.0) * 7.0, sin(a) * 31.0 * r)
		if absf(at.x) < 35.0 and absf(at.z) < 24.5:
			continue
		var k := _rng.randf_range(0.8, 1.7)
		_prop("far pines %d%d" % [int(at.x > 0), int(at.z > 0)], "pine", Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(k, k * _rng.randf_range(0.9, 1.2), k)), at))
	var plain := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(700, 700)
	plain.mesh = pm
	plain.material_override = Tex.ground("asphalt", Color("5a5f66"), 1.4)
	plain.position.y = -0.6
	add_child(plain)
	_snowfall()


func _snowfall() -> void:
	var n := 2600
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n:
		var p := Vector3(_rng.randf(), _rng.randf(), _rng.randf())
		for c in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(p)
			uv.append(c)
		for k in [0, 1, 2, 0, 2, 3]:
			idx.append(i * 4 + k)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/snowfall.gdshader")
	var a := HOUSE.grow(0.3)
	m.set_shader_parameter("room", PackedVector4Array([Vector4(a.position.x, a.position.y, a.end.x, a.end.y), Vector4(-a.end.x, -a.end.y, -a.position.x, -a.position.y)]))
	var mi := MeshInstance3D.new()
	mi.name = "Snowfall"
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 60, 120))
	mi.set_meta("keep", true)
	add_child(mi)


func step_at(pos: Vector3) -> String:
	var p := Vector2(pos.x, pos.z)
	return "step" if HOUSE.has_point(p) or HOUSE.has_point(-p) or pos.y > 0.4 else "step_snow"


const WINTER := """
shader_type sky;
float h(vec2 p){ // scramble the two cell numbers as integers
	uint k = uint(int(p.x) + 9000) * 60013u + uint(int(p.y) + 9000) * 7919u;
	for (int i = 0; i < 3; i++) { k = (k ^ (k >> 13u)) * 40503u + 12011u; }
	return float((k >> 7u) & 65535u) / 65535.0; }
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p){ float v = 0.0, a = 0.5; for (int i = 0; i < 5; i++){ v += a*n(p); p = p*2.03 + 7.1; a *= 0.5; } return v; }
float ridge(vec2 d, float k, float seed){ // walks a circle, so the range closes on itself
	float v = 0.0, a = 0.5; vec2 p = d * k + seed;
	for (int i = 0; i < 5; i++){ v += a * (1.0 - abs(n(p) * 2.0 - 1.0)); p = p * 2.1 + 3.7; a *= 0.5; } return v; }
void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(vec3(0.60, 0.68, 0.79), vec3(0.24, 0.37, 0.56), smoothstep(0.0, 0.55, y));
	float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += vec3(1.0, 0.86, 0.66) * (pow(s, 6.0) * 0.22 + pow(s, 260.0) * 0.9);
	if (EYEDIR.y > 0.015) {
		float d = smoothstep(0.38, 0.75, fbm(EYEDIR.xz / (EYEDIR.y + 0.2) * 1.1));
		c = mix(c, mix(vec3(0.55, 0.61, 0.70), vec3(0.84, 0.85, 0.87), fbm(EYEDIR.xz * 3.0 + 4.0)), d * 0.6 * smoothstep(0.0, 0.2, y));
	}
	vec2 dir = normalize(EYEDIR.xz + vec2(1e-5));
	for (int i = 0; i < 2; i++) {
		float near = float(i);
		float r = ridge(dir, mix(2.6, 3.6, near), 5.0 + near * 9.0);
		float top = mix(0.14, 0.05, near) + (r - 0.35) * mix(0.55, 0.30, near);
		float in_it = smoothstep(top + 0.002, top - 0.002, EYEDIR.y);
		float rock = fbm(vec2(atan(dir.x, dir.y) * 14.0, EYEDIR.y * 46.0) + near * 5.0);
		float light = 0.75 + 0.35 * dot(dir, normalize(LIGHT0_DIRECTION.xz)) ;
		vec3 snow = vec3(0.80, 0.85, 0.92) * light;
		vec3 m = mix(vec3(0.20, 0.26, 0.36), snow, smoothstep(0.40, 0.58, rock + (EYEDIR.y / max(top, 0.02)) * 0.30));
		m = mix(m, vec3(0.62, 0.69, 0.78), mix(0.30, 0.12, near) + 0.35 * (1.0 - clamp(EYEDIR.y / max(top, 0.02), 0.0, 1.0)));
		c = mix(c, m, in_it);
	}
	if (EYEDIR.y < 0.0) c = vec3(0.60, 0.67, 0.76);
	COLOR = c;
}
"""


func _lighting() -> void:
	super()
	var sun: DirectionalLight3D = find_children("*", "DirectionalLight3D", false, false)[0]
	sun.rotation_degrees = Vector3(-30, -46, 0)
	sun.light_color = Color("ffe6c6")
	sun.light_energy = 1.15
	var env: Environment = (find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment).environment
	((env.sky.sky_material as ShaderMaterial).shader as Shader).code = WINTER
	env.ambient_light_color = Color("a9c0e0")
	env.ambient_light_energy = 0.62
	env.tonemap_exposure = 0.74
	env.fog_light_color = Color("a9b8cb")
	env.fog_density = 0.006
	env.glow_hdr_threshold = 1.5
