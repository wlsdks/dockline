class_name NetHost
extends Node
## Runs next to the real Game on the host: tells guests what happened, thirty snapshots
## a second plus events, and rewinds hitboxes to what a guest saw when they fired.

const HISTORY := 32
const REWIND_MAX := 20.0  ## ticks, a third of a second

var game: Game
var net: Net
var seats := {}  ## seat -> NetSeat
var _at := {}  ## Combatant -> index
var _events: Array = []  ## [event, seat that already knows]
var _past: Array = []  ## [tick, [[pos, yaw, crouch, alive]...]]


func attach(p_game: Game, p_net: Net) -> void:
	game = p_game
	net = p_net
	process_physics_priority = 10
	for i in game.combatants.size():
		var c := game.combatants[i]
		_at[c] = i
		if seats.has(c.seat):
			seats[c.seat].c = c
			seats[c.seat].next_primary = c.primary
			c.rewind = _rewind.bind(c, seats[c.seat])
	game.shot.connect(func(c, a, b, n, s): _tell(["shot", _at[c], a, b, n, s], c.seat))
	game.pellet.connect(func(c, p, n, s): _tell(["pellet", _at[c], p, n, s], c.seat))
	game.pierced.connect(func(c, p, n, s): _tell(["pierced", _at[c], p, n, s], c.seat))
	game.sound.connect(func(c, k): _tell(["sound", _at[c], k], c.seat))
	game.hurt.connect(func(v, a, d, z): _tell(["hurt", _at[v], _at.get(a, -1), d, z, v.hp]))
	game.killed.connect(func(v, a, w, z):
		_tell(["die", _at[v], _at.get(a, -1), w, z, v.hurt_through_wall])
		_tell(["stats", stats()]))
	game.spawned.connect(func(c): _tell(["spawn", _at[c], c.global_position, c.yaw, c.life, c.protect_left, c.primary]))
	game.grenade_spawned.connect(func(g): _tell(["nade", _at[g.thrower], g.global_position, g.velocity]))
	game.built.connect(func(b): _tell(["build", b.kind, b.id, b.global_position, b.rotation.y]))
	game.build_hurt.connect(func(b): _tell(["bhurt", "", b.id, b.hp]))
	game.unbuilt.connect(func(b): _tell(["unbuild", "", b.id]))
	game.turret_shot.connect(func(b, to): _tell(["tshot", "", b.id, to, b.ammo]))
	game.shock.connect(func(p): _tell(["shock", p]))
	game.shoved.connect(func(c, v): _tell(["shove", _at[c], v]))
	game.explosion.connect(func(p, big): _tell(["boom", p, big]))
	game.match_event.connect(func(kind, data):
		if kind == "match_over":
			_tell(["stats", stats()])
		var st := game.state
		_tell(["state", kind, data, [st.phase, st.clock, st.scores[0], st.scores[1], st.round_no, st.attackers, st.winner, st.round_winner, st.bomb_planted, st.bomb_pos, st.bomb_site, st.fuse, game.attack_site, game.bomb_yaw]]))


func _tell(e: Array, except := 0) -> void:
	_events.append([e, except])


func stats() -> Array:
	return game.combatants.map(func(c): return PackedInt32Array([c.kills, c.deaths, c.assists, c.headshots, c.best_streak, c.shots_fired, c.shots_hit, roundi(c.damage_done), c.plants, c.defuses]))


func _physics_process(_dt: float) -> void:
	if game == null or game.paused:
		return
	_past.append([game.ticks, game.combatants.map(func(c): return [c.global_position, c.yaw, c.crouch_amount])])
	if _past.size() > HISTORY:
		_past.pop_front()
	var body := Wire.snap(game) if game.ticks % 2 == 0 else PackedByteArray()
	for id in seats:
		if _events.size():
			var mine := _events.filter(func(e): return e[1] != id).map(func(e): return e[0])
			if mine.size():
				net.send(id, Wire.pack(Wire.EVENTS, mine))
		if body.size():
			var head := PackedByteArray([Wire.SNAP, 0, 0, 0, 0])
			head.encode_u32(1, seats[id].done)
			net.send(id, head + body, false)
	_events.clear()


## on: put everyone else where this guest saw them. off: back to now.
func _rewind(on: bool, shooter: Combatant, seat: NetSeat) -> void:
	if _past.is_empty():
		return
	if on:
		seat.behind.append(game.ticks - seat.seen)
	var t := clampf(seat.seen, game.ticks - REWIND_MAX, game.ticks)
	var a: Array = _past[0]
	var b: Array = _past[-1]
	for i in range(_past.size() - 1, -1, -1):
		a = _past[i]
		if a[0] <= t:
			break
		b = a
	var k := clampf((t - a[0]) / maxf(1.0, b[0] - a[0]), 0.0, 1.0)
	for i in game.combatants.size():
		var c := game.combatants[i]
		if c == shooter or not c.alive:
			continue
		if on:
			var p: Array = a[1][i]
			var q: Array = b[1][i]
			var pos: Vector3 = p[0].lerp(q[0], k) if p[0].distance_to(q[0]) < 3.0 else q[0]
			c.place_hitboxes(pos, lerp_angle(p[1], q[1], k), lerpf(p[2], q[2], k))
		else:
			c.place_hitboxes(c.global_position, c.yaw, c.crouch_amount)
