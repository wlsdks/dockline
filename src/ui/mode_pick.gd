class_name ModePick
extends Control
## Full-screen choice between the ways to play. Each card shows a scene staged in this game.

signal picked(mode: String)
signal back

static var _art := {}  ## a picture must outlive the frame it is drawn in
var _cards: Array[Card] = []
var _t := 0.0


class Card extends Button:
	var mode := ""
	var art: Texture2D
	var glow := 0.0
	var wait := 0.0

	func _process(dt: float) -> void:
		wait = maxf(0.0, wait - dt)
		glow = move_toward(glow, 1.0 if is_hovered() or has_focus() else 0.0, dt * 6.0)
		queue_redraw()

	func _draw() -> void:
		var k := 1.0 - pow(clampf(wait / 0.35, 0, 1), 3)
		var m: Dictionary = MatchState.MODES[mode]
		var on := mode == Settings.mode
		var tint := Kit.ROT if mode == "zombie" else Kit.ACCENT
		var r := Rect2(Vector2(0, (1.0 - k) * 40.0 - glow * 8.0), size)
		var shape := Kit.cut(r, 22)
		ModePick.picture(self, art, r, shape, Color(0.62, 0.66, 0.7).lerp(Color.WHITE, glow), 1.08 + glow * 0.05, 0.74 if mode != "bomb" else 0.66)
		var low := Rect2(r.position + Vector2(0, r.size.y * 0.48), Vector2(r.size.x, r.size.y * 0.52))
		var none := Color(Kit.INK, 0.0)
		draw_polygon(PackedVector2Array([low.position, Vector2(low.end.x, low.position.y), low.end, Vector2(low.position.x + 22, low.end.y), Vector2(low.position.x, low.end.y - 22)]), PackedColorArray([none, none, Color(Kit.INK, 0.97), Color(Kit.INK, 0.97), Color(Kit.INK, 0.95)]))
		var x := r.position.x + 24
		var y := r.end.y - 104
		Kit.panel(self, Rect2(r.position + Vector2(20, 20), Vector2(56, 27)), tint, 7)
		Kit.text(self, m.tag, r.position + Vector2(48, 39), 15, Kit.INK, 1, 800, false)
		if on:
			Kit.panel(self, Rect2(r.end.x - 104, r.position.y + 20, 72, 27), Color(Kit.INK, 0.88), 7)
			Kit.text(self, "선택됨", Vector2(r.end.x - 68, r.position.y + 39), 15, Kit.PAPER, 1, 800)
		Kit.text(self, m.title, Vector2(x - 2, y), 36, Kit.PAPER, 0, 800)
		Kit.text(self, m.line, Vector2(x, y + 27), 16, tint, 0, 700)
		draw_multiline_string(Kit.font(600), Vector2(x, y + 53), m.rule, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 48, 14, 2, Color(Kit.PAPER, 0.85))
		shape.append(shape[0])
		draw_polyline(shape, Color(tint, 1.0) if on or glow > 0.05 else Color(1, 1, 1, 0.16), 3.0 if on else 1.0 + 2.0 * glow, true)


## Fills a cut-corner shape with part of a wide picture. at = which part, 0 left to 1 right.
static func picture(ci: CanvasItem, tex: Texture2D, r: Rect2, shape: PackedVector2Array, col: Color, zoom := 1.0, at := 0.7) -> void:
	var t := tex.get_size()
	var fit := maxf(r.size.x / t.x, r.size.y / t.y) * zoom
	var part := r.size / fit / t
	var from := Vector2(1.0 - part.x, 1.0 - part.y) * Vector2(at, 0.5)
	var uv := PackedVector2Array()
	for p in shape:
		uv.append(from + (p - r.position) / r.size * part)
	ci.draw_colored_polygon(shape, col, uv, tex)


static func art_for(map: String, mode: String) -> Texture2D:
	var path := "res://assets/ui/%s%s.webp" % [Arena.MAPS[map].art, mode]
	if not _art.has(path):
		_art[path] = load(path)
	return _art[path]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for m in MatchState.MODES:
		var c := Card.new()
		c.mode = m
		c.name = m
		c.art = art_for(Settings.map, m)
		c.wait = 0.35 + 0.07 * _cards.size()
		for s in ["normal", "hover", "pressed", "focus"]:
			c.add_theme_stylebox_override(s, StyleBoxEmpty.new())
		c.pressed.connect(func(): picked.emit(m))
		add_child(c)
		_cards.append(c)
	var out := Menu.button("돌아가기", func(): back.emit())
	out.name = "Back"
	add_child(out)
	resized.connect(_place)
	_place()
	for c in _cards:
		if c.mode == Settings.mode:
			c.grab_focus()


func _place() -> void:
	var gap := 18.0
	var w := (size.x - 120.0 - gap * (_cards.size() - 1)) / _cards.size()
	for i in _cards.size():
		_cards[i].position = Vector2(60 + i * (w + gap), 132)
		_cards[i].size = Vector2(w, size.y - 132 - 88)
	var out: Button = get_node("Back")
	out.position = Vector2(60, size.y - 66)
	out.size = Vector2(130, 42)


func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		back.emit()


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.INK, clampf(_t / 0.2, 0, 1)))
	Kit.hazard(self, Rect2(60, 38, 60, 8), Kit.ACCENT, 14)
	Kit.text(self, "모드 선택", Vector2(56, 104), 54, Kit.PAPER, 0, 800)
	Kit.text(self, Arena.MAPS[Settings.map].title, Vector2(72 + Kit.width("모드 선택", 54, 800), 102), 19, Kit.ACCENT, 0, 700)
