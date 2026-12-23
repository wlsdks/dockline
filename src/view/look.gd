class_name Look
extends RefCounted
## Surface palettes for weapons and soldiers. Order matches MATS in art/kit.py.

const COMMON := {
	# name: [colour, worn edge, metallic, roughness, bump, grain scale]
	"steel_dark": ["2a2d31", "8d9298", 0.65, 0.42, 0.25, 34.0],
	"steel": ["757b81", "c5c9cc", 0.85, 0.32, 0.2, 30.0],
	"poly": ["3c4237", "6e7466", 0.0, 0.62, 0.5, 40.0],
	"tan": ["8c7452", "c0a980", 0.0, 0.6, 0.5, 40.0],
	"rubber": ["1c1d1f", "3a3b3d", 0.0, 0.88, 0.6, 46.0],
	"paint": ["d99a1c", "8d9298", 0.1, 0.5, 0.2, 30.0],
	"olive": ["4d5638", "8d9298", 0.3, 0.55, 0.3, 30.0],
	"blade": ["8f969c", "dfe3e6", 0.9, 0.24, 0.12, 60.0],
	"light": ["ff3d20", "ff3d20", 0.0, 0.4, 0.0, 10.0],
	"cloth": ["6a6a58", "6a6a58", 0.0, 0.95, 1.0, 26.0],
	"gear": ["5a5a48", "77775f", 0.0, 0.9, 1.0, 20.0],
	"strap": ["35352e", "55554a", 0.0, 0.88, 0.9, 34.0],
	"dark": ["26292c", "45494d", 0.0, 0.72, 0.6, 30.0],
	"glove": ["5b5646", "77715d", 0.0, 0.84, 0.8, 42.0],
	"boot": ["41372b", "6a5a46", 0.0, 0.78, 0.6, 26.0],
	"accent": ["e8641b", "ffa060", 0.0, 0.75, 0.5, 30.0],
	"visor": ["11161b", "2a333b", 0.6, 0.08, 0.0, 10.0],
	"metal": ["3b3e41", "9a9da0", 0.7, 0.42, 0.2, 30.0],
	"wood": ["85704f", "b9976a", 0.0, 0.85, 0.7, 3.0],
	"white": ["b9b8ae", "7a4a30", 0.0, 0.6, 0.2, 6.0],
	"crane": ["b04f1c", "6b3a22", 0.1, 0.6, 0.2, 6.0],
	"hull": ["5a2320", "7a4a30", 0.1, 0.6, 0.2, 3.0],
	"container": ["808080", "6e3d24", 0.15, 0.55, 0.25, 8.0],
}
const TEAMS := [
	{cloth = "75694f", gear = "7d4a28", strap = "3d2d21", accent = "ff6a14", a = "5c4f3b", b = "433828"},
	{cloth = "566170", gear = "294a78", strap = "1f2833", accent = "2f8dff", a = "424c5a", b = "2e3743"},
	# the infected: walker, runner, big one. "glove" is their skin.
	{cloth = "4a5560", gear = "3a3f38", strap = "2b241d", accent = "c8691e", a = "434d57", b = "3a4148", glove = "5d6b52", dark = "3f4a39", light = "8f9c12", boot = "2f2a24", white = "a9a68c"},
	{cloth = "6b4a3c", gear = "4c2f2a", strap = "2b241d", accent = "9c3a2c", a = "61433a", b = "503830", glove = "7a7064", dark = "57493f", light = "a8480a", boot = "2a2622", white = "b3ad95"},
	{cloth = "3f4a3a", gear = "2f352c", strap = "241f19", accent = "b8902a", a = "384234", b = "30382c", glove = "4c5a48", dark = "343f31", light = "a01c08", boot = "26221d", white = "a19d84"},
	# the crusher
	{cloth = "33302d", gear = "2b2a28", strap = "1f1b18", accent = "c79a1e", a = "2c2a28", b = "24221f", glove = "4a5a50", dark = "333f38", light = "ff7a10", boot = "1f1c19", white = "b9ae90", metal = "4a4642"},
]

static var _mats := {}
static var _glass: StandardMaterial3D
static var _noise: ImageTexture


static func _noise_tex() -> ImageTexture:
	if _noise:
		return _noise
	var soft := Tex._noise(0.025, 5)
	var fine := Tex._noise(0.16, 9, 3)
	var img := Image.create(256, 256, true, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var r := 0.5 + Tex._tileable(soft, x, y, 256) * 0.95
			var g := 0.5 + Tex._tileable(fine, x, y, 256) * 0.9
			var cell := (int(x / 4.0) + int(y / 4.0)) % 2 == 0
			var thread := absf(sin((x if cell else y) * PI / 4.0))
			img.set_pixel(x, y, Color(clampf(r, 0, 1), clampf(g, 0, 1), clampf(0.42 + thread * 0.26 + (g - 0.5) * 0.4, 0, 1)))
	img.generate_mipmaps()
	_noise = ImageTexture.create_from_image(img)
	return _noise


static func surface(team: int, first_person := false, skin := "") -> ShaderMaterial:
	var paint := Shop.paint(skin)
	var key := "%d%s%s" % [team, "f" if first_person else "", skin if paint else ""]
	if _mats.has(key):
		return _mats[key]
	var base := PackedColorArray()
	var edge := PackedColorArray()
	var prop := PackedVector4Array()
	var t: Dictionary = TEAMS[team].merged(paint)
	for n in COMMON:
		var e: Array = COMMON[n]
		base.append(Color(t.get(n, e[0])))
		edge.append(Color(t[n]).lightened(0.25) if t.has(n) else Color(e[1]))
		prop.append(Vector4(e[2], e[3], e[4], e[5]))
	while base.size() < 24:
		base.append(Color.MAGENTA)
		edge.append(Color.MAGENTA)
		prop.append(Vector4(0, 1, 0, 1))
	var m := ShaderMaterial.new()
	m.shader = load("res://src/view/surface.gdshader")
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("edge", edge)
	m.set_shader_parameter("prop", prop)
	m.set_shader_parameter("camo_a", Color(t.a))
	m.set_shader_parameter("camo_b", Color(t.b))
	m.set_shader_parameter("noise_tex", _noise_tex())
	m.set_shader_parameter("z_clip", 0.12 if first_person else 1.0)
	m.set_meta("first_person", first_person)
	_mats[key] = m
	return m


## Props of the winter map: same material, snow lying on everything that faces up.
static func snowy() -> ShaderMaterial:
	if not _mats.has("snowy"):
		_mats["snowy"] = surface(0).duplicate()
		_mats["snowy"].set_shader_parameter("snow", 1.0)
	return _mats["snowy"]


static func glass(first_person := false) -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color = Color(0.25, 0.5, 0.62, 0.28)
		_glass.metallic = 0.5
		_glass.roughness = 0.05
	if not first_person:
		return _glass
	var m: StandardMaterial3D = _mats.get("glass_fp")
	if m == null:
		m = _glass.duplicate()
		m.use_z_clip_scale = true
		m.z_clip_scale = 0.12
		_mats["glass_fp"] = m
	return m
