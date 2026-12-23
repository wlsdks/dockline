class_name Hud
extends Control
## HUD drawn directly from simulation state every frame.

var game: Game
var view: PlayerView
var works: WorksView
var feed: Array[Dictionary] = []
var arcs: Array[Dictionary] = []
var banner := ""
var banner_sub := ""
var banner_t := 0.0
var banner_col := Kit.PAPER
var hit_t := 0.0
var hit_kill := false
var hurt_t := 0.0
var kill_t := 0.0
var kill_name := ""
var kill_head := false
var kill_wall := false
var streak := 0
var streak_t := 0.0
var _end := {}  ## how the player died
var _dealt := {}  ## Combatant -> damage the player did to them since both were alive
var show_scores := false
var leave_in := 0.0

var _boss_in := 0.0
var _boss_lag := 100.0
var _vignette: GradientTexture2D
var _hp_lag := 100.0
var _hp_seen := 100.0
var _hp_flash := 0.0
var _ammo_pop := 0.0
var _ammo_seen := 0
var _slots_t := 3.0
var _slot_seen := -1
var _who: Combatant
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color.WHITE)
	g.set_offset(0, 0.55)
	_vignette = GradientTexture2D.new()
	_vignette.gradient = g
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.5)
	_vignette.fill_to = Vector2(1.0, 1.0)
	_vignette.width = 256
	_vignette.height = 256


func say(title: String, sub := "", secs := 2.6, col := Kit.PAPER) -> void:
	banner = title
	banner_sub = sub
	banner_t = secs
	banner_col = col


func add_kill(v: Combatant, a: Combatant, weapon: String, zone: String) -> void:
	if not v.beast:  # the infected fall by the dozen; only survivors are news
		feed.append({a = a, v = v, w = weapon, head = zone == "head", wall = v.hurt_through_wall and weapon in WeaponDefs.ALL, t = 5.5})
	if feed.size() > 6:
		feed.pop_front()
	if v == game.human:
		_end = {w = weapon, head = zone == "head", wall = v.hurt_through_wall and weapon in WeaponDefs.ALL, hp = ceili(a.hp) if a else 0, alive = a != null and a.alive,
			dist = v.global_position.distance_to(a.global_position) if a else 0.0, dealt = roundi(_dealt.get(a, 0.0)) if a else 0}
	if a and a == game.human and v != a:
		_dealt.erase(v)
		streak = streak + 1 if streak_t > 0.0 else 1
		streak_t = 4.0
		kill_t = 2.0
		kill_name = v.display_name
		kill_head = zone == "head"
		kill_wall = v.hurt_through_wall and weapon in WeaponDefs.ALL


## The colour of a side, readable on dark panels.
func _tone(c: Combatant) -> Color:
	return Kit.ROT if c.beast else SoldierModel.TEAM_COLORS[c.team].lightened(0.35)


func add_hurt(from: Vector3) -> void:
	hurt_t = 0.4
	arcs.append({pos = from, t = 1.4})


func add_hit(kill: bool) -> void:
	hit_kill = kill or (hit_kill and hit_t > 0.0)
	hit_t = 0.32 if kill else 0.18


func _process(dt: float) -> void:
	_t += dt
	banner_t -= dt
	hit_t -= dt
	hurt_t -= dt
	streak_t -= dt
	kill_t -= dt
	for f in feed:
		f.t -= dt
	feed = feed.filter(func(f): return f.t > 0.0)
	for a in arcs:
		a.t -= dt
	arcs = arcs.filter(func(a): return a.t > 0.0)
	show_scores = Input.is_action_pressed("score") or (game and game.state.phase == MatchState.Phase.OVER)
	if view and view.target:
		_track(view.target, dt)
		_hp_lag = move_toward(_hp_lag, view.target.hp, dt * 60.0) if _hp_lag > view.target.hp else view.target.hp
	queue_redraw()


## Notices changes worth animating: damage, shots, weapon switches.
func _track(c: Combatant, dt: float) -> void:
	_hp_flash = maxf(0.0, _hp_flash - dt * 2.5)
	_ammo_pop = maxf(0.0, _ammo_pop - dt * 9.0)
	_slots_t -= dt
	if c.weapons.is_empty():
		return
	if c == _who:
		if c.hp < _hp_seen:
			_hp_flash = 1.0
		if c.weapon().ammo < _ammo_seen:
			_ammo_pop = 1.0
	else:
		_hp_lag = c.hp
	if c != _who or c.current != _slot_seen:
		_slots_t = 2.6
	_who = c
	_hp_seen = c.hp
	_ammo_seen = c.weapon().ammo
	_slot_seen = c.current


func _draw() -> void:
	if game == null or view == null or view.target == null or view.target.weapons.is_empty():
		return
	var c := view.target
	var mid := size / 2
	var red := maxf(hurt_t * 1.6, 0.0)
	if c.alive and c.hp <= 35.0:
		red = maxf(red, 0.35 + 0.15 * sin(_t * 5.0))
	if red > 0.0:
		draw_texture_rect(_vignette, Rect2(Vector2.ZERO, size), false, Color(0.85, 0.06, 0.02, minf(red, 0.75)))
	if show_scores:
		_scores()
		return
	if c.scoped:
		_scope(mid)
	elif c.alive:
		_crosshair(c, mid)
	_hit_marker(mid)
	for a in arcs:
		var d: Vector3 = a.pos - view.cam.global_position
		var ang := -PI / 2 - (atan2(-d.x, -d.z) - view.cam.rotation.y)
		var col := Color(Kit.DANGER, minf(1.0, a.t))
		draw_arc(mid, 130, ang - 0.3, ang + 0.3, 18, col, 5.0, true)
		var dir := Vector2.from_angle(ang)
		var n := dir.orthogonal() * 9
		draw_colored_polygon(PackedVector2Array([mid + dir * 150, mid + dir * 136 + n, mid + dir * 136 - n]), col)
	if c.alive:
		_prompt(c, mid)
	_radar()
	_topbar()
	_feed()
	_status(c)
	_objective(c, mid)
	_messages(mid)


func _hit_marker(mid: Vector2) -> void:
	if hit_t <= 0.0:
		return
	var col := Kit.DANGER if hit_kill else Color.WHITE
	var grow := 1.0 + hit_t * (3.0 if hit_kill else 1.8)
	for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		draw_line(mid + d * 7 * grow, mid + d * 14 * grow, Color(0, 0, 0, 0.6), 4.5, true)
		draw_line(mid + d * 7 * grow, mid + d * 14 * grow, col, 2.5, true)


func crosshair_gap() -> float:
	var c := view.target
	return 4.0 + tan(deg_to_rad(c.current_spread())) / tan(deg_to_rad(view.cam.fov / 2)) * size.y / 2


func _crosshair(c: Combatant, mid: Vector2) -> void:
	var w := c.weapon()
	var col := Color(Settings.cross_color)
	if w.id == "sniper" or w.def.kind != "gun":
		cross(self, "cross_dot", mid, 0.0, col)
		return
	cross(self, Shop.worn.cross, mid, crosshair_gap(), col)


## gap = how far the bullets can stray, in pixels. Every style shows it.
static func cross(ci: CanvasItem, style: String, mid: Vector2, gap: float, col: Color) -> void:
	var dark := Color(0, 0, 0, 0.7)
	ci.draw_circle(mid, 2.6, dark)
	ci.draw_circle(mid, 1.6, col)
	var lines := []
	match style:
		"cross_dot":
			if gap > 0.0:
				ci.draw_arc(mid, gap + 4.0, 0, TAU, 40, Color(col, 0.22), 1.2, true)
		"cross_ring":
			ci.draw_arc(mid, gap + 5.0, 0, TAU, 48, dark, 4.0, true)
			ci.draw_arc(mid, gap + 5.0, 0, TAU, 48, col, 2.0, true)
		"cross_corner":
			for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				var p: Vector2 = mid + s * (gap * 0.75 + 5.0)
				lines.append([p, p - Vector2(s.x * 6, 0)])
				lines.append([p, p - Vector2(0, s.y * 6)])
		"cross_wing":
			for s in [-1.0, 1.0]:
				lines.append([mid + Vector2(s * gap, 0), mid + Vector2(s * (gap + 7), 5)])
				lines.append([mid + Vector2(s * (gap + 7), 5), mid + Vector2(s * (gap + 14), 2)])
		_:
			for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN] + ([] if style == "cross_tee" else [Vector2.UP]):
				lines.append([mid + d * gap, mid + d * (gap + 10)])
	for l in lines:
		var d: Vector2 = (l[1] - l[0]).normalized()
		ci.draw_line(l[0] - d, l[1] + d, dark, 4.5)
	for l in lines:
		ci.draw_line(l[0], l[1], col, 2.5)


func _scope(mid: Vector2) -> void:
	var r := size.y * 0.45
	var far := size.length()
	draw_arc(mid, r + far / 2, 0, TAU, 128, Color.BLACK, far)
	draw_arc(mid, r - 2, 0, TAU, 128, Color(0.01, 0.01, 0.01, 0.85), 10.0, true)
	draw_arc(mid, r - 9, 0, TAU, 128, Color(0.3, 0.5, 0.6, 0.35), 2.0, true)
	var ink := Color(0, 0, 0, 0.92)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN]:
		draw_line(mid + d * r, mid + d * r * 0.3, ink, 5.0)
		draw_line(mid + d * r * 0.3, mid + d * 8, ink, 1.5)
	draw_line(mid + Vector2.UP * r, mid + Vector2.UP * 8, ink, 1.5)
	for i in range(1, 5):
		draw_line(mid + Vector2(-6, i * 22), mid + Vector2(6, i * 22), ink, 1.5)
	draw_circle(mid, 2.4, Kit.DANGER)


func _radar() -> void:
	var s := 3.2
	var ext := Arena.HALF * 2 * s
	var o := Vector2(30, 34)
	Kit.panel(self, Rect2(o - Vector2(10, 14), ext + Vector2(20, 24)), Kit.PANEL, 14)
	Kit.hazard(self, Rect2(o.x - 4, o.y - 11, 44, 5))
	for b in game.arena.solids:
		var r: Rect2 = (b.rect as Rect2).intersection(Rect2(-Arena.HALF, Arena.HALF * 2))
		draw_rect(Rect2(o + (r.position + Arena.HALF) * s, r.size * s), Color(0.62, 0.72, 0.78, 0.6 if b.y1 > 1.5 else 0.28))
	if game.state.mode == "bomb":
		for id in game.arena.sites:
			var p := o + _flat(game.arena.sites[id]) * s
			draw_rect(Rect2(p - Vector2(8, 8), Vector2(16, 16)), Kit.ACCENT)
			Kit.text(self, id, p + Vector2(0, 5), 14, Kit.INK, 1, 800, false)
		if game.state.bomb_planted and fmod(game.elapsed, 0.6) < 0.35:
			draw_circle(o + _flat(game.state.bomb_pos) * s, 5.5, Kit.DANGER)
	var me := view.target
	for c in game.combatants:
		if not c.alive or c == me:
			continue
		var p := o + _flat(c.global_position) * s
		if c.team == me.team:
			draw_circle(p, 4.4, Kit.INK)
			draw_circle(p, 3.2, SoldierModel.TEAM_COLORS[c.team].lightened(0.2))
		elif c.beast:  # heard close by, or the last few of the wave
			if game.state.scores[1] <= 3 or c.global_position.distance_to(me.global_position) < 15.0:
				draw_circle(p, 4.0, Kit.ROT)
			if c.primary == "z_boss":
				draw_circle(p, 8.0, Color(Kit.DANGER, 0.35 + 0.2 * sin(_t * 6.0)))
				draw_circle(p, 5.5, Kit.DANGER)
		elif c.weapons.size() and c.weapon().def.kind == "gun" and c.weapon().since_shot < 0.8:
			draw_circle(p, 4.0, Kit.DANGER)
	if me.alive:
		var p := o + _flat(me.global_position) * s
		var f := Vector2(-sin(view.cam.rotation.y), -cos(view.cam.rotation.y))
		var half := deg_to_rad(view.cam.fov * 0.72)
		draw_colored_polygon(PackedVector2Array([p, p + f.rotated(-half) * 26, p + f * 31, p + f.rotated(half) * 26]), Color(1, 1, 1, 0.14))
		var n := f.orthogonal()
		draw_colored_polygon(PackedVector2Array([p + f * 9, p - f * 5 + n * 6, p - f * 5 - n * 6]), Kit.PAPER)


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) + Arena.HALF


func _topbar() -> void:
	var st := game.state
	if st.mode == "zombie":
		_wavebar()
		_bossbar()
		return
	var x := size.x / 2
	draw_colored_polygon(PackedVector2Array([Vector2(x - 66, 14), Vector2(x + 66, 14), Vector2(x + 52, 66), Vector2(x - 52, 66)]), Kit.PANEL)
	var alive := game.alive_counts()
	var each := game.combatants.size() / 2
	for t in 2:
		var d := -1.0 if t == 0 else 1.0
		var col: Color = SoldierModel.TEAM_COLORS[t]
		draw_colored_polygon(PackedVector2Array([Vector2(x + d * 70, 14), Vector2(x + d * 176, 14), Vector2(x + d * 162, 54), Vector2(x + d * 59, 54)]), Color(col.darkened(0.25), 0.92))
		Kit.text(self, str(st.scores[t]), Vector2(x + d * 116, 46), 34, Kit.PAPER, 1, 800)
		for i in each:
			var pc := col.lightened(0.25) if i < alive[t] else Color(0, 0, 0, 0.45)
			var px := x + d * (64 + i * 13)
			draw_rect(Rect2(px - (10 if d < 0 else 0), 59, 10, 5), pc)
	var secs := ceili(st.clock)
	var time := "%d:%02d" % [secs / 60, secs % 60]
	var tc := Kit.DANGER if secs <= 10 and st.is_live() else Kit.PAPER
	if st.bomb_planted and st.is_live():
		time = "폭탄"
		tc = Kit.DANGER if fmod(_t, 0.7) < 0.4 else Kit.PAPER
	Kit.text(self, time, Vector2(x, 43), 27, tc, 1, 800)
	var goal := "%d킬 선취" % st.kill_target if st.mode == "tdm" else "%d라운드" % st.round_no
	Kit.text(self, goal, Vector2(x, 60), 12, Kit.MUTED, 1, 600)


## Zombie mode: who is still standing, the wave, and how many are left in it.
func _wavebar() -> void:
	var st := game.state
	var x := size.x / 2
	var rest := st.phase == MatchState.Phase.ROUND_END
	draw_colored_polygon(PackedVector2Array([Vector2(x - 66, 14), Vector2(x + 66, 14), Vector2(x + 52, 66), Vector2(x - 52, 66)]), Kit.PANEL)
	var alive: int = game.alive_counts()[0]
	for t in 2:
		var d := -1.0 if t == 0 else 1.0
		var col: Color = SoldierModel.TEAM_COLORS[0].darkened(0.25) if t == 0 else Kit.ROT.darkened(0.6)
		draw_colored_polygon(PackedVector2Array([Vector2(x + d * 70, 14), Vector2(x + d * 216, 14), Vector2(x + d * 202, 54), Vector2(x + d * 59, 54)]), Color(col, 0.92))
		Kit.text(self, "생존자" if t == 0 else "남은 감염자", Vector2(x + d * (202 if t == 0 else 82), 39), 13, Kit.PAPER, 0, 700)
		var n := str(alive) if t == 0 else str(st.scores[1])
		Kit.text(self, n, Vector2(x + d * (80 if t == 0 else 200), 46), 32, Kit.PAPER if t == 0 else Kit.ROT, 2, 800)
	for i in st.squad:
		draw_rect(Rect2(x - 74 - i * 13, 59, 10, 5), SoldierModel.TEAM_COLORS[0].lightened(0.25) if i < alive else Color(0, 0, 0, 0.45))
	for i in MatchState.WAVES:
		var on: bool = i < st.scores[0]
		draw_rect(Rect2(x + 64 + i * 12, 59, 9, 5), Kit.ROT if on else (Kit.PAPER if i == st.round_no - 1 and fmod(_t, 1.0) < 0.6 else Color(0, 0, 0, 0.45)))
	if rest:
		Kit.text(self, str(ceili(st.clock)), Vector2(x, 43), 29, Kit.GOOD, 1, 800)
		Kit.text(self, "다음 웨이브", Vector2(x, 60), 12, Kit.MUTED, 1, 600)
	else:
		Kit.text(self, str(st.round_no), Vector2(x, 43), 29, Kit.PAPER, 1, 800)
		Kit.text(self, "웨이브", Vector2(x, 60), 12, Kit.MUTED, 1, 600)


## Zombie mode: health of the crusher, and one line on what to do about its next attack.
func _bossbar() -> void:
	var b := game.boss()
	_boss_in = move_toward(_boss_in, 1.0 if b else 0.0, get_process_delta_time() * 2.5)
	if b == null:
		_boss_lag = 100.0
		return
	_boss_lag = maxf(b.hp, _boss_lag - get_process_delta_time() * 14.0)
	var w := 520.0 * smoothstep(0.0, 1.0, _boss_in)
	var o := Vector2(size.x / 2 - w / 2, 98)
	var dazed := b.stunt == Combatant.Stunt.STUN
	Kit.panel(self, Rect2(o - Vector2(12, 20), Vector2(w + 24, 44)), Color(Kit.INK, 0.86), 9)
	if _boss_in < 0.9:
		return
	Kit.text(self, b.display_name, o + Vector2(0, -2), 17, Kit.PAPER, 0, 800)
	if dazed:
		Kit.text(self, "기절 · 피해 2배", Vector2(o.x + w, o.y - 2), 15, Kit.ACCENT, 2, 800)
	elif b.hp <= 50.0:
		Kit.text(self, "분노", Vector2(o.x + w, o.y - 2), 15, Kit.DANGER, 2, 800)
	var bar := Rect2(o + Vector2(0, 6), Vector2(w, 12))
	draw_rect(bar, Color(1, 1, 1, 0.12))
	draw_rect(Rect2(bar.position, Vector2(w * _boss_lag / 100.0, 12)), Color(Kit.PAPER, 0.75))
	var col := Kit.DANGER
	if dazed:
		col = Kit.ACCENT.lerp(Kit.PAPER, 0.5 + 0.5 * sin(_t * 18.0))
	draw_rect(Rect2(bar.position, Vector2(w * b.hp / 100.0, 12)), col)
	for i in range(1, 10):
		draw_rect(Rect2(bar.position + Vector2(w * i / 10.0 - 1, 0), Vector2(2, 12)), Color(Kit.INK, 0.8 if i != 5 else 1.0))
	draw_rect(Rect2(bar.position + Vector2(w / 2 - 2, -3), Vector2(4, 18)), Kit.PAPER)
	_warn(b)


func _warn(b: Combatant) -> void:
	var me := view.target
	if not me.alive:
		return
	var to := me.global_position - b.global_position
	var say := ""
	if b.stunt == Combatant.Stunt.SLAM and b.stunt_t < BossMoves.SLAM_AT + 0.3 and to.length() < Game.RING_REACH + 2.0:
		say = "충격파 · 점프로 넘으세요"
	elif b.stunt == Combatant.Stunt.WIND or b.stunt == Combatant.Stunt.RUSH:
		var fwd := Combatant.dir_from(b.yaw, 0.0)
		if to.dot(fwd) > -0.5 and to.dot(fwd) < 16.0 and absf(to.dot(fwd.cross(Vector3.UP))) < 1.8:
			say = "돌진 · 옆으로 비키세요"
	if say == "":
		return
	var w := Kit.width(say, 22, 800) + 56
	var p := Vector2(size.x / 2, size.y / 2 - 128)
	Kit.panel(self, Rect2(p.x - w / 2, p.y - 27, w, 40), Kit.DANGER if fmod(_t, 0.24) < 0.15 else Kit.DANGER.darkened(0.25), 10)
	Kit.text(self, say, p, 22, Kit.PAPER, 1, 800, false)


func _feed() -> void:
	var y := 20.0
	for f in feed:
		var a := minf(1.0, f.t)
		var mine: bool = f.a == game.human or f.v == game.human
		var vn: String = f.v.display_name
		var an: String = f.a.display_name if f.a and f.a != f.v else ""
		var wv := Kit.width(vn, 16)
		var wa := Kit.width(an, 16)
		var icon := 54.0 + (24.0 if f.head else 0.0) + (20.0 if f.wall else 0.0)
		var w := wv + wa + icon + 44
		var x := size.x - 20 - w
		Kit.panel(self, Rect2(x, y, w, 28), Color(Kit.INK, 0.8 * a), 7)
		if mine:
			draw_rect(Rect2(x, y, 3, 21), Color(Kit.ACCENT, a))
		x += 12
		if an != "":
			Kit.text(self, an, Vector2(x, y + 20), 16, Color(_tone(f.a), a))
		x += wa + 10
		if f.w == "bomb":
			Kit.text(self, "폭발", Vector2(x + 27, y + 20), 14, Color(Kit.DANGER, a), 1)
		elif a > 0.3:
			Kit.gun(self, f.w, Vector2(x + 27, y + 14), 50, Kit.PAPER, 18)
		if f.head:
			var p := Vector2(x + 68, y + 14)
			draw_arc(p, 6.5, 0, TAU, 20, Color(Kit.DANGER, a), 2.0, true)
			draw_circle(p, 2.5, Color(Kit.DANGER, a))
		if f.wall:
			var p := Vector2(x + icon - 8, y + 14)
			draw_rect(Rect2(p.x - 2, p.y - 9, 5, 18), Color(Kit.MUTED, a))
			draw_line(p - Vector2(9, 0), p + Vector2(9, 0), Color(Kit.ACCENT, a), 2.0)
			draw_colored_polygon(PackedVector2Array([p + Vector2(12, 0), p + Vector2(6, -4), p + Vector2(6, 4)]), Color(Kit.ACCENT, a))
		x += icon + 10
		Kit.text(self, vn, Vector2(x, y + 20), 16, Color(_tone(f.v), a))
		y += 32


func _status(c: Combatant) -> void:
	var y := size.y - 22
	if not c.alive:
		_tally(Vector2(30, y - 4))
		_dead_note(c)
		return
	if game.human and c != game.human:
		Kit.text(self, "관전 중  %s" % c.display_name, Vector2(size.x / 2, size.y - 60), 20, Kit.PAPER, 1)
	if works:
		_stock(c, y)
	_health(c, y)
	_ammo(c, y)
	_slots(c, y)


## Parts the squad has left, and while building what it costs and how it works.
func _stock(c: Combatant, y: float) -> void:
	var r := Rect2(14, y - 150, 172, 34)
	Kit.panel(self, r, Color(Kit.INK, 0.8), 8)
	_crate(Vector2(34, y - 133), 9.0, Kit.ACCENT if game.parts > 0 else Kit.MUTED)
	var x := 52.0 + Kit.text(self, "자재", Vector2(52, y - 127), 14, Kit.MUTED, 0, 600) + 7
	Kit.text(self, str(game.parts), Vector2(x, y - 126), 20, Kit.PAPER if game.parts > 0 else Kit.DANGER, 0, 800)
	Kit.panel(self, Rect2(r.end.x - 34, r.position.y + 6, 26, 22), Kit.ACCENT, 5)
	Kit.text(self, "B", Vector2(r.end.x - 21, y - 128), 14, Kit.INK, 1, 800, false)
	if c != game.human or c.building == 0 or works.spot.is_empty():
		return
	var mid := size / 2
	var o := Vector2(mid.x, size.y - 116)
	for i in range(1, Build.KINDS.size()):
		var def: Dictionary = Build.DEFS[Build.KINDS[i]]
		var on: bool = i == c.building
		var b := Rect2(o.x - 204 + (i - 1) * 208, o.y, 200, 54)
		Kit.panel(self, b, Color(Kit.ACCENT, 0.96) if on else Color(Kit.INK, 0.8), 10)
		Kit.text(self, def.name, b.position + Vector2(16, 24), 18, Kit.INK if on else Kit.PAPER, 0, 800, not on)
		Kit.text(self, "자재 %d" % def.cost, b.position + Vector2(16, 44), 14, Color(Kit.INK, 0.75) if on else (Kit.MUTED if game.parts >= def.cost else Kit.DANGER), 0, 700, not on)
		for k in def.cost:
			_crate(Vector2(b.end.x - 22 - k * 22, b.position.y + 27), 8.0, Kit.INK if on else Kit.MUTED)
	var why: String = works.spot.why
	var line := why if why != "" else "왼쪽 클릭 설치  ·  B 바꾸기  ·  오른쪽 클릭 그만두기"
	var lw := Kit.width(line, 16) + 32
	Kit.panel(self, Rect2(o.x - lw / 2, o.y - 36, lw, 30), Color(Kit.INK, 0.85), 7)
	Kit.text(self, line, Vector2(o.x, o.y - 14), 16, Kit.PAPER if why == "" else Kit.DANGER, 1, 700)


func _crate(p: Vector2, r: float, col: Color) -> void:
	draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), col, false, 2.0)
	draw_line(p + Vector2(-r, r), p + Vector2(r, -r), col, 2.0, true)


## How much the nearby builds can still take, and what a turret has left to fire.
func _builds() -> void:
	for b in game.builds:
		var at := b.global_position + Vector3.UP * (1.05 if b.kind == "wall" else 1.4)
		var far := view.cam.global_position.distance_to(at)
		if far > 11.0 or view.cam.is_position_behind(at) or (b.hp >= b.def.hp and b.kind == "wall"):
			continue
		var a := clampf((11.0 - far) / 3.0, 0.0, 1.0)
		var p := view.cam.unproject_position(at)
		var k := clampf(b.hp / float(b.def.hp), 0.0, 1.0)
		draw_rect(Rect2(p - Vector2(34, 3), Vector2(68, 6)), Color(0, 0, 0, 0.6 * a))
		draw_rect(Rect2(p - Vector2(33, 2), Vector2(66 * k, 4)), Color(hp_color(k * 100.0), a))
		if b.kind == "turret":
			Kit.text(self, str(b.ammo) if b.ammo > 0 else "탄약 없음", p - Vector2(0, 9), 13, Color(Kit.PAPER if b.ammo > 20 else Kit.DANGER, a), 1, 700)


func _tally(p: Vector2) -> void:
	if game.human == null:
		return
	var h := game.human
	var x := p.x
	Kit.fade(self, Rect2(0, p.y - 24, 400, 36), Color(Kit.INK, 0.8))
	for e in [["킬", str(h.kills)], ["데스", str(h.deaths)], ["도움", str(h.assists)], ["K/D", "%.2f" % Career.ratio(h.kills, h.deaths)]]:
		x += Kit.text(self, e[0], Vector2(x, p.y - 1), 12, Kit.MUTED, 0, 600) + 5
		x += Kit.text(self, e[1], Vector2(x, p.y), 17, Kit.ACCENT if e[0] == "K/D" else Kit.PAPER, 0, 800) + 15


static func hp_color(hp: float) -> Color:
	if hp > 60.0:
		return Kit.ACCENT.lerp(Color("6fe3a0"), clampf((hp - 60.0) / 25.0, 0, 1))
	return Kit.DANGER.lerp(Kit.ACCENT, clampf((hp - 25.0) / 35.0, 0, 1))


func _health(c: Combatant, y: float) -> void:
	var low := c.hp <= 35.0
	var team: Color = SoldierModel.TEAM_COLORS[c.team]
	var col := hp_color(c.hp)
	var safe := c.protect_left > 0.0
	if safe:
		col = Color("7fd0ff")
	Kit.fade(self, Rect2(0, y - 104, 470, 112), Color(Kit.INK, 0.86))
	if _hp_flash > 0.0:
		Kit.fade(self, Rect2(0, y - 104, 470, 112), Color(Kit.DANGER, 0.5 * _hp_flash))
	draw_rect(Rect2(0, y - 104, 5, 112), team)
	var jolt := Vector2(sin(_t * 70.0), cos(_t * 57.0)) * 4.0 * _hp_flash
	# cross badge, beating when low
	var beat := 1.0 + (0.16 * pow(maxf(0.0, sin(_t * 7.5)), 6.0) if low else 0.0)
	var o := Vector2(43, y - 66) + jolt
	draw_colored_polygon(Kit.cut(Rect2(o - Vector2(19, 19) * beat, Vector2(38, 38) * beat), 9), col)
	draw_rect(Rect2(o - Vector2(4, 12) * beat, Vector2(8, 24) * beat), Kit.INK)
	draw_rect(Rect2(o - Vector2(12, 4) * beat, Vector2(24, 8) * beat), Kit.INK)
	var w := Kit.text(self, str(ceili(c.hp)), Vector2(76, y - 47) + jolt, 54, Kit.DANGER if low else Kit.PAPER, 0, 800)
	Kit.text(self, "/ 100", Vector2(84 + w, y - 48) + jolt, 17, Kit.MUTED, 0, 600)
	Kit.figure(self, Vector2(268, y - 48), "jump" if not c.grounded() else ("crouch" if c.crouch_amount > 0.5 else "stand"), Kit.PAPER)
	if safe:
		Kit.text(self, "부활 보호", Vector2(290, y - 52), 13, col, 0, 700)
	elif low:
		_pulse_line(Rect2(290, y - 78, 74, 30))
	# slanted bar: ghost shows what was just lost
	for i in 10:
		var p := Vector2(26 + i * 28, y - 34) + jolt * 0.5
		Kit.slab(Rect2(p, Vector2(25, 13)), Color(1, 1, 1, 0.13))
		Kit.slab(Rect2(p, Vector2(25 * clampf((_hp_lag - i * 10) / 10.0, 0, 1), 13)), Color(1.0, 0.93, 0.88, 0.9))
		Kit.slab(Rect2(p, Vector2(25 * clampf((c.hp - i * 10) / 10.0, 0, 1), 13)), col)
	Kit.flush(self)
	_tally(Vector2(28, y))


## Heart monitor trace that sweeps across the box.
func _pulse_line(r: Rect2) -> void:
	var head := fmod(_t * 0.9, 1.0)
	var prev := Vector2.ZERO
	for i in 41:
		var u := i / 40.0
		var k := fmod(u * 2.0, 1.0)
		var v := 0.0
		if k > 0.40 and k < 0.62:
			v = sin((k - 0.40) / 0.22 * TAU) * (1.0 if k < 0.51 else 0.55)
		var p := Vector2(r.position.x + u * r.size.x, r.get_center().y - v * r.size.y * 0.5)
		if i > 0:
			var age := fposmod(head - u, 1.0)
			draw_line(prev, p, Color(Kit.DANGER, 1.0 - age * 0.9), 2.2, true)
		prev = p


func _ammo(c: Combatant, y: float) -> void:
	var w := c.weapon()
	var rx := size.x
	Kit.fade(self, Rect2(rx - 470, y - 104, 470, 112), Color(Kit.INK, 0.86), false)
	draw_rect(Rect2(rx - 5, y - 104, 5, 112), Kit.ACCENT)
	var reloading := w.reload_left > 0.0 and not w.def.has("shells")
	var low: bool = w.def.kind == "gun" and w.ammo <= w.def.mag * 0.25
	Kit.text(self, w.def.name, Vector2(rx - 24, y), 14, Kit.MUTED, 2, 600)
	Kit.gun(self, w.id, Vector2(rx - 262 + _ammo_pop * 3.0, y - 66), 158, Color("5f6c75") if reloading else Kit.PAPER, 50)
	if w.def.kind == "gun":
		var rw := Kit.text(self, str(w.reserve), Vector2(rx - 24, y - 48), 22, Kit.MUTED if w.reserve > 0 else Kit.DANGER, 2, 700)
		draw_line(Vector2(rx - 34 - rw, y - 46), Vector2(rx - 27 - rw, y - 68), Color(Kit.MUTED, 0.7), 2.0, true)
		Kit.text(self, str(w.ammo), Vector2(rx - 42 - rw, y - 47), int(54 + 5 * _ammo_pop), Kit.DANGER if low else Kit.PAPER, 2, 800)
		# one cartridge per round
		var n: int = w.def.mag
		var bw := minf(12.0, 280.0 / n)
		var fill := w.ammo
		if reloading:
			fill = int(n * (1.0 - w.reload_left / float(w.def.reload)))
		for i in n:
			var p := Vector2(rx - 24 - (n - i) * bw, y - 36)
			var on := i < fill
			var cc := Color(1, 1, 1, 0.14)
			if on:
				cc = Kit.MUTED if reloading else (Kit.DANGER if low else Color("f0c469"))
			var t := maxf(2.0, bw - 2.5)
			Kit.queue([p + Vector2(t * 0.5, 0), p + Vector2(t, 5), p + Vector2(t, 16), p + Vector2(0, 16), p + Vector2(0, 5)], cc.lightened(0.2) if on else cc, cc, 1)
		Kit.flush(self)
		if is_dry(w):
			draw_rect(Rect2(rx - 304, y - 17, 280, 2), Color(Kit.DANGER, 0.5 + 0.5 * sin(_t * 9.0)))
	elif w.def.kind == "grenade":
		Kit.text(self, "x%d" % w.ammo, Vector2(rx - 24, y - 47), 50, Kit.PAPER, 2, 800)


static func is_dry(w: WeaponState) -> bool:
	return w.ammo == 0 and w.reload_left <= 0.0


## Weapon strip: opens on a switch, then shrinks to slim tabs.
func _slots(c: Combatant, y: float) -> void:
	var open := clampf(_slots_t * 4.0, 0, 1)
	var yy := y - 114.0
	for i in range(c.weapons.size() - 1, -1, -1):
		var ws := c.weapons[i]
		var on := i == c.current
		var has := ws.id != "grenade" or ws.ammo > 0
		var h := lerpf(16.0, 34.0, open)
		var w := lerpf(34.0, 132.0 if on else 112.0, open)
		yy -= h + 4.0
		var r := Rect2(size.x - w, yy, w, h)
		Kit.panel(self, r, Color(Kit.ACCENT, 0.95) if on else Color(Kit.INK, 0.35 + 0.4 * open), 7 * open + 2)
		Kit.text(self, str(i + 1), Vector2(size.x - 13, yy + h / 2 + 5), 13, Kit.INK if on else (Kit.PAPER if has else Color(Kit.MUTED, 0.4)), 1, 800, false)
		if open > 0.05:
			Kit.gun(self, ws.id, Vector2(size.x - w / 2 - 10, yy + h / 2), 74, Color(Kit.INK if on else (Kit.PAPER if has else Color("3a454c")), open), h - 10)


## What the player needs to know without looking away from the crosshair.
func _prompt(c: Combatant, mid: Vector2) -> void:
	var w := c.weapon()
	if w.def.kind != "gun":
		return
	if w.reload_left > 0.0 and not w.def.has("shells"):
		var p := 1.0 - w.reload_left / float(w.def.reload)
		draw_arc(mid, 34, 0, TAU, 48, Color(0, 0, 0, 0.45), 6.0, true)
		draw_arc(mid, 34, -PI / 2, -PI / 2 + TAU * p, 48, Kit.ACCENT, 4.0, true)
		Kit.text(self, "%.1f" % w.reload_left, Vector2(mid.x, mid.y + 60), 16, Kit.PAPER, 1, 700)
	elif w.ammo <= w.def.mag * 0.25 and not c.busy:
		var a := 0.65 + 0.35 * sin(_t * 8.0)
		var s := "탄약 없음" if w.ammo + w.reserve == 0 else ("마지막 탄창" if w.reserve == 0 else "R 재장전")
		Kit.text(self, s, Vector2(mid.x, mid.y + 60), 17, Color(Kit.DANGER if w.ammo == 0 else Kit.ACCENT, a), 1, 800)


## A fresh life starts with a clean slate on both sides.
func forget(c: Combatant) -> void:
	_dealt.erase(c)
	if c == game.human:
		_end = {}


func note_hit(v: Combatant, amount: float) -> void:
	_dealt[v] = _dealt.get(v, 0.0) + amount


func _dead_note(c: Combatant) -> void:
	var k := c.last_attacker
	var told := k and k != c and c == game.human and not _end.is_empty()
	var r := Rect2(size.x / 2 - 250, size.y * 0.66, 500, 124 if told else 86)
	Kit.panel(self, r, Color(Kit.INK, 0.88), 14)
	var y := r.position.y + 34
	if told:
		var col := _tone(k)
		draw_rect(Rect2(r.position, Vector2(4, r.size.y - 14)), col)
		Kit.text(self, k.display_name, Vector2(r.position.x + 24, y + 2), 26, col, 0, 800)
		Kit.text(self, "에게 당했습니다", Vector2(r.position.x + 30 + Kit.width(k.display_name, 26, 800), y), 15, Kit.MUTED, 0, 600)
		if _end.w != "bomb":
			Kit.gun(self, _end.w, Vector2(r.end.x - 82, y - 4), 116, Kit.PAPER, 40)
		var how := "%s · %dm" % [WeaponDefs.get_def(_end.w).name if WeaponDefs.known(_end.w) else "폭발", roundi(_end.dist)]
		if _end.head:
			how += " · 헤드샷"
		if _end.wall:
			how += " · 관통"
		Kit.text(self, how, Vector2(r.position.x + 24, y + 30), 15, Kit.PAPER, 0, 600)
		var hp := "상대도 쓰러졌습니다" if not _end.alive else "상대 남은 체력 %d" % _end.hp
		var w := Kit.text(self, hp, Vector2(r.position.x + 24, y + 54), 15, Kit.GOOD if not _end.alive or _end.hp <= 30 else Kit.MUTED, 0, 700)
		if _end.dealt > 0:
			Kit.text(self, "내가 준 피해 %d" % mini(_end.dealt, 100), Vector2(r.position.x + 44 + w, y + 54), 15, Kit.ACCENT, 0, 700)
		y += 50
	elif k and k != c:
		Kit.text(self, "%s에게 당했습니다" % k.display_name, Vector2(size.x / 2, y), 21, _tone(k), 1)
	else:
		Kit.text(self, "전사했습니다", Vector2(size.x / 2, y), 21, Kit.PAPER, 1)
	var s := "부활까지 %d초" % maxi(1, ceili(c.respawn_left)) if game.state.mode == "tdm" else ("동료가 일으켜 주길 기다리는 중" if game.state.mode == "zombie" else "다음 라운드에 복귀합니다")
	if told:
		Kit.text(self, s, Vector2(r.end.x - 24, y + 4), 15, Kit.PAPER, 2, 700)
	else:
		Kit.text(self, s, Vector2(size.x / 2, y + 28), 16, Kit.MUTED, 1, 600)
	if game.state.mode == "tdm":
		draw_rect(Rect2(r.position.x + 14, r.end.y - 8, (r.size.x - 28) * clampf(1.0 - c.respawn_left / Game.RESPAWN_TIME, 0, 1), 4), Kit.ACCENT)


func _objective(c: Combatant, mid: Vector2) -> void:
	var st := game.state
	if st.mode == "zombie":
		_builds()
		_fallen(c)
	elif st.mode != "bomb":
		return
	if game.use_progress.has(c):
		var p: float = game.use_progress[c]
		var y := mid.y - 150
		Kit.panel(self, Rect2(mid.x - 160, y, 320, 58), Color(Kit.INK, 0.85), 10)
		Kit.text(self, {"plant": "폭탄 설치 중", "defuse": "폭탄 해체 중", "revive": "동료를 일으키는 중"}.get(c.task, ""), Vector2(mid.x - 142, y + 26), 18, Kit.PAPER)
		Kit.text(self, "%d%%" % int(p * 100), Vector2(mid.x + 142, y + 26), 18, Kit.ACCENT, 2, 800)
		draw_rect(Rect2(mid.x - 142, y + 38, 284, 8), Color(1, 1, 1, 0.15))
		draw_rect(Rect2(mid.x - 142, y + 38, 284 * p, 8), Kit.ACCENT)
	elif c == game.human:
		var what := game.can_use(c)
		if what != "":
			Kit.panel(self, Rect2(mid.x - 150, mid.y + 74, 300, 40), Kit.ACCENT, 9)
			Kit.text(self, "E 길게 눌러 %s" % {"plant": "폭탄 설치", "defuse": "폭탄 해체", "revive": "동료 일으키기"}[what], Vector2(mid.x, mid.y + 101), 19, Kit.INK, 1, 800, false)
	if game.human and st.is_live() and st.mode == "bomb":
		var atk := game.human.team == st.attackers
		var s := "%s 지점에 폭탄을 설치하세요" % game.attack_site if atk else "A와 B 지점을 지키세요"
		if st.bomb_planted:
			s = "%s 지점의 폭탄을 지키세요" % st.bomb_site if atk else "%s 지점의 폭탄을 해체하세요" % st.bomb_site
		var w := Kit.width(s, 16) + 36
		Kit.panel(self, Rect2(mid.x - w / 2, 76, w, 30), Kit.PANEL, 8)
		Kit.text(self, s, Vector2(mid.x, 97), 16, Kit.ACCENT, 1)


## Where team-mates lie, through walls and at the edge of the screen too.
func _fallen(c: Combatant) -> void:
	var on := Rect2(Vector2.ZERO, size).grow(-70)
	for o in game.combatants:
		if not o.lies or o.alive or o == c or o.life == 0 or not game.state.is_live():
			continue
		var at := o.global_position + Vector3.UP * 0.7
		var p := view.cam.unproject_position(at)
		if view.cam.is_position_behind(at):
			p = Vector2(size.x - p.x, size.y - 200)
		p = p.clamp(on.position, on.end - Vector2(0, 130))
		var far := view.cam.global_position.distance_to(at)
		if c.task == "revive" and far < 2.5:
			continue  # the bar says it already
		var r := 17.0 + 2.0 * sin(_t * 5.0)
		var helped := game.combatants.any(func(k): return k.alive and k.task == "revive" and k.global_position.distance_to(o.global_position) < Game.REVIVE_REACH)
		var col := Kit.GOOD if helped else Kit.DANGER
		draw_colored_polygon(Kit.cut(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), 8), col)
		draw_rect(Rect2(p - Vector2(3, 10), Vector2(6, 20)), Kit.INK)
		draw_rect(Rect2(p - Vector2(10, 3), Vector2(20, 6)), Kit.INK)
		Kit.text(self, "%s %dm" % [o.display_name, roundi(far)], p + Vector2(0, 37), 15, Kit.PAPER, 1, 700)


func _messages(mid: Vector2) -> void:
	if game.state.phase == MatchState.Phase.FREEZE:
		var left := game.state.clock
		var frac := left - floorf(left)
		Kit.text(self, str(maxi(1, ceili(left))), Vector2(mid.x, mid.y + 118), int(84 + 26 * frac), Color(Kit.ACCENT, 0.35 + 0.65 * frac), 1, 800)
	if banner_t > 0.0:
		var a := clampf(banner_t * 2.5, 0, 1)
		var y := size.y * 0.24
		var w := maxf(Kit.width(banner, 44, 800), Kit.width(banner_sub, 18, 600)) + 90
		Kit.panel(self, Rect2(mid.x - w / 2, y - 48, w, 92 if banner_sub != "" else 66), Color(Kit.INK, 0.72 * a), 16)
		Kit.text(self, banner, Vector2(mid.x, y), 44, Color(banner_col, a), 1, 800)
		Kit.text(self, banner_sub, Vector2(mid.x, y + 29), 18, Color(Kit.MUTED.lightened(0.3), a), 1, 600)
	if kill_t > 0.0 and view.target.alive:
		_kill_badge(Vector2(mid.x, size.y * 0.70))


## Outline of a kill badge around the origin, radius about 1.
static func badge_shape(style: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	match style:
		"badge_diamond":
			out = [Vector2(0, -1.15), Vector2(1.15, 0), Vector2(0, 1.15), Vector2(-1.15, 0)]
		"badge_shield":
			out = [Vector2(0, -1.1), Vector2(0.95, -0.8), Vector2(0.9, 0.25), Vector2(0.5, 0.8), Vector2(0, 1.15), Vector2(-0.5, 0.8), Vector2(-0.9, 0.25), Vector2(-0.95, -0.8)]
		"badge_star":
			for i in 10:
				out.append(Vector2.from_angle(-PI / 2 + i * TAU / 10) * (1.3 if i % 2 == 0 else 0.86))
		"badge_gear":
			for i in 40:
				out.append(Vector2.from_angle(i * TAU / 40) * (1.16 if i % 4 < 2 else 0.95))
		_:
			for i in 6:
				out.append(Vector2.from_angle(PI / 6 + i * TAU / 6))
	return out


static func badge(ci: CanvasItem, style: String, p: Vector2, r: float, a: float, col := Color(0, 0, 0, 0)) -> void:
	if col.a == 0.0:
		col = Color(Shop.ITEMS[style].color)
	var ring := PackedVector2Array()
	for v in badge_shape(style):
		ring.append(p + v * r)
	ci.draw_colored_polygon(ring, Color(Kit.INK, 0.9 * a))
	ring.append(ring[0])
	ci.draw_polyline(ring, Color(col, a), maxf(2.0, r * 0.1), true)


## Hexagonal badge: a reticle for headshots, otherwise one chevron per kill in the streak.
func _kill_badge(p: Vector2) -> void:
	var a := clampf(kill_t * 2.5, 0, 1)
	var age := 2.0 - kill_t
	var pop := 1.0 + 0.7 * pow(clampf(1.0 - age / 0.16, 0, 1), 2.0)
	var col := Kit.DANGER if kill_head else Color(Shop.ITEMS[Shop.worn.badge].color)
	var wide := 150.0 * clampf(age / 0.2, 0, 1)
	Kit.fade(self, Rect2(p.x, p.y - 3, wide, 6), Color(col, 0.8 * a))
	Kit.fade(self, Rect2(p.x - wide, p.y - 3, wide, 6), Color(col, 0.8 * a), false)
	badge(self, Shop.worn.badge, p, 35.0 * pop, a, col)
	if kill_head:
		draw_arc(p, 13 * pop, 0, TAU, 32, Color(Kit.PAPER, a), 2.5, true)
		draw_circle(p, 4.5 * pop, Color(Kit.DANGER, a))
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(p + d * 9 * pop, p + d * 19 * pop, Color(Kit.PAPER, a), 2.5, true)
	else:
		var n := clampi(streak, 1, 4)
		for i in n:
			var c := p + Vector2(0, (i - (n - 1) * 0.5) * 10 * pop)
			draw_polyline(PackedVector2Array([c + Vector2(-13, 5) * pop, c + Vector2(0, -5) * pop, c + Vector2(13, 5) * pop]), Color(Kit.PAPER, a), 4.5, true)
	var title := "관통 킬" if kill_wall else ("헤드샷" if kill_head else "처치")
	if streak > 1:
		title = {2: "더블 킬", 3: "트리플 킬", 4: "쿼드라 킬"}.get(streak, "%d연속 킬" % streak)
	Kit.text(self, title, p + Vector2(0, 64), 25, Color(col, a), 1, 800)
	Kit.text(self, kill_name, p + Vector2(0, 85), 16, Color(Kit.PAPER, a), 1, 600)


func _scores() -> void:
	var st := game.state
	var over := st.phase == MatchState.Phase.OVER
	draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.INK, 0.72))
	var horde := st.mode == "zombie"
	var rows := game.combatants.filter(func(c): return not c.beast).map(func(c): return Board.row(c, game.human))
	var w := Board.WIDTH
	var h := Board.height(rows)
	var o := Vector2((size.x - w) / 2, (size.y - h) / 2 + 26)
	var title := "점수판"
	var tc := Kit.PAPER
	if over:
		title = "무승부"
		if st.winner >= 0:
			title = MatchState.TEAM_NAMES[st.winner] + " 승리"
			if game.human:
				title = ("생존" if horde else "승리") if st.winner == game.human.team else ("전멸" if horde else "패배")
				tc = Kit.ACCENT if st.winner == game.human.team else Kit.DANGER
	var edge := (w / 2 + 10) / 2 if horde else 0.0  # a single table stands in the middle
	Kit.text(self, title, Vector2(o.x + edge, o.y - 22), 54 if over else 34, tc, 0, 800)
	Kit.text(self, "웨이브 %d / %d" % [st.round_no, MatchState.WAVES] if horde else "%d : %d" % [st.scores[0], st.scores[1]], Vector2(o.x + w - edge, o.y - 22), 32 if horde else 46, Kit.PAPER, 2, 800)
	Board.draw(self, rows, o, over)
	if over and leave_in > 0.0:
		Kit.text(self, "잠시 뒤 결과가 나옵니다", Vector2(size.x / 2, o.y + h + 36), 17, Kit.MUTED, 1, 600)
