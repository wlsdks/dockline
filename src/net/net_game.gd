class_name NetGame
extends Game
## A guest's copy of the match. The own soldier runs ahead through the same step() as on
## the host and is pulled back when the host disagrees; everyone else is shown a moment
## in the past, between two snapshots. Nothing here decides damage, score or time.

const DELAY := 4.0  ## ticks others are shown behind the newest snapshot

var net: Net
var fixes := 0  ## tests: how often and how far the host disagreed
var worst := 0.0
var _seq := 0
var _sent: Array = []  ## last few encoded ticks, repeated in case a packet is lost
var _trail := {}  ## seq -> [pos, current, ammo, reserve]
var _snaps: Array = []
var _show := -1.0
var _seen := -1.0
var _since := 0.0
var _off := 0
var _drawn := {}  ## Combatant -> [position, life]


func setup(mode: String, team_size: int, difficulty: int, human_controller: Object, p_seed := 0) -> void:
	super(mode, team_size, difficulty, human_controller, p_seed)
	for c in combatants:
		c.judge = false
		c.puppet = c != human
	net.events.connect(_on_events)
	net.snapshot.connect(_on_snapshot)


func _add_bot(c: Combatant, _difficulty: int, _role: int) -> void:
	controllers[c] = null  # the host thinks for them


func _physics_process(dt: float) -> void:
	if paused or state == null:
		return
	elapsed += dt
	ticks += 1
	if state.phase == MatchState.Phase.OVER:
		return
	state.clock = maxf(0.0, state.clock - dt)
	if state.bomb_planted:
		state.fuse = maxf(0.0, state.fuse - dt)
	# hitboxes follow the soldiers one tick later, and so does the interpolated picture
	_seen = _show
	_show_others(dt)
	_tick_rings(dt)
	for g in grenades.duplicate():
		g.step(dt)
	if human == null:
		return
	human.frozen = state.phase == MatchState.Phase.FREEZE
	var c: UserCmd = controllers[human].make_cmd(dt)
	if not human.alive:
		human.time += dt
		human.respawn_left -= dt if state.mode == "tdm" else 0.0
		return
	_seq += 1
	c.seq = _seq
	var raw := Wire.cmd(c, human.life, maxf(0.0, _seen))
	c = Wire.read_cmd(raw, 0)[0]  # play exactly what the host will read
	_tick_use(human, c, dt)
	_tick_build(human, c)
	human.step(c, dt)
	_trail[_seq] = [human.global_position, human.current, human.weapon().ammo, human.weapon().reserve]
	_trail.erase(_seq - 240)
	_sent.append(raw)
	if _sent.size() > 6:
		_sent.pop_front()
	net.send(1, Wire.cmds(_sent), false)


func _finish_use(c: Combatant, _what: String) -> void:
	use_progress[c] = 1.0  # done, waiting for the host to agree


func _raise(_c: Combatant, _kind: String) -> bool:
	return false  # the host does it


func _on_grenade(_c: Combatant, _from: Vector3, _vel: Vector3) -> void:
	pass  # the host announces it


func _on_snapshot(b: PackedByteArray) -> void:
	var s := Wire.read_snap(b, combatants.size())
	if s.is_empty() or (_snaps.size() and s.tick <= _snaps[-1].tick):
		return
	_snaps.append(s)
	if _snaps.size() > 24:
		_snaps.pop_front()
	_since = 0.0
	if state.phase != MatchState.Phase.OVER:
		state.phase = s.phase if s.phase != MatchState.Phase.OVER else state.phase
		state.clock = s.clock
		state.scores = [s.s0, s.s1]
		state.fuse = s.fuse
		parts = s.parts
	if human:
		_correct(s.rows[combatants.find(human)], s.ack)


## Compare where the host had us after our tick `ack` with where we thought we were.
func _correct(r: Dictionary, ack: int) -> void:
	if r.life != human.life or not human.alive:
		return
	human.hp = r.hp
	if not _trail.has(ack):
		return
	var t: Array = _trail[ack]
	var off: Vector3 = r.pos - t[0]
	var d := off.length()
	if d > 0.02:
		fixes += 1
		worst = maxf(worst, d)
		if d < 1.0:
			off *= 0.3  # spread over a few snapshots, too small to notice
		human.global_position += off
		if d >= 1.0:
			human.velocity = r.vel
			human.reset_physics_interpolation()
		for k in _trail:
			_trail[k][0] += off
	if r.cur != t[1] or r.ammo != t[2] or r.reserve != t[3]:
		_off += 1
		if _off > 4 and r.cur < human.weapons.size():
			human.current = r.cur
			human.weapon().ammo = r.ammo
			human.weapon().reserve = r.reserve
			_trail.clear()
			_off = 0
	else:
		_off = 0


func _show_others(dt: float) -> void:
	if _snaps.is_empty():
		return
	_since += 1.0
	var want: float = _snaps[-1].tick + minf(_since, 6.0) - DELAY
	_show = want if _show < 0.0 or absf(want - _show) > 20.0 else _show + 1.0 + clampf((want - _show) * 0.05, -0.2, 0.2)
	var a: Dictionary = _snaps[0]
	var b: Dictionary = _snaps[-1]
	for i in range(_snaps.size() - 1, -1, -1):
		a = _snaps[i]
		if a.tick <= _show:
			break
		b = a
	var k := clampf((_show - a.tick) / maxf(1.0, b.tick - a.tick), 0.0, 1.0)
	# news is late: let them run on for a moment instead of freezing and jumping
	var ahead := clampf(_show - _snaps[-1].tick, 0.0, 9.0) * dt
	for i in combatants.size():
		var c := combatants[i]
		if c == human:
			continue
		c.time += dt
		c.stunt_t += dt
		if not c.alive:
			c.respawn_left -= dt
			continue
		var r: Dictionary = b.rows[i]
		var p: Dictionary = a.rows[i]
		if r.life != c.life or c.weapons.is_empty():
			continue
		if p.life != r.life:
			p = r
		_pose(c, p, r, k)
		if ahead > 0.0:
			c.global_position += Vector3(r.vel.x, 0, r.vel.z) * ahead
		_ease(c, dt)
		for w in c.weapons:
			w.since_shot += dt


## Spreads a sudden correction over a few ticks. Only ever trails by a hand's width or so.
func _ease(c: Combatant, dt: float) -> void:
	var to := c.global_position
	var was: Array = _drawn.get(c, [])
	if was.size() and was[1] == c.life:
		var next: Vector3 = was[0] + c.velocity * dt
		var off := to - next
		if off.length() > 0.08 and off.length() < 1.5:
			c.global_position = next + off * 0.35
	_drawn[c] = [c.global_position, c.life]


func _pose(c: Combatant, p: Dictionary, r: Dictionary, k: float) -> void:
	c.global_position = p.pos.lerp(r.pos, k)
	c.velocity = p.vel.lerp(r.vel, k)
	c.yaw = lerp_angle(p.yaw, r.yaw, k)
	c.pitch = lerpf(p.pitch, r.pitch, k)
	c.rotation.y = c.yaw
	c.crouch_amount = lerpf(p.crouch, r.crouch, k)
	c._update_height()
	c.hp = r.hp
	c.puppet_floor = r.flags & 2
	c.scoped = r.flags & 4
	c.busy = r.flags & 8
	c.task = "" if not c.busy else ("defuse" if r.flags & 16 else ("revive" if r.flags & 128 else "plant"))
	c.task_t = r.task
	if c.busy:
		use_progress[c] = r.task
	else:
		use_progress.erase(c)
	c.protect_left = 0.1 if r.flags & 64 else 0.0
	c.current = mini(r.cur, c.weapons.size() - 1)
	var w := c.weapon()
	w.ammo = r.ammo
	w.reserve = r.reserve
	w.reload_left = (lerpf(p.reload, r.reload, k) if p.cur == r.cur and p.reload >= r.reload else r.reload) * w.def.get("reload", 1.0)
	c.draw_left = r.draw * w.def.draw
	if c.stunt != r.stunt:
		c.stunt = r.stunt
		c.stunt_t = 0.0
	c.throw_t = r.throw if r.flags & 32 else -1.0


# ---- events, already checked for shape by _ok()

const SHAPES := {
	"shot": [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_STRING], "pellet": [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_STRING],
	"pierced": [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_STRING], "sound": [TYPE_INT, TYPE_STRING],
	"hurt": [TYPE_INT, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_FLOAT], "die": [TYPE_INT, TYPE_INT, TYPE_STRING, TYPE_STRING, TYPE_BOOL],
	"spawn": [TYPE_INT, TYPE_VECTOR3, TYPE_FLOAT, TYPE_INT, TYPE_FLOAT, TYPE_STRING], "nade": [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3],
	"build": [TYPE_STRING, TYPE_INT, TYPE_VECTOR3, TYPE_FLOAT], "bhurt": [TYPE_STRING, TYPE_INT, TYPE_FLOAT], "unbuild": [TYPE_STRING, TYPE_INT], "tshot": [TYPE_STRING, TYPE_INT, TYPE_VECTOR3, TYPE_INT],
	"boom": [TYPE_VECTOR3, TYPE_BOOL], "shock": [TYPE_VECTOR3], "shove": [TYPE_INT, TYPE_VECTOR3], "stats": [TYPE_ARRAY], "state": [TYPE_STRING, TYPE_DICTIONARY, TYPE_ARRAY],
}
const SOUNDS := ["jump", "land", "step", "scope", "empty", "pin", "throw", "mag_out", "mag_in", "bolt", "shell", "pump", "bolt_open", "bolt_close", "keypad", "draw", "snarl"]
const STATE := [TYPE_INT, TYPE_FLOAT, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_BOOL, TYPE_VECTOR3, TYPE_STRING, TYPE_FLOAT, TYPE_STRING, TYPE_FLOAT]


static func _typed(list: Array, types: Array, from := 0) -> bool:
	if list.size() != types.size() + from:
		return false
	for i in types.size():
		if typeof(list[i + from]) != types[i]:
			return false
	return true


func _ok(e) -> bool:
	if not (e is Array) or e.is_empty() or not (e[0] is String) or not SHAPES.has(e[0]) or not _typed(e, SHAPES[e[0]], 1):
		return false
	if e[1] is int and (e[1] < 0 or e[1] >= combatants.size()):
		return false
	match e[0]:
		"hurt", "die":
			return e[2] < combatants.size() and (e[0] == "hurt" or e[3] in ["bomb", "turret"] or WeaponDefs.known(e[3]))
		"spawn":
			return WeaponDefs.CLAWS.has(e[6]) if combatants[e[1]].beast else e[6] in WeaponDefs.PRIMARIES
		"build":
			return Build.DEFS.has(e[1]) and e[3].is_finite() and is_finite(e[4]) and builds.size() < 40 and _build(e[2]) == null
		"bhurt", "unbuild", "tshot":
			return _build(e[2]) != null
		"sound":
			return e[2] in SOUNDS
		"state":
			return _typed(e[3], STATE)
		"stats":
			return e[1].size() == combatants.size() and e[1].all(func(r): return r is PackedInt32Array and r.size() == 10)
	return true


func _build(id: int) -> Build:
	for b in builds:
		if b.id == id:
			return b
	return null


func _on_events(list: Array) -> void:
	for e in list:
		if _ok(e):
			_play(e)


func _who(i: int) -> Combatant:
	return combatants[i] if i >= 0 else null


func _play(e: Array) -> void:
	match e[0]:
		"shot":
			var c := _who(e[1])
			c.weapon().since_shot = 0.0
			shot.emit(c, e[2], e[3], e[4], e[5])
		"pellet":
			pellet.emit(_who(e[1]), e[2], e[3], e[4])
		"pierced":
			pierced.emit(_who(e[1]), e[2], e[3], e[4])
		"sound":
			sound.emit(_who(e[1]), e[2])
		"hurt":
			var v := _who(e[1])
			v.hp = e[5]
			v.last_attacker = _who(e[2])
			v.last_hurt_time = v.time
			hurt.emit(v, _who(e[2]), e[3], e[4])
		"die":
			var v := _who(e[1])
			var a := _who(e[2])
			v.hurt_through_wall = e[5]
			v.last_attacker = a
			v.respawn_left = RESPAWN_TIME
			v.fall()
			use_progress.erase(v)
			if a and a != v:
				a.weapon_kills[e[3]] = a.weapon_kills.get(e[3], 0) + 1
			if v.beast and a and not a.beast:
				var n := _scavenge(a)
				if a == human:
					for k in _trail:
						_trail[k][3] += n
			if v.primary == "z_boss":
				_boss_down()
				_trail.clear()
			killed.emit(v, a, e[3], e[4])
		"spawn":
			var c := _who(e[1])
			c.primary = e[6]
			_spawn(c, Transform3D(Basis(Vector3.UP, e[3]), e[2]), e[5])
			c.life = e[4]
			_trail.clear() if c == human else null
		"nade":
			_toss(_who(e[1]), e[2], e[3])
		"boom":
			for g in grenades.duplicate():
				if not e[2] and g.global_position.distance_to(e[1]) < 2.0:
					_drop(g)
			explosion.emit(e[1], e[2])
		"build":
			add_build(e[1], e[2], e[3], e[4])
		"bhurt":
			_build(e[2]).hp = e[3]
			build_hurt.emit(_build(e[2]))
		"unbuild":
			drop_build(_build(e[2]))
		"tshot":
			var b := _build(e[2])
			var d: Vector3 = e[3] - b.gun_pos()
			b.aim = atan2(-d.x, -d.z)
			b.ammo = e[4]
			turret_shot.emit(b, e[3])
		"shock":
			rings.append({pos = e[1], r = 0.0, by = null, seen = {}})
			shock.emit(e[1])
		"shove":
			var c := _who(e[1])
			if c == human and c.alive:
				c.velocity = e[2].limit_length(12.0)
			shoved.emit(c, e[2])
		"stats":
			for i in combatants.size():
				var c := combatants[i]
				var r: PackedInt32Array = e[1][i]
				c.kills = r[0]
				c.deaths = r[1]
				c.assists = r[2]
				c.headshots = r[3]
				c.best_streak = r[4]
				c.shots_fired = r[5]
				c.shots_hit = r[6]
				c.damage_done = r[7]
				c.plants = r[8]
				c.defuses = r[9]
		"state":
			_set_state(e[1], e[2], e[3])


func _drop(g: Grenade) -> void:
	grenades.erase(g)
	g.queue_free()


## The fuse ran out here; the bang itself comes from the host.
func _on_grenade_exploded(g: Grenade) -> void:
	_drop(g)


func _set_state(kind: String, data: Dictionary, s: Array) -> void:
	state.phase = clampi(s[0], 0, 3) as MatchState.Phase
	state.clock = s[1]
	state.scores = [s[2], s[3]]
	state.round_no = s[4]
	state.attackers = s[5] & 1
	state.winner = clampi(s[6], -1, 1)
	state.round_winner = s[7]
	state.bomb_planted = s[8]
	state.bomb_pos = s[9]
	state.bomb_site = s[10]
	state.fuse = s[11]
	attack_site = s[12]
	bomb_yaw = s[13]
	if kind in ["round_start", "round_end", "match_over", "bomb_planted", "bomb_defused"]:
		use_progress.clear()
		for c in combatants:
			c.busy = false
	if kind == "wave_clear":
		resupply()
		_trail.clear()
	if kind == "round_start":
		for g in grenades.duplicate():
			_drop(g)
	var need: Dictionary = {"round_end": ["team", "reason"], "match_over": ["team"], "bomb_planted": ["pos", "site"], "wave": ["n", "count"], "wave_clear": ["n"]}
	if kind in ["live", "round_start", "swap", "bomb_defused", "bomb_exploded"] or (need.has(kind) and data.has_all(need[kind])):
		match_event.emit(kind, data)
