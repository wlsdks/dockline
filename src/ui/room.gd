class_name Room
extends Control
## Waiting room: who is here, which side they are on, and the rules the host picked.

signal leave_pressed

const LEVELS := ["쉬움", "보통", "어려움"]

var net: Net
var _side := VBoxContainer.new()
var _over := Control.new()  ## buttons that sit on the drawn seats
var _ready_b: Button
var _t := 0.0
var _copied := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Menu.make_theme()
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_over)
	_side.add_theme_constant_override("separation", 7)
	add_child(_side)
	resized.connect(refresh)
	net.changed.connect(refresh)
	refresh()


func _process(dt: float) -> void:
	_t += dt
	_copied -= dt
	queue_redraw()


func _row(title: String, options: Array, current, f: Callable, on := true) -> void:
	_side.add_child(Menu.label(title, 14, Kit.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	var g := ButtonGroup.new()
	for o in options:
		var b := Button.new()
		b.text = o[0]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = o[1] == current
		b.disabled = not on and o[1] != current
		b.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
		b.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
		b.custom_minimum_size.y = 34
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): f.call(o[1]))
		row.add_child(b)
	_side.add_child(row)


func refresh() -> void:
	if not net.active() or net.me().is_empty():
		return
	for ch in _side.get_children() + _over.get_children():
		ch.get_parent().remove_child(ch)
		ch.queue_free()
	var host := net.is_host()
	var r := net.room
	var me := net.me()
	var free: bool = not r.playing
	_side.position = Vector2(size.x - 420, 150)
	_side.size = Vector2(360, size.y - 172)
	_row("맵", Arena.MAPS.keys().map(func(k): return [Arena.MAPS[k].title, k]), r.map, func(v): net.set_rule("map", v), host and free)
	_row("모드", MatchState.MODES.keys().map(func(k): return [MatchState.MODES[k].title, k]), r.mode, func(v): net.set_rule("mode", v), host and free)
	_row("생존자 수" if r.mode == "zombie" else "팀 인원", Net.SIZES.map(func(n): return [str(n), n]), r.team_size, func(v): net.set_rule("team_size", v), host and free)
	_row("봇 난이도", [[LEVELS[0], 0], [LEVELS[1], 1], [LEVELS[2], 2]], r.difficulty, func(v): net.set_rule("difficulty", v), host and free)
	_row("내 주무기", [["소총", "rifle"], ["기관단총", "smg"], ["산탄총", "shotgun"], ["저격총", "sniper"]], me.primary, func(v):
		Settings.primary = v
		net.choose({primary = v}))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side.add_child(gap)
	if host:
		_ready_b = Menu.button("경기 시작", func(): net.start_match(), true)
		_ready_b.disabled = not net.can_start()
	else:
		_ready_b = Menu.button("준비 취소" if me.ready else "준비", func(): net.choose({ready = not net.me().ready}), not me.ready)
		_ready_b.disabled = not free
		_ready_b.custom_minimum_size.y = 58
	_side.add_child(_ready_b)
	_side.add_child(Menu.button("방 나가기", func(): leave_pressed.emit()))
	if host:
		var copy := Menu.button("코드 복사", func():
			DisplayServer.clipboard_set(net.code)
			_copied = 1.6)
		copy.position = Vector2(436, 84)
		copy.size = Vector2(112, 40)
		_over.add_child(copy)
	for t in 0 if r.mode == "zombie" else 2:
		if t != me.team and free and net.people.filter(func(p): return p.team == t).size() < r.team_size:
			var b := Menu.button("이쪽 팀으로", func(): net.choose({team = t}))
			b.position = _seat(t, 0).position + Vector2(_seat(t, 0).size.x - 118, -54)
			b.size = Vector2(118, 36)
			_over.add_child(b)
	if host:
		for t in 2:
			var i := 0
			for p in net.people.filter(func(q): return q.team == t):
				if p.seat != 1:
					var x := Menu.button("내보내기", func(): net.kick(p.seat))
					x.add_theme_font_size_override("font_size", 13)
					x.custom_minimum_size.y = 0
					var s := _seat(t, i)
					x.size = Vector2(76, 28)
					x.position = Vector2(s.end.x - 84, s.get_center().y - 14)
					_over.add_child(x)
				i += 1
	queue_redraw()


func _seat(team: int, i: int) -> Rect2:
	var n: int = net.room.team_size
	var w := (size.x - 420 - 60 - 40 - 20) / 2
	var h := minf(62.0, (size.y - 224 - 60) / n)
	return Rect2(60 + team * (w + 20), 214 + i * h, w, h - 6)


## Zombie mode: the other half shows what the squad is up against.
func _horde() -> void:
	var head := _seat(1, 0)
	Kit.text(self, "감염자", head.position + Vector2(0, -20), 22, Kit.ROT, 0, 800)
	draw_rect(Rect2(head.position + Vector2(0, -9), Vector2(head.size.x, 3)), Kit.ROT.darkened(0.3))
	var r := Rect2(head.position, Vector2(head.size.x, minf(300.0, size.y - 60 - head.position.y)))
	var art := ModePick.art_for(net.room.map, "zombie")
	ModePick.picture(self, art, r, Kit.cut(r, 16), Color(0.75, 0.78, 0.8), 1.05, 0.72)
	var lines := ["%d웨이브를 버티면 이깁니다" % MatchState.WAVES, "쓰러진 동료는 옆에서 E를 눌러 일으킵니다", "빈자리는 봇이 채웁니다"]
	Kit.panel(self, Rect2(r.position.x, r.end.y - 92, r.size.x - 1, 92), Color(Kit.INK, 0.82), 12)
	for i in lines.size():
		Kit.text(self, lines[i], Vector2(r.position.x + 18, r.end.y - 64 + i * 25), 16, Kit.PAPER, 0, 600)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.INK, 0.90))
	if not net.active() or net.people.is_empty():
		return
	var r := net.room
	Kit.hazard(self, Rect2(60, 38, 60, 8), Kit.ACCENT, 14)
	Kit.text(self, "대기방", Vector2(136, 49), 19, Kit.ACCENT, 0, 800)
	if net.is_host():
		Kit.text(self, net.code, Vector2(58, 122), 52, Kit.PAPER, 0, 800)
		Kit.text(self, "복사했어요" if _copied > 0.0 else "같은 와이파이에 있는 친구에게 이 코드를 알려 주세요", Vector2(60, 148), 15, Kit.GOOD if _copied > 0.0 else Kit.MUTED, 0, 600)
	else:
		Kit.text(self, "%s의 방" % net.person(1).get("name", "친구"), Vector2(58, 118), 46, Kit.PAPER, 0, 800)
		Kit.text(self, "맵과 규칙은 방장이 정해요", Vector2(60, 148), 15, Kit.MUTED, 0, 600)
	var horde: bool = r.mode == "zombie"
	if horde:
		_horde()
	for t in 1 if horde else 2:
		var col: Color = SoldierModel.TEAM_COLORS[t]
		var list := net.people.filter(func(p): return p.team == t)
		var head := _seat(t, 0)
		Kit.text(self, "생존자" if horde else MatchState.TEAM_NAMES[t], head.position + Vector2(0, -20), 22, col.lightened(0.35), 0, 800)
		Kit.text(self, ("공격  " if t == 0 else "수비  ") + "%d / %d" % [list.size(), r.team_size] if r.mode == "bomb" else "%d / %d" % [list.size(), r.team_size], head.position + Vector2(84, -20), 15, Kit.MUTED, 0, 600)
		draw_rect(Rect2(head.position + Vector2(0, -9), Vector2(head.size.x, 3)), col)
		for i in r.team_size:
			var s := _seat(t, i)
			var mid := s.get_center().y
			if i >= list.size():
				Kit.panel(self, s, Color(1, 1, 1, 0.035), 9)
				Kit.text(self, "봇이 채웁니다", Vector2(s.position.x + 18, mid + 5), 14, Color(Kit.MUTED, 0.55), 0, 600, false)
				continue
			var p: Dictionary = list[i]
			var mine: bool = p.seat == net.my_seat
			Kit.panel(self, s, Color(Kit.ACCENT, 0.18) if mine else Color(1, 1, 1, 0.09), 9)
			draw_rect(Rect2(s.position, Vector2(4, s.size.y - 9)), Kit.ACCENT if mine else col)
			var tall := s.size.y > 44
			Kit.text(self, p.name, Vector2(s.position.x + 18, mid + (0 if tall else 6)), 18, Kit.PAPER, 0, 800)
			if tall:
				Kit.text(self, Shop.title(p.title), Vector2(s.position.x + 18, mid + 18), 12, Kit.MUTED, 0, 600)
			var paint := Shop.paint(p.skin)
			Kit.gun(self, p.primary, Vector2(s.position.x + s.size.x * 0.45, mid), 66, Color(paint.get("tan", "f3eee2")).lightened(0.25), 24)
			var tag := "방장" if p.seat == 1 else ("준비 완료" if p.ready else "준비 중")
			var x := s.end.x - (96 if net.is_host() and p.seat != 1 else 14)
			Kit.text(self, tag, Vector2(x, mid + 5), 14, Kit.ACCENT if p.seat == 1 else (Kit.GOOD if p.ready else Kit.MUTED), 2, 700)
	var note := ""
	if r.playing:
		note = "경기가 진행 중이에요. 끝나면 다음 판에 함께할 수 있어요"
	elif net.is_host():
		note = "친구가 들어오길 기다리는 중" if net.people.size() < 2 else ("모두 준비됐어요" if net.can_start() else "모두 준비하면 시작할 수 있어요")
	elif net.me().get("ready", false):
		note = "방장이 시작하길 기다리는 중"
	else:
		note = "준비를 누르면 방장이 시작할 수 있어요"
	Kit.text(self, note + ".".repeat(int(_t * 2.0) % 4 if "기다리는" in note else 0), Vector2(60, size.y - 34), 17, Kit.PAPER, 0, 600)
