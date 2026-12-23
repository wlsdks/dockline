class_name Results
extends Control
## After the match: outcome, own numbers, points earned, and the best soldier of the
## match standing in the scene behind.

signal again
signal leave_pressed

var res := {}  ## from gather()
var in_room := false
var _t := 0.0
var _table := false
var _buttons := HBoxContainer.new()


## Everything the screen needs, copied so the match itself can be thrown away.
static func gather(game: Game, got: Array) -> Dictionary:
	var me := game.human
	var rows := game.combatants.filter(func(c): return not c.beast).map(func(c): return Board.row(c, me))
	var guns := []
	if me:
		for id in me.weapon_kills:
			if WeaponDefs.ALL.has(id):
				guns.append([id, me.weapon_kills[id]])
		guns.sort_custom(func(a, b): return a[1] > b[1])
	return {rows = rows, best = Board.best(rows), scores = game.state.scores.duplicate(), winner = game.state.winner, team = me.team if me else 0,
		mode = game.state.mode, map = game.map_id, secs = game.elapsed, guns = guns, got = got, coins = Shop.coins,
		me = {kills = me.kills, deaths = me.deaths, assists = me.assists, headshots = me.headshots, streak = me.best_streak, damage = me.damage_done,
			hit = 100.0 * me.shots_hit / maxi(1, me.shots_fired)} if me else {}}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Menu.make_theme()
	_buttons.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_buttons.offset_left = 60
	_buttons.offset_top = -86
	_buttons.offset_bottom = -28
	_buttons.add_theme_constant_override("separation", 10)
	add_child(_buttons)
	var main := Menu.button("대기방으로" if in_room else "한 판 더", func(): again.emit(), true)
	main.custom_minimum_size.x = 210
	_buttons.add_child(main)
	var side := Menu.button("점수판", func(): pass)
	side.name = "Table"
	side.custom_minimum_size = Vector2(120, 58)
	side.pressed.connect(func():
		_table = not _table
		side.text = "내 기록" if _table else "점수판")
	_buttons.add_child(side)
	var out := Menu.button("방 나가기" if in_room else "메뉴로", func(): leave_pressed.emit())
	out.custom_minimum_size = Vector2(120, 58)
	_buttons.add_child(out)
	main.grab_focus()


func _process(dt: float) -> void:
	_t += minf(dt, 0.05)
	queue_redraw()


func _k(from: float, secs := 0.4) -> float:
	return 1.0 - pow(1.0 - clampf((_t - from) / secs, 0, 1), 3)


func _draw() -> void:
	var win: bool = res.winner == res.team
	var horde: bool = res.mode == "zombie"
	var tone := Kit.ACCENT if win else (Kit.MUTED if res.winner < 0 else Kit.DANGER)
	var a := _k(0.0, 0.5)
	if _table:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.INK, 0.9))
	else:
		var w := 760.0 * maxf(a, 0.1)
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w + 40, 0), Vector2(w - 40, size.y), Vector2(0, size.y)]), Color(Kit.INK, 0.92))
		draw_colored_polygon(PackedVector2Array([Vector2(w + 40, 0), Vector2(w + 46, 0), Vector2(w - 34, size.y), Vector2(w - 40, size.y)]), tone)
	var x := 60.0 - (1.0 - a) * 80.0
	Kit.hazard(self, Rect2(x, 38, 60, 8), tone, 14)
	Kit.text(self, "%s · %s · %d분 %02d초" % [Arena.MAPS[res.map].title, MatchState.MODES[res.mode].title, int(res.secs) / 60, int(res.secs) % 60], Vector2(x + 76, 49), 16, Kit.MUTED, 0, 600)
	Kit.text(self, "무승부" if res.winner < 0 else (("생존" if win else "전멸") if horde else ("승리" if win else "패배")), Vector2(x - 4, 132), 82, tone, 0, 800)
	var sx := x + 330
	if horde:
		var r := Rect2(sx, 70, 306, 62)
		Kit.panel(self, r, Color(Kit.ROT.darkened(0.55), 0.95), 10)
		Kit.text(self, "버틴 웨이브", r.position + Vector2(16, 38), 16, Kit.PAPER, 0, 700)
		var ten := Kit.text(self, "/ %d" % MatchState.WAVES, r.position + Vector2(290, 45), 20, Kit.MUTED, 2, 700)
		Kit.text(self, str(int(res.scores[0] * _k(0.2, 0.8))), r.position + Vector2(280 - ten, 47), 42, Kit.ROT, 2, 800)
	for t in 0 if horde else 2:
		var col: Color = SoldierModel.TEAM_COLORS[t]
		var r := Rect2(sx + t * 160, 70, 146, 62)
		Kit.panel(self, r, Color(col, 0.85 if t == res.team else 0.4), 10)
		Kit.text(self, MatchState.TEAM_NAMES[t], r.position + Vector2(12, 38), 15, Kit.PAPER, 0, 700)
		Kit.text(self, str(int(res.scores[t] * _k(0.2, 0.8))), r.position + Vector2(134, 47), 40, Kit.PAPER, 2, 800)
	if _table:
		Board.draw(self, res.rows, Vector2((size.x - Board.WIDTH) / 2, 176), true)
		return
	if not res.me.is_empty():
		_mine(x)
	_points(x)
	_hero()


func _mine(x: float) -> void:
	var m: Dictionary = res.me
	var tiles := [["킬", m.kills, "%d"], ["데스", m.deaths, "%d"], ["도움", m.assists, "%d"], ["K/D", Career.ratio(m.kills, m.deaths), "%.2f"], ["명중률", m.hit, "%d%%"], ["헤드샷", m.headshots, "%d"], ["최다 연속", m.streak, "%d"], ["준 피해", m.damage, "%d"]]
	for i in tiles.size():
		var k := _k(0.35 + i * 0.05)
		var r := Rect2(x + (i % 4) * 158, 164 + (i / 4) * 82 + (1.0 - k) * 20, 148, 72)
		Kit.panel(self, r, Color(1, 1, 1, 0.07 * k), 9)
		draw_rect(Rect2(r.position, Vector2(3, 63)), Color(Kit.ACCENT, k * (1.0 if i in [0, 3] else 0.35)))
		Kit.text(self, tiles[i][0], r.position + Vector2(16, 23), 13, Color(Kit.MUTED, k), 0, 600)
		Kit.text(self, tiles[i][2] % (tiles[i][1] * _k(0.4 + i * 0.05, 0.7)), r.position + Vector2(16, 58), 31, Color(Kit.PAPER, k), 0, 800)
	var k := _k(0.8)
	Kit.text(self, "무기별 킬", Vector2(x, 352), 14, Color(Kit.MUTED, k), 0, 700)
	if res.guns.is_empty():
		Kit.text(self, "이번 경기에는 킬이 없어요", Vector2(x, 384), 16, Color(Kit.PAPER, 0.7 * k), 0, 600)
	for i in mini(4, res.guns.size()):
		var g: Array = res.guns[i]
		var r := Rect2(x + i * 158, 364, 148, 54)
		Kit.panel(self, r, Color(1, 1, 1, 0.05 * k), 9)
		Kit.gun(self, g[0], r.position + Vector2(56, 27), 84, Color(Kit.PAPER, k), 34)
		Kit.text(self, str(g[1]), r.position + Vector2(136, 36), 24, Color(Kit.ACCENT, k), 2, 800)


func _points(x: float) -> void:
	if res.got.is_empty():
		return
	var y := 450.0
	Kit.text(self, "받은 포인트", Vector2(x, y), 14, Color(Kit.MUTED, _k(1.0)), 0, 700)
	var sum := 0
	for i in res.got.size():
		var k := _k(1.05 + i * 0.12)
		var p := Vector2(x + (i % 3) * 158, y + 28 + (i / 3) * 28)
		sum += int(res.got[i][1] * k)
		Kit.text(self, res.got[i][0], p, 15, Color(Kit.PAPER, k), 0, 600)
		Kit.text(self, "+%d" % res.got[i][1], p + Vector2(144, 0), 15, Color(Kit.GOOD, k), 2, 800)
	var k := _k(1.0)
	Kit.panel(self, Rect2(x + 482, y - 14, 140, 84), Color(Kit.ACCENT, k), 10)
	Kit.text(self, "+%d P" % sum, Vector2(x + 552, y + 26), 30, Color(Kit.INK, k), 1, 800, false)
	Kit.text(self, "보유 %d P" % res.coins, Vector2(x + 552, y + 52), 14, Color(Kit.INK, k), 1, 700, false)


func _hero() -> void:
	var b: Dictionary = res.best
	var k := _k(0.6)
	var p := Vector2(size.x - 40, size.y - 116 + (1.0 - k) * 30)
	Kit.fade(self, Rect2(p.x - 420, p.y - 44, 460, 124), Color(Kit.INK, 0.88 * k), false)
	var w := Kit.width(b.name, 40, 800)
	Kit.text(self, b.name, p + Vector2(0, 8), 40, Color(Kit.PAPER, k), 2, 800)
	Kit.panel(self, Rect2(p.x - w - 74, p.y - 22, 60, 28), Color(Kit.ACCENT, k), 6)
	Kit.text(self, "MVP", Vector2(p.x - w - 44, p.y - 1), 19, Color(Kit.INK, k), 1, 800, false)
	Kit.text(self, "%s%d킬 %d데스 %d도움" % [b.title + "  ·  " if b.title else "", b.kills, b.deaths, b.assists], p + Vector2(0, 38), 17, Color(Kit.PAPER, k), 2, 600)
