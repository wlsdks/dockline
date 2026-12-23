class_name Menu
extends Control
## Title, loadout, settings and record screens over a live 3D backdrop.

signal start_pressed
signal resume_pressed
signal leave_pressed
signal changed

signal host_pressed(ip: String)
signal join_pressed(code: String)
signal bought
signal preview(skin: String)

const TABS := [["출격", "play"], ["친구전", "friends"], ["무기", "guns"], ["상점", "shop"], ["설정", "settings"], ["조작", "keys"], ["전적", "record"]]

var in_match := false
var tab := "play"
var solids: Array = []
var note := ""  ## last word about a room: errors, or what is going on
var busy := false
var leave_text := "경기 나가기"
var _shelf := "skin"
var _pick := ""
var _ip := ""
var _typed := ""
var _left := VBoxContainer.new()
var _body := VBoxContainer.new()
var _tabs := HBoxContainer.new()
var _main_button: Button
var _license := MarginContainer.new()
var _modes: ModePick


class ModeCard extends Button:
	var mode := ""

	func _draw() -> void:
		var m: Dictionary = MatchState.MODES[mode]
		var hot := is_hovered() or has_focus()
		var r := Rect2(Vector2.ZERO, size)
		var tint := Kit.ROT if mode == "zombie" else Kit.ACCENT
		ModePick.picture(self, ModePick.art_for(Settings.map, mode), r, Kit.cut(r, 16), Color.WHITE if hot else Color(0.85, 0.87, 0.9), 1.0, 1.0)
		Kit.fade(self, Rect2(0, 0, size.x * 0.75, size.y - 16), Color(Kit.INK, 0.9))
		Kit.text(self, "모드", Vector2(20, 32), 14, Kit.PAPER, 0, 700)
		Kit.text(self, m.title, Vector2(18, size.y - 66), 36, Kit.PAPER, 0, 800)
		Kit.text(self, m.line, Vector2(20, size.y - 40), 16, tint, 0, 700)
		Kit.panel(self, Rect2(size.x - 146, size.y - 50, 132, 36), Kit.PAPER if hot else tint, 9)
		Kit.text(self, "모드 바꾸기", Vector2(size.x - 80, size.y - 26), 17, Kit.INK, 1, 800, false)
		var edge := Kit.cut(r.grow(-1), 16)
		edge.append(edge[0])
		draw_polyline(edge, tint if hot else Color(1, 1, 1, 0.2), 2.0, true)


class GunCard extends Button:
	var id := ""

	func _draw() -> void:
		var on := button_pressed
		var def := WeaponDefs.get_def(id)
		var ink := Kit.INK if on else Kit.PAPER
		Kit.text(self, def.name, Vector2(18, 25), 18, ink, 0, 800, false)
		Kit.gun(self, id, Vector2(size.x - 108, size.y / 2), 170, ink, 58)
		var rate: float = 1.0 / def.interval
		var steady: float = 1.0 - (float(def.recoil_up) + def.spread * 0.3) / 1.6 if id != "sniper" else 0.35
		var bars := [["위력", minf(def.damage * def.get("pellets", 1), 108.0) / 108.0], ["연사", rate / 14.0], ["안정", steady], ["기동", (def.speed - 0.8) / 0.32], ["관통", def.pierce / 1.5]]
		for i in 5:
			var p := Vector2(18 + (i % 2) * 116, 43 + (i / 2) * 15)
			Kit.text(self, bars[i][0], p + Vector2(0, 5), 12, Color(ink, 0.75), 0, 600, false)
			draw_rect(Rect2(p + Vector2(30, -3), Vector2(66, 6)), Color(ink, 0.2))
			draw_rect(Rect2(p + Vector2(30, -3), Vector2(66 * clampf(bars[i][1], 0.06, 1.0), 6)), ink)


class ShopCard extends Button:
	var id := ""

	func _draw() -> void:
		var it: Dictionary = Shop.ITEMS[id]
		var ink := Kit.INK if button_pressed else Kit.PAPER
		var pic := Vector2(size.x - 50, size.y / 2 - 3)
		match it.kind:
			"skin":
				var tan := Color(it.paint.get("tan", "8c7452"))
				var pts := Kit.cut(Rect2(size.x - 92, 10, 80, size.y - 20), 9)
				draw_colored_polygon(pts, Color(it.paint.get("poly", "3c4237")))
				Kit.gun(self, Settings.primary, Vector2(size.x - 52, size.y / 2), 70, tan.lightened(0.25), 30)
			"cross":
				Kit.panel(self, Rect2(size.x - 92, 10, 80, size.y - 20), Color("33434e"), 9)
				Hud.cross(self, id, Vector2(size.x - 52, size.y / 2), 5.0, Color(Settings.cross_color))
			"badge":
				Hud.badge(self, id, pic + Vector2(0, 3), 20.0, 1.0)
		Kit.text(self, it.name, Vector2(14, size.y / 2 - 3), 16, ink, 0, 800, false)
		var state := "장착 중" if Shop.worn[it.kind] == id else ("보유" if Shop.has(id) else "%d P" % it.price)
		var col := ink if button_pressed else (Kit.GOOD if Shop.has(id) else Kit.ACCENT)
		Kit.text(self, state, Vector2(14, size.y / 2 + 17), 13, col, 0, 700, false)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = make_theme()
	_left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_left.offset_left = 60
	_left.offset_right = 540
	_left.offset_top = 126
	_left.offset_bottom = -22
	_left.add_theme_constant_override("separation", 13)
	add_child(_left)
	_tabs.add_theme_constant_override("separation", 4)
	_left.add_child(_tabs)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	_left.add_child(_body)
	_main_button = button("", _go, true)
	_left.add_child(_main_button)
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.add_theme_constant_override("separation", 8)
	_left.add_child(foot)
	_license.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 60)
	_license.visible = false
	add_child(_license)


func _go() -> void:
	if in_match:
		resume_pressed.emit()
	else:
		start_pressed.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.INK, 0.55 if in_match else 0.0))
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(650, 0), Vector2(570, size.y), Vector2(0, size.y)]), Color(Kit.INK, 0.9))
	draw_colored_polygon(PackedVector2Array([Vector2(650, 0), Vector2(656, 0), Vector2(576, size.y), Vector2(570, size.y)]), Kit.ACCENT)
	if _license.visible:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.INK, 0.96))
		return
	Kit.hazard(self, Rect2(60, 38, 60, 8), Kit.ACCENT, 14)
	Kit.text(self, "부두전선", Vector2(56, 106), 66, Kit.PAPER, 0, 800)
	Kit.text(self, "일시정지" if in_match else Arena.MAPS[Settings.map].title, Vector2(312, 104), 19, Kit.ACCENT, 0, 700)


static func box(c: Color, border := Color.TRANSPARENT, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.corner_radius_top_right = 9
	s.corner_radius_bottom_left = 9
	s.corner_detail = 1
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = 7
	s.content_margin_bottom = 7
	if border.a > 0:
		s.border_color = border
		s.set_border_width_all(2)
	return s


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = Kit.font(700)
	t.default_font_size = 17
	t.set_stylebox("normal", "Button", box(Color("1b2932")))
	t.set_stylebox("hover", "Button", box(Color("2c414e")))
	t.set_stylebox("pressed", "Button", box(Kit.ACCENT))
	t.set_stylebox("hover_pressed", "Button", box(Kit.ACCENT.lightened(0.25)))
	t.set_stylebox("disabled", "Button", box(Color(0.1, 0.14, 0.17, 0.8)))
	t.set_color("font_disabled_color", "Button", Color(Kit.PAPER, 0.4))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, Color(Kit.PAPER, 0.8)))
	for k in ["font_color", "font_hover_color", "font_focus_color"]:
		t.set_color(k, "Button", Kit.PAPER)
	for k in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(k, "Button", Kit.INK)
	t.set_color("font_color", "Label", Kit.PAPER)
	var track := StyleBoxFlat.new()
	track.bg_color = Color("2a3a45")
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Kit.ACCENT
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return t


static func label(text: String, sz := 17, col := Kit.PAPER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


static func button(text: String, f: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(f)
	b.custom_minimum_size.y = 40
	if primary:
		b.add_theme_stylebox_override("normal", box(Kit.ACCENT))
		b.add_theme_stylebox_override("hover", box(Kit.ACCENT.lightened(0.3)))
		b.add_theme_font_override("font", Kit.font(800))
		b.add_theme_font_size_override("font_size", 28)
		for k in ["font_color", "font_hover_color", "font_focus_color"]:
			b.add_theme_color_override(k, Kit.INK)
		b.custom_minimum_size.y = 58
	return b


func _choice(title: String, options: Array, current, set_value: Callable) -> void:
	if title:
		_body.add_child(label(title, 14, Kit.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var g := ButtonGroup.new()
	for o in options:
		var b := Button.new()
		b.text = o[0]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = o[1] == current
		b.custom_minimum_size.y = 38
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			set_value.call(o[1])
			changed.emit())
		row.add_child(b)
	_body.add_child(row)


func _slider(title: String, lo: float, hi: float, st: float, v: float, fmt: String, set_value: Callable) -> void:
	var head := HBoxContainer.new()
	var name_l := label(title, 14, Kit.MUTED)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_l)
	var val := label(fmt % v, 15)
	head.add_child(val)
	_body.add_child(head)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = st
	s.value = v
	s.custom_minimum_size.y = 24
	s.value_changed.connect(func(x):
		set_value.call(x)
		val.text = fmt % x
		changed.emit())
	_body.add_child(s)


func _rows(rows: Array, sz := 16) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 28)
	g.add_theme_constant_override("v_separation", 6)
	for r in rows:
		g.add_child(label(r[0], sz, Kit.MUTED))
		g.add_child(label(r[1], sz))
	_body.add_child(g)


func open(p_in_match: bool) -> void:
	in_match = p_in_match
	visible = true
	_show_license(false)
	_main_button.text = "계속하기" if in_match else "경기 시작"
	var foot := _left.get_node("Foot")
	for ch in foot.get_children():
		ch.queue_free()
	if in_match:
		foot.add_child(button(leave_text, func(): leave_pressed.emit()))
	foot.add_child(button("오픈소스 라이선스", func(): _show_license(true)))
	foot.add_child(button("게임 종료", func(): get_tree().quit()))
	show_tab("guns" if in_match else "play")
	_main_button.grab_focus()
	queue_redraw()


func show_tab(id: String) -> void:
	tab = id
	_main_button.visible = in_match or id != "friends"
	if id != "shop":
		preview.emit("")
	for ch in _tabs.get_children() + _body.get_children():
		ch.get_parent().remove_child(ch)
		ch.queue_free()
	var g := ButtonGroup.new()
	for t in TABS:
		if in_match and t[1] in ["play", "record", "friends", "shop"]:
			continue
		var b := Button.new()
		b.text = t[0]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = t[1] == id
		b.custom_minimum_size = Vector2(64, 38)
		b.add_theme_font_size_override("font_size", 15)
		for k in ["normal", "hover", "pressed", "hover_pressed"]:
			var s: StyleBoxFlat = theme.get_stylebox(k, "Button").duplicate()
			s.content_margin_left = 6
			s.content_margin_right = 6
			b.add_theme_stylebox_override(k, s)
		b.pressed.connect(func(): show_tab.call_deferred(t[1]))
		_tabs.add_child(b)
	match id:
		"friends":
			_friends()
		"shop":
			_shop()
		"play":
			var maps := []
			for k in Arena.MAPS:
				maps.append([Arena.MAPS[k].title, k])
			_choice("", maps, Settings.map, func(v): Settings.map = v)
			var c := ModeCard.new()
			c.name = "Mode"
			c.mode = Settings.mode
			c.custom_minimum_size.y = 196
			for s in ["normal", "hover", "pressed", "focus"]:
				c.add_theme_stylebox_override(s, StyleBoxEmpty.new())
			c.pressed.connect(pick_mode)
			_body.add_child(c)
			var sizes := [["혼자", 1], ["3명", 3], ["5명", 5], ["8명", 8]] if Settings.mode == "zombie" else [["3 대 3", 3], ["5 대 5", 5], ["8 대 8", 8]]
			if not sizes.any(func(e): return e[1] == Settings.team_size):
				Settings.team_size = 5
			_choice("생존자 수 (빈자리는 봇)" if Settings.mode == "zombie" else "인원", sizes, Settings.team_size, func(v): Settings.team_size = v)
			_choice("봇 난이도", [["쉬움", 0], ["보통", 1], ["어려움", 2]], Settings.difficulty, func(v): Settings.difficulty = v)
		"guns":
			_body.add_child(label("다음 부활부터 적용됩니다" if in_match else "주무기", 14, Kit.MUTED))
			var bg := ButtonGroup.new()
			for id2 in WeaponDefs.PRIMARIES:
				var c := GunCard.new()
				c.id = id2
				c.toggle_mode = true
				c.button_group = bg
				c.button_pressed = id2 == Settings.primary
				c.custom_minimum_size.y = 80
				c.pressed.connect(func():
					Settings.primary = id2
					changed.emit())
				_body.add_child(c)
			_body.add_child(label("모든 병사는 권총, 단검, 수류탄 1개를 함께 지닙니다", 14, Kit.MUTED))
		"settings":
			_slider("마우스 감도", 0.1, 4.0, 0.05, Settings.sensitivity, "%.2f", func(v): Settings.sensitivity = v)
			_slider("시야각", 60, 100, 1, Settings.fov, "%d", func(v): Settings.fov = v)
			_slider("음량", 0, 1, 0.05, Settings.volume, "%.2f", func(v): Settings.volume = v)
			_choice("조준점 색", [["초록", "6dffa0"], ["노랑", "ffe14d"], ["하늘", "6fe0ff"], ["분홍", "ff8ad8"], ["하양", "ffffff"]], Settings.cross_color, func(v): Settings.cross_color = v)
			_choice("화면", [["창", false], ["전체 화면", true]], Settings.fullscreen, func(v): Settings.fullscreen = v)
		"keys":
			_rows([["이동", "W A S D"], ["점프", "Space (공중 사격 가능)"], ["앉기", "C 또는 Ctrl"], ["조용히 걷기", "Shift"], ["사격", "왼쪽 클릭"], ["저격 조준경", "오른쪽 클릭"], ["재장전", "R"], ["무기 선택", "1 2 3 4 또는 휠"], ["직전 무기", "Q"], ["설치·해체·일으키기", "E 길게"], ["바리케이드·포탑", "B (좀비 모드)"], ["점수판", "Tab"], ["메뉴", "Esc"]])
		"record":
			var d := Career.data
			var m := maxi(1, int(d.get("matches", 0)))
			_rows([["경기", "%d전 %d승 (승률 %d%%)" % [d.get("matches", 0), d.get("wins", 0), 100 * int(d.get("wins", 0)) / m]], ["킬 / 데스 / 도움", "%d / %d / %d" % [d.get("kills", 0), d.get("deaths", 0), d.get("assists", 0)]], ["K/D", "%.2f" % Career.ratio(d.get("kills", 0), d.get("deaths", 0))], ["헤드샷", "%d (킬의 %d%%)" % [d.get("headshots", 0), 100 * int(d.get("headshots", 0)) / maxi(1, int(d.get("kills", 0)))]], ["최다 연속 킬", str(d.get("best_streak", 0))], ["좀비 모드", "최고 %d웨이브 · %d 처치" % [d.get("best_wave", 0), d.get("zombies", 0)]]], 19)


## Opens the full-screen choice of modes.
func pick_mode() -> void:
	if _modes:
		return
	_modes = ModePick.new()
	_left.visible = false
	add_child(_modes)
	_modes.picked.connect(func(m):
		Settings.mode = m
		changed.emit()
		_close_modes())
	_modes.back.connect(_close_modes)


func _close_modes() -> void:
	if _modes == null:
		return
	_modes.queue_free()
	_modes = null
	_left.visible = true
	show_tab("play")
	_main_button.grab_focus()


func _show_license(on: bool) -> void:
	_license.visible = on
	_left.visible = not on
	for ch in _license.get_children():
		ch.queue_free()
	if on:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 12)
		v.add_child(label("오픈소스 라이선스", 32))
		var t := TextEdit.new()
		t.editable = false
		t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		t.size_flags_vertical = Control.SIZE_EXPAND_FILL
		t.text = license_text()
		v.add_child(t)
		v.add_child(button("돌아가기", func(): _show_license(false)))
		_license.add_child(v)
	queue_redraw()


static func license_text() -> String:
	var s := "부두전선: MIT License. 게임 코드, 모델, 텍스처, 소리, 맵은 모두 이 프로젝트에서 직접 만들었습니다.\n\n"
	s += "이 게임은 Godot Engine을 사용합니다.\n\n" + Engine.get_license_text() + "\n\n엔진에 포함된 서드파티 구성 요소\n"
	for c in Engine.get_copyright_info():
		s += "\n" + c.name + "\n"
		for p in c.parts:
			for line in p.copyright:
				s += "  © " + line + "\n"
			s += "  License: " + p.license + "\n"
	var lic := Engine.get_license_info()
	for k in lic:
		s += "\n\n=== " + k + " ===\n" + lic[k]
	return s


func _line(text: String, hint: String, most: int, on_change: Callable) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.max_length = most
	e.custom_minimum_size.y = 42
	e.add_theme_font_size_override("font_size", 19)
	e.add_theme_stylebox_override("normal", box(Color("101b23"), Color("33434e")))
	e.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, Kit.ACCENT))
	e.text_changed.connect(on_change)
	return e


func _wrap(text: String, col := Kit.MUTED) -> Label:
	var l := label(text, 14, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Playing with people on the same network.
func _friends() -> void:
	_body.add_child(label("내 이름", 14, Kit.MUTED))
	_body.add_child(_line(Settings.nick, "이름", 10, func(v): Settings.nick = Settings.clean_name(v)))
	var ips := Net.addresses()
	if not _ip in ips:
		_ip = ips[0] if ips.size() else ""
	if ips.size() > 1:
		_choice("방을 열 네트워크", ips.slice(0, 3).map(func(i): return [i, i]), _ip, func(v): _ip = v)
	var host := button("방 만들기", func(): host_pressed.emit(_ip), true)
	host.disabled = busy or ips.is_empty()
	_body.add_child(host)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	_body.add_child(gap)
	_body.add_child(label("친구에게 받은 방 코드", 14, Kit.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var e := _line(_typed, "예: ABCDE-23456", 14, func(v): _typed = v)
	e.name = "Code"
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text_submitted.connect(func(v): join_pressed.emit(v))
	row.add_child(e)
	var go := button("참가하기", func(): join_pressed.emit(_typed))
	go.disabled = busy
	row.add_child(go)
	_body.add_child(row)
	if note != "":
		_body.add_child(_wrap(note, Kit.ACCENT))
	elif ips.is_empty():
		_body.add_child(_wrap("연결된 공유기나 와이파이가 없어요", Kit.ACCENT))
	_body.add_child(_wrap("같은 와이파이나 공유기에 연결된 친구와 할 수 있어요. 인터넷에는 공개되지 않고, 방을 닫으면 접속도 함께 닫혀요. 처음 방을 열 때 컴퓨터가 네트워크 연결을 허용할지 물어볼 수 있어요."))


func say(text: String, p_busy := false) -> void:
	note = text
	busy = p_busy
	if visible and tab == "friends":
		show_tab.call_deferred("friends")


func _shop() -> void:
	var head := HBoxContainer.new()
	var l := _wrap("경기로 모은 포인트로만 살 수 있고, 성능은 똑같아요")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	head.add_child(label("%d P" % Shop.coins, 22, Kit.ACCENT))
	_body.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for k in Shop.KINDS:
		var b := Button.new()
		b.text = Shop.KINDS[k]
		b.toggle_mode = true
		b.button_pressed = k == _shelf
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_shelf = k
			_pick = ""
			show_tab.call_deferred("shop"))
		row.add_child(b)
	_body.add_child(row)
	if _pick == "" or Shop.ITEMS[_pick].kind != _shelf:
		_pick = Shop.worn[_shelf]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 7)
	var g := ButtonGroup.new()
	for id in Shop.of_kind(_shelf):
		var c := ShopCard.new()
		c.id = id
		c.name = id
		c.toggle_mode = true
		c.button_group = g
		c.button_pressed = id == _pick
		c.custom_minimum_size.y = 58
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.pressed.connect(func():
			_pick = id
			show_tab.call_deferred("shop"))
		grid.add_child(c)
	_body.add_child(grid)
	var it: Dictionary = Shop.ITEMS[_pick]
	var act := button("", _take)
	act.name = "Take"
	if Shop.worn[_shelf] == _pick:
		act.text = "장착 중"
		act.disabled = true
	elif Shop.has(_pick):
		act.text = "%s 장착하기" % it.name
	elif Shop.coins >= it.price:
		act.text = "%s 사고 장착하기  ·  %d P" % [it.name, it.price]
	else:
		act.text = "%d P가 더 필요해요" % (it.price - Shop.coins)
		act.disabled = true
	_body.add_child(act)
	preview.emit(_pick if _shelf == "skin" else "")


func _take() -> void:
	var had := Shop.has(_pick)
	if had or Shop.buy(_pick):
		if not had:
			bought.emit()
		Shop.wear(_pick)
		Career.save_file()
		changed.emit()
	show_tab.call_deferred("shop")
