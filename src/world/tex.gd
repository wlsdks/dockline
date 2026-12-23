class_name Tex
extends RefCounted
## Shared world materials. Every texture comes from our own code (see art/).

static var _mats := {}


static func _noise(freq: float, sd: int, oct := 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.frequency = freq
	n.fractal_octaves = oct
	return n


static func _tileable(n: FastNoiseLite, x: float, y: float, s: float) -> float:
	## Blend four offset samples so the texture repeats without seams.
	var u := x / s
	var v := y / s
	var a := lerpf(n.get_noise_2d(x, y), n.get_noise_2d(x - s, y), u)
	var b := lerpf(n.get_noise_2d(x, y - s), n.get_noise_2d(x - s, y - s), u)
	return lerpf(a, b, v)


## World-mapped concrete or asphalt from the maps made by art/textures.py.
static func ground(kind: String, tint: Color, snow := 0.0) -> ShaderMaterial:
	var key := "%s%s%s" % [kind, tint.to_html(), snow]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://src/world/ground.gdshader")
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("map", load("res://assets/textures/%s.png" % kind))
		m.set_shader_parameter("grime", load("res://assets/textures/grime.png"))
		m.set_shader_parameter("puddles", 1.0 if kind == "asphalt" and snow == 0.0 else 0.0)
		m.set_shader_parameter("snow", snow)
		_mats[key] = m
	return _mats[key]


static func flat(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var key := "flat%s%s%s" % [c.to_html(), rough, metal]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		_mats[key] = m
	return _mats[key]


static func glow(c: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
