class_name Kit
extends RefCounted
## Shared look: dockyard signage. Ink, off-white and hazard yellow, cut corners.

const INK := Color("0a1117")
const PANEL := Color(0.035, 0.06, 0.08, 0.78)
const PAPER := Color("f3eee2")
const MUTED := Color("9fb0bb")
const ACCENT := Color("ffc629")
const DANGER := Color("ff4b33")
const GOOD := Color("7fe39a")
const ROT := Color("a4d64e")  ## the infected

static var _fonts := {}
static var _guns := {}


## System fonts only, so no font file is redistributed.
static func font(weight := 700) -> Font:
	if not _fonts.has(weight):
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Apple SD Gothic Neo", "Malgun Gothic", "Noto Sans CJK KR", "Noto Sans KR", "sans-serif"])
		f.font_weight = weight
		_fonts[weight] = f
	return _fonts[weight]


static func cut(r: Rect2, c := 10.0) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([a, Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), b, Vector2(a.x + c, b.y), Vector2(a.x, b.y - c)])


static func panel(ci: CanvasItem, r: Rect2, col := PANEL, c := 10.0) -> void:
	ci.draw_colored_polygon(cut(r, c), col)


## Panel that fades out sideways, so the HUD sits on the scene instead of boxing it in.
static func fade(ci: CanvasItem, r: Rect2, col: Color, to_right := true) -> void:
	var none := Color(col, 0.0)
	var a := col if to_right else none
	var b := none if to_right else col
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([a, b, b, a]))


static var _bp := PackedVector2Array()
static var _bc := PackedColorArray()
static var _bi := PackedInt32Array()


## Queues a convex shape. flush() draws everything queued with a single draw call;
## separate polygons would each cost one.
static func queue(points: Array[Vector2], top: Color, low: Color, top_count: int) -> void:
	var base := _bp.size()
	for i in points.size():
		_bp.append(points[i])
		_bc.append(top if i < top_count else low)
		if i >= 2:
			_bi.append_array([base, base + i - 1, base + i])


static func flush(ci: CanvasItem) -> void:
	if _bi.size():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _bi, _bp, _bc)
	_bp.clear()
	_bc.clear()
	_bi.clear()


## Slanted bar segment, lit from the top. Queued.
static func slab(r: Rect2, col: Color, slant := 5.0) -> void:
	if r.size.x < 0.5:
		return
	var a := r.position
	var b := r.end
	queue([Vector2(a.x + slant, a.y), Vector2(b.x + slant, a.y), b, Vector2(a.x, b.y)], Color(col.lightened(0.22), col.a), Color(col.darkened(0.22), col.a), 2)


## Small standing, crouching or jumping figure. c is the middle of the feet.
static func figure(ci: CanvasItem, c: Vector2, pose: String, col: Color) -> void:
	var pts: Array = {
		"stand": [Vector2(0, -25), [Vector2(0, -20), Vector2(0, -10)], [Vector2(-4, 0), Vector2(0, -10), Vector2(4, 0)], [Vector2(-5, -11), Vector2(0, -18), Vector2(6, -14)]],
		"crouch": [Vector2(2, -18), [Vector2(1, -13), Vector2(-3, -6)], [Vector2(-6, 0), Vector2(-3, -6), Vector2(4, -7), Vector2(4, 0)], [Vector2(1, -11), Vector2(8, -10)]],
		"jump": [Vector2(1, -28), [Vector2(0, -23), Vector2(-1, -14)], [Vector2(-7, -7), Vector2(-1, -14), Vector2(5, -12), Vector2(3, -5)], [Vector2(-7, -22), Vector2(0, -21), Vector2(7, -26)]],
	}[pose]
	ci.draw_circle(c + pts[0], 3.4, col)
	for i in range(1, 4):
		var line := PackedVector2Array()
		for p in pts[i]:
			line.append(c + p)
		ci.draw_polyline(line, col, 3.6 if i == 1 else 2.6, true)


static func hazard(ci: CanvasItem, r: Rect2, col := ACCENT, step := 12.0) -> void:
	var x := r.position.x
	while x < r.end.x:
		var x2 := minf(x + step * 0.55, r.end.x)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x + r.size.y * 0.6, r.position.y), Vector2(x2 + r.size.y * 0.6, r.position.y), Vector2(x2, r.end.y), Vector2(x, r.end.y)]), col)
		x += step


## White side silhouettes rasterised from the same models (art/kit.py).
static func gun(ci: CanvasItem, id: String, center: Vector2, width: float, col: Color, max_h := 999.0) -> void:
	if id.begins_with("z_"):  # three claw marks
		for i in 3:
			var h := minf(width * 0.22, max_h * 0.5)
			var p := center + Vector2((i - 1) * h * 0.62, 0)
			var s := 1.0 if i == 1 else 0.8
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0.42, -1.0) * h * s, p + Vector2(0.14, 0.1) * h * s, p + Vector2(-0.42, 1.0) * h * s, p + Vector2(-0.10, -0.05) * h * s]), col)
		return
	if not _guns.has(id):
		var img: Image = load("res://assets/icons/%s.png" % id).get_image()
		img = img.get_region(img.get_used_rect().grow(4).intersection(Rect2i(Vector2i.ZERO, img.get_size())))
		img.generate_mipmaps()
		_guns[id] = ImageTexture.create_from_image(img)
	var t: Texture2D = _guns[id]
	var sz := t.get_size() * minf(width / t.get_width(), max_h / t.get_height())
	ci.draw_texture_rect(t, Rect2(center - sz / 2, sz), false, col)


static func text(ci: CanvasItem, s: String, pos: Vector2, size: int, col := PAPER, align := 0, weight := 700, shadow := true) -> float:
	## align: 0 left, 1 centre, 2 right. pos is on the baseline. Returns the width.
	var f := font(weight)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos - Vector2(w * align * 0.5, 0)
	if shadow:
		ci.draw_string(f, p + Vector2(0, 1.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.55 * col.a))
	ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w


static func width(s: String, size: int, weight := 700) -> float:
	return font(weight).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
