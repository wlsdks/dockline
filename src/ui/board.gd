class_name Board
extends RefCounted
## The table, one half per team, shared by the Tab scoreboard and the result screen.

const COLS := [["킬", 292.0], ["데스", 345.0], ["도움", 398.0], ["헤드샷", 458.0], ["K/D", 514.0]]
const WIDTH := 1080.0


static func row(c: Combatant, me: Combatant) -> Dictionary:
	return {name = c.display_name, title = c.title, team = c.team, primary = c.primary, skin = c.skin, alive = c.alive, me = c == me, bot = c.seat == 0 and c != me,
		kills = c.kills, deaths = c.deaths, assists = c.assists, headshots = c.headshots}


static func best(rows: Array) -> Dictionary:
	var top: Dictionary = rows[0]
	for r in rows:
		if r.kills * 2 + r.assists - r.deaths > top.kills * 2 + top.assists - top.deaths:
			top = r
	return top


static func height(rows: Array) -> float:
	return 84.0 + maxi(rows.filter(func(r): return r.team == 0).size(), rows.filter(func(r): return r.team == 1).size()) * 34


static func draw(ci: CanvasItem, rows: Array, o: Vector2, over: bool, w := WIDTH) -> void:
	var h := height(rows)
	var top := best(rows)
	var cw := w / 2 - 10
	var k := cw / (WIDTH / 2 - 10)
	var alone := rows.all(func(r): return r.team == 0)  # zombie mode: one squad
	for t in 1 if alone else 2:
		var x := o.x + (w - cw) / 2 if alone else o.x + t * (cw + 20)
		var col: Color = SoldierModel.TEAM_COLORS[t]
		Kit.panel(ci, Rect2(x, o.y, cw, h), Color(0.05, 0.08, 0.105, 0.95), 16)
		ci.draw_colored_polygon(Kit.cut(Rect2(x, o.y, cw, 42), 12), col.darkened(0.2))
		Kit.text(ci, "생존자" if alone else MatchState.TEAM_NAMES[t], Vector2(x + 18, o.y + 29), 21, Kit.PAPER, 0, 800)
		for e in COLS:
			Kit.text(ci, e[0], Vector2(x + e[1] * k, o.y + 28), 13, Kit.PAPER, 2, 600)
		var list := rows.filter(func(r): return r.team == t)
		list.sort_custom(func(a, b): return a.kills > b.kills if a.kills != b.kills else a.deaths < b.deaths)
		for i in list.size():
			var r: Dictionary = list[i]
			var y := o.y + 72 + i * 34
			if r.me:
				ci.draw_rect(Rect2(x + 6, y - 23, cw - 12, 32), Color(Kit.ACCENT, 0.2))
				ci.draw_rect(Rect2(x + 6, y - 23, 4, 32), Kit.ACCENT)
			var cc := Kit.PAPER if r.alive or over else Color(Kit.PAPER, 0.4)
			var nw := Kit.text(ci, r.name, Vector2(x + 20, y - (5 if r.title else 0)), 17, cc)
			if r.title:
				Kit.text(ci, r.title, Vector2(x + 20, y + 7), 10, Kit.MUTED, 0, 600, false)
			if r == top and r.kills > 0:
				Kit.panel(ci, Rect2(x + 28 + nw, y - 18, 38, 17), Kit.ACCENT, 4)
				Kit.text(ci, "MVP", Vector2(x + 47 + nw, y - 5), 12, Kit.INK, 1, 800, false)
			Kit.gun(ci, r.primary, Vector2(x + 210 * k, y - 6), 62 * k, Color("7e8d96"), 20)
			var vals := [str(r.kills), str(r.deaths), str(r.assists), str(r.headshots), "%.2f" % Career.ratio(r.kills, r.deaths)]
			for n in vals.size():
				Kit.text(ci, vals[n], Vector2(x + COLS[n][1] * k, y), 18, cc, 2, 700)
