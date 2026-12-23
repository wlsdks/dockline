class_name Game
extends Node3D
## Authoritative simulation. Knows nothing about cameras, HUD or audio; those
## listen to its signals. Runs headless.

signal shot(c: Combatant, from: Vector3, to: Vector3, normal: Vector3, surface: String)
signal pellet(c: Combatant, to: Vector3, normal: Vector3, surface: String)
signal pierced(c: Combatant, pos: Vector3, normal: Vector3, surface: String)
signal hurt(victim: Combatant, attacker: Combatant, amount: float, zone: String)
signal killed(victim: Combatant, attacker: Combatant, weapon: String, zone: String)
signal sound(c: Combatant, kind: String)
signal spawned(c: Combatant)
signal grenade_spawned(g: Grenade)
signal explosion(pos: Vector3, big: bool)
signal shock(pos: Vector3)  ## a wave starts running along the ground
signal shoved(c: Combatant, push: Vector3)
signal built(b: Build)
signal unbuilt(b: Build)  ## broken; still in the tree for this one call
signal build_hurt(b: Build)
signal turret_shot(b: Build, to: Vector3)
signal match_event(kind: String, data: Dictionary)

const RESPAWN_TIME := 3.0
const PLANT_REACH := 0.45
const BOSS_COMPANY := 7  ## most on their feet, itself included, while the crusher lives
const RING_SPEED := 10.0
const RING_REACH := 9.0
const REVIVE_TIME := 3.0
const REVIVE_REACH := 1.7
const REVIVE_HP := 50.0
const START_PARTS := 4
const BUILD_REACH := 1.6
const NAMES := ["갈매기", "등대", "밧줄", "파도", "소금", "닻", "안개", "고래", "조개", "뱃고동", "너울", "해무", "방파제", "산호", "돛대", "물때"]

var state: MatchState
var arena: Arena
var combatants: Array[Combatant] = []
var controllers := {}  ## Combatant -> object with make_cmd(dt)
var brains: Array[BotBrain] = []
var human: Combatant
var grenades: Array[Grenade] = []
var use_progress := {}  ## Combatant -> 0..1 while planting/defusing
var attack_site := "A"
var bomb_yaw := 0.0
var rng := RandomNumberGenerator.new()
var elapsed := 0.0
var paused := false
var map_id := Settings.map
## Network play only. Every soldier in order: {name, team, seat, primary, skin, title}.
var lineup: Array = []
var seats := {}  ## seat -> controller
var ticks := 0
var level := 1  ## difficulty
var _spawn_t := 0.0
var _special := 0  ## big ones still owed to this wave
var _boss_due := false
var _helpers := 0  ## called by the crusher
var rings: Array[Dictionary] = []  ## shock waves: {pos, r, by, seen}
var builds: Array[Build] = []
var parts := START_PARTS  ## shared by the squad, spent on builds
var _build_id := 0
var _bot_build_t := 6.0
var _nav_ok := false
var _pressure := {}  ## BotBrain -> last time it was cleared to fire at the human
var _max_pressure := 99


## human_controller may be null for bot-only matches.
func setup(mode: String, team_size: int, difficulty: int, human_controller: Object, p_seed := 0) -> void:
	if p_seed == 0:
		rng.randomize()
	else:
		rng.seed = p_seed
	state = MatchState.new(mode)
	_max_pressure = [1, 2, 99][clampi(difficulty, 0, 2)]
	state.kill_target = team_size * 12
	state.squad = team_size
	level = clampi(difficulty, 0, 2)
	state.event.connect(_on_state_event)
	arena = Arena.make(map_id)
	add_child(arena)
	var names := NAMES.duplicate()
	for i in range(names.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = names[i]
		names[i] = names[j]
		names[j] = t
	var fighters := MatchState.fighters(mode, team_size)
	for i in fighters + (MatchState.HORDE if mode == "zombie" else 0):
		var c := Combatant.new()
		c.team = 0 if i < team_size else 1
		c.rng.seed = rng.randi()
		c.add_to_group("combatants")
		add_child(c)
		combatants.append(c)
		if i >= fighters:
			c.beast = true
			c.primary = "z_boss" if i == fighters + MatchState.HORDE - 1 else "z_walker"
			_add_bot(c, difficulty, i)
		elif lineup.size() > 0:
			var e: Dictionary = lineup[i]
			c.team = e.team
			c.seat = e.seat
			c.display_name = e.name
			c.primary = e.primary
			c.skin = e.skin
			c.title = e.title
			c.is_human = c.seat != 0
			if c.seat:
				controllers[c] = seats.get(c.seat)
				if controllers[c] == human_controller:
					human = c
			else:
				_add_bot(c, difficulty, i % team_size)
		elif i == 0 and human_controller:
			c.is_human = true
			c.skin = Shop.worn.skin
			c.title = Shop.title(Shop.worn.title)
			c.display_name = "나"
			human = c
			controllers[c] = human_controller
		else:
			c.display_name = names[i % names.size()]
			c.primary = bot_primary(rng)
			_add_bot(c, difficulty, i % team_size)
		c.lies = mode == "zombie" and not c.beast
		c.shot.connect(_on_shot)
		c.pellet.connect(func(who, p, n, s): pellet.emit(who, p, n, s))
		c.pierced.connect(func(who, p, n, s): pierced.emit(who, p, n, s))
		c.hurt.connect(func(v, a, d, z): hurt.emit(v, a, d, z))
		c.died.connect(_on_died)
		c.sound.connect(func(who, kind): sound.emit(who, kind))
		c.grenade_thrown.connect(_on_grenade)
	_pick_site()


static func bot_primary(r: RandomNumberGenerator) -> String:
	var roll := r.randf()
	return "rifle" if roll < 0.48 else ("smg" if roll < 0.74 else ("shotgun" if roll < 0.87 else "sniper"))


func _add_bot(c: Combatant, difficulty: int, role: int) -> void:
	if c.beast:
		controllers[c] = ZombieBrain.new(c, self, difficulty, rng.randi())
		return
	var b := BotBrain.new(c, self, difficulty, rng.randi())
	b.role = role
	brains.append(b)
	controllers[c] = b


## Someone left a network match: a bot carries on in their place.
func hand_to_bot(c: Combatant, difficulty: int) -> void:
	c.is_human = false
	c.seat = 0
	c.rewind = Callable()
	_add_bot(c, difficulty, combatants.find(c) % maxi(1, combatants.size() / 2))


func start() -> void:
	_spawn_all()


func _pick_site() -> void:
	attack_site = "A" if rng.randf() < 0.5 else "B"


func _spawn_all() -> void:
	for g in grenades:
		g.queue_free()
	grenades.clear()
	use_progress.clear()
	var used := [0, 0]
	for c in combatants:
		if c.beast:  # waits out of sight until its wave
			c.spawn(Vector3(0, -40, 0), 0.0, 0.0)
			c.fall()
			continue
		var pts := arena.spawn_points(state.side_of(c.team))
		var p := pts[used[c.team] % pts.size()]
		used[c.team] += 1
		_spawn(c, p, 0.0)


func _spawn(c: Combatant, t: Transform3D, protection: float) -> void:
	c.spawn(t.origin, t.basis.get_euler().y, protection)
	if c.beast:
		c.display_name = c.weapon().def.name
	if controllers[c] and controllers[c].has_method("on_spawn"):
		controllers[c].on_spawn(c)
	spawned.emit(c)


func _respawn(c: Combatant) -> void:
	var pts := arena.spawn_points(state.side_of(c.team))
	var best := pts[0]
	var best_d := -1.0
	for p in pts:
		var d := INF
		for o in combatants:
			if o.alive:
				var k := 1.0 if o.team != c.team else 8.0
				d = minf(d, o.global_position.distance_to(p.origin) * k)
		d += rng.randf() * 3.0
		if d > best_d:
			best_d = d
			best = p
	_spawn(c, best, 2.0)


func alive_counts() -> Array:
	var a := [0, 0]
	for c in combatants:
		if c.alive:
			a[c.team] += 1
	return a


func _physics_process(dt: float) -> void:
	if paused or state == null or not nav_ready():
		return
	elapsed += dt
	ticks += 1
	state.tick(dt, alive_counts())
	if state.phase == MatchState.Phase.OVER:
		return
	var freeze := state.phase == MatchState.Phase.FREEZE
	for c in combatants:
		c.frozen = freeze
		var who: Object = controllers[c]
		var cmd: UserCmd = who.make_cmd(dt)
		while cmd:  # a guest's ticks can arrive late and then in a bunch
			_tick_use(c, cmd, dt)
			_tick_build(c, cmd)
			c.step(cmd, dt)
			cmd = who.more() if who is NetSeat else null
		if not c.alive and state.mode == "tdm" and state.is_live():
			c.respawn_left -= dt
			if c.respawn_left <= 0.0:
				_respawn(c)
	if state.mode == "zombie":
		_tick_horde(dt)
		_tick_builds(dt)
	_separate()
	_tick_rings(dt)
	for g in grenades.duplicate():
		g.step(dt)


## Brings in the rest of the wave a few at a time, where nobody is looking.
func _tick_horde(dt: float) -> void:
	_spawn_t -= dt
	var up := 0
	var free: Combatant
	for c in combatants:
		if not c.beast:
			continue
		if c.alive:
			up += 1
			if c.global_position.y < -8.0:
				c.global_position = _den().origin
		else:
			c.respawn_left -= dt
			if c.respawn_left <= 0.0 and free == null and (c.primary == "z_boss") == _boss_due:
				free = c
	if not state.is_live() or free == null or _spawn_t > 0.0 or up >= mini(state.scores[1], BOSS_COMPANY if boss() else MatchState.HORDE):
		return
	var den := _den()
	for c in combatants:
		if c.alive and not c.beast and c.global_position.distance_to(den.origin) < 9.5:
			_spawn_t = 0.2  # nowhere far enough away just now
			return
	_spawn_t = maxf(0.3, 1.3 - state.round_no * 0.1)
	free.primary = _breed(state.round_no)
	free.tough = WeaponDefs.CLAWS[free.primary].tough * (1.0 + 0.12 * (state.round_no - 1)) * [0.6, 1.1, 1.7][level]
	if free.primary == "z_boss":  # a fight of about the same length for one or for eight
		free.tough *= (0.35 + 0.13 * state.squad) * [1.1, 1.0, 0.8][level] * (0.7 if state.round_no < MatchState.WAVES else 0.8)
	_spawn(free, den, 0.0)


## The crusher that is up and about, if any.
func boss() -> Combatant:
	var c: Combatant = combatants[-1]
	return c if c.alive and c.primary == "z_boss" else null


## The first crusher is a lesson, the last one an exam.
func boss_power() -> float:
	return (0.75 if state.round_no < MatchState.WAVES else 1.0) * [0.7, 1.0, 1.15][level]


func call_help(n: int) -> void:
	_helpers += n
	_spawn_t = minf(_spawn_t, 0.6)
	state.scores[1] = mini(250, state.scores[1] + n)


func shove(c: Combatant, push: Vector3) -> void:
	if c.busy:
		return
	c.velocity = push
	shoved.emit(c, push)


## Fists on the ground: a wave runs outwards that only touches feet on the floor.
func slam(by: Combatant) -> void:
	var p := by.global_position + Combatant.dir_from(by.yaw, 0.0) * 1.3
	rings.append({pos = p, r = 0.0, by = by, seen = {}})
	shock.emit(p)
	for b in builds.duplicate():
		if b.offset_from(p).length() < 3.0:
			hit_build(b, 120.0)


func _tick_rings(dt: float) -> void:
	for k in rings.duplicate():
		k.r += RING_SPEED * dt
		if k.r > RING_REACH:
			rings.erase(k)
		if k.by == null or not k.by.judge:
			continue
		for c in combatants:
			if c.beast or not c.alive or k.seen.has(c):
				continue
			var d := c.global_position - (k.pos as Vector3)
			var up := absf(d.y)
			d.y = 0.0
			if d.length() > k.r:
				continue
			k.seen[c] = true
			if up > 0.6 or not c.grounded() or c.time - c.air_at < 0.12:
				continue
			var from: Vector3 = k.pos + Vector3.UP * 0.5
			var q := PhysicsRayQueryParameters3D.create(from, c.global_position + Vector3.UP * 0.5, Combatant.LAYER_WORLD)
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				continue
			shove(c, d.normalized() * 4.0 + Vector3.UP * 3.0)
			c.take_damage(lerpf(38.0, 18.0, k.r / RING_REACH) * boss_power(), k.by, "z_boss", "legs")


func _breed(wave: int) -> String:
	if _boss_due:
		_boss_due = false
		return "z_boss"
	if _helpers > 0:
		_helpers -= 1
		return "z_runner"
	if _special > 0:
		_special -= 1
		return "z_brute"
	var roll := rng.randf()
	if wave >= 6 and roll < 0.05:
		return "z_brute"
	return "z_runner" if wave >= 3 and roll < 0.12 + wave * 0.03 else "z_walker"


## A place no survivor can see, not too near and not at the far end of the map either.
func _den() -> Transform3D:
	var best := Vector3.ZERO
	var best_v := -INF
	var space := get_world_3d().direct_space_state
	for i in 16:
		var p: Vector3 = arena.patrol[rng.randi() % arena.patrol.size()]
		var near := INF
		var seen := 2.0 if builds.any(func(b): return b.offset_from(p).length() < 0.8) else 0.0
		for c in combatants:
			if c.alive and c.beast and c.global_position.distance_to(p) < 1.6:
				seen = 2.0  # somebody is standing there
			if c.beast or not c.alive:
				continue
			near = minf(near, c.global_position.distance_to(p))
			var q := PhysicsRayQueryParameters3D.create(c.eye_pos(), p + Vector3.UP * 1.5, Combatant.LAYER_WORLD)
			if space.intersect_ray(q).is_empty():
				seen = maxf(seen, 1.0)
		var v := -absf(near - 22.0) - seen * 60.0 - (200.0 if near < 10.0 else 0.0) + rng.randf() * 8.0
		if v > best_v:
			best_v = v
			best = p
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU), best + Vector3.UP * 0.05)


## Every kill turns up a few rounds, so that late waves are not lost to empty pouches.
func _scavenge(c: Combatant) -> int:
	var w := c.weapons[0]
	var n := mini(ceili(w.def.mag * 0.2), int(w.def.reserve) - w.reserve)
	w.reserve += n
	return n


## Between waves: everyone patched up, magazines and pouches full.
func resupply() -> void:
	for c in combatants:
		if c.beast or not c.alive:
			continue
		c.hp = 100.0
		for w in c.weapons:
			w.ammo = w.def.mag
			w.reserve = w.def.reserve
			w.cancel_reload()
	for b in builds:
		b.renew()
		build_hurt.emit(b)


# ---- barricades and turrets

## Where c would put this up right now: {pos, yaw, why}; why is empty when it can be done.
func build_spot(c: Combatant, kind: String) -> Dictionary:
	var def: Dictionary = Build.DEFS[kind]
	var fwd := Combatant.dir_from(c.yaw, 0.0)
	var p := c.global_position + fwd * BUILD_REACH
	var out := {pos = p, yaw = c.yaw, why = ""}
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.7, p + Vector3.DOWN * 0.7, Combatant.LAYER_WORLD))
	if hit.is_empty() or hit.normal.y < 0.97 or not c.grounded():
		out.why = "평평한 바닥이 필요합니다"
		return out
	out.pos = hit.position
	var size: Vector3 = def.size
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y - 0.1, size.z)
	q.shape = box
	q.transform = Transform3D(Basis(Vector3.UP, c.yaw), out.pos + Vector3.UP * (size.y / 2.0 + 0.06))
	q.collision_mask = Combatant.LAYER_WORLD | Combatant.LAYER_BODY
	q.exclude = [c.get_rid()]
	var line := PhysicsRayQueryParameters3D.create(c.global_position + Vector3.UP * 0.5, out.pos + Vector3.UP * 0.5, Combatant.LAYER_WORLD)
	var taken := not space.intersect_shape(q, 1).is_empty() or not space.intersect_ray(line).is_empty()
	for o in combatants:  # never on top of someone waiting to be picked up
		taken = taken or o.lies and not o.alive and o.life > 0 and o.global_position.distance_to(out.pos) < 1.2
	for side in 2:
		for t in arena.spawn_points(side):
			taken = taken or t.origin.distance_to(out.pos) < 1.4
	if taken:
		out.why = "자리가 막혀 있습니다"
	elif builds.reduce(func(n, b): return n + int(b.kind == kind), 0) >= def.most:
		out.why = "%s는 %d개까지입니다" % [def.name, def.most] if kind == "wall" else "%s은 %d개까지입니다" % [def.name, def.most]
	elif parts < def.cost:
		out.why = "자재가 부족합니다"
	return out


static func wave_parts(squad: int) -> int:
	return 3 + squad / 4


## While someone is choosing a spot the trigger puts things up instead of shooting.
func _tick_build(c: Combatant, cmd: UserCmd) -> void:
	c.building = clampi(cmd.build, 0, Build.KINDS.size() - 1) if state.mode == "zombie" and c.alive and not c.beast and not c.busy and not c.frozen else 0
	if c.building == 0:
		c.build_held = cmd.fire
		return
	if cmd.fire and not c.build_held:
		_raise(c, Build.KINDS[c.building])
	c.build_held = cmd.fire
	cmd.fire = false
	cmd.aim = false


func _raise(c: Combatant, kind: String) -> bool:
	var at := build_spot(c, kind)
	if at.why != "":
		return false
	parts -= Build.DEFS[kind].cost
	_build_id += 1
	add_build(kind, _build_id, at.pos, at.yaw)
	return true


func add_build(kind: String, id: int, pos: Vector3, p_yaw: float) -> void:
	var b := Build.make(kind, id, p_yaw)
	b.position = pos
	add_child(b)
	builds.append(b)
	built.emit(b)


func hit_build(b: Build, amount: float) -> void:
	b.hp -= amount
	if b.hp > 0.0:
		build_hurt.emit(b)
	else:
		drop_build(b)


func drop_build(b: Build) -> void:
	builds.erase(b)
	b.collision_layer = 0
	unbuilt.emit(b)
	b.queue_free()


## The build standing in the way of someone who wants to go in this direction.
func build_ahead(c: Combatant, dir: Vector3, reach: float) -> Build:
	for b in builds:
		if absf(c.global_position.y - b.global_position.y) > 0.6:
			continue
		var d := b.offset_from(c.global_position)
		d.y = 0.0
		if d.length() < reach and (d.length() < 0.01 or d.normalized().dot(dir) > 0.55):
			return b
	return null


func _tick_builds(dt: float) -> void:
	if state.is_live():
		for b in builds:
			if b.kind == "turret" and b.think(self, dt):
				turret_shot.emit(b, b.target.chest_pos())
				b.target.take_damage(Build.DAMAGE, null, "turret", "body")
	if combatants.any(func(c): return c.is_human):
		return  # what to spend is for people to decide
	_bot_build_t -= dt
	if _bot_build_t <= 0.0:
		_bot_build_t = 3.0
		var c: Combatant = brains[rng.randi() % brains.size()].c if brains.size() else null
		if c and c.alive and not c.busy:
			_raise(c, "turret" if builds.size() % 3 == 2 else "wall")


## move_and_slide can leave bodies slightly inside each other; push them fully apart.
func _separate() -> void:
	var need := Combatant.RADIUS * 2.0
	for i in combatants.size():
		var a := combatants[i]
		if not a.alive:
			continue
		for j in i:
			var b := combatants[j]
			if not b.alive or absf(a.global_position.y - b.global_position.y) > 1.1:
				continue
			var d := a.global_position - b.global_position
			d.y = 0.0
			var l := d.length()
			if l >= need:
				continue
			var n := d / l if l > 0.001 else Vector3.RIGHT
			a.move_and_collide(n * (need - l) * 0.5)
			d = a.global_position - b.global_position
			d.y = 0.0
			if d.length() < need:
				b.move_and_collide(-n * (need - d.length()))


func can_use(c: Combatant) -> String:
	if state.mode == "zombie":
		return "revive" if c.alive and not c.beast and state.is_live() and c.grounded() and fallen_near(c) else ""
	if not c.alive or state.mode != "bomb" or not state.is_live() or not c.grounded():
		return ""
	if c.team == state.attackers:
		return "plant" if not state.bomb_planted and arena.site_at(c.global_position) != "" else ""
	if state.bomb_planted and c.global_position.distance_to(state.bomb_pos) < 1.8:
		return "defuse"
	return ""


## The fallen team-mate within reach, if any.
func fallen_near(c: Combatant) -> Combatant:
	var best: Combatant = null
	var best_d := REVIVE_REACH
	for o in combatants:
		if o.lies and not o.alive and o.life > 0:
			var d := o.global_position.distance_to(c.global_position)
			if d < best_d:
				best_d = d
				best = o
	return best


## The fallen team-mate this bot should go to.
func to_help(c: Combatant) -> Combatant:
	if state.mode != "zombie" or not state.is_live():
		return null
	for o in combatants:
		if o.lies and not o.alive and _designated(c, o.global_position):
			return o
	return null


func _tick_use(c: Combatant, cmd: UserCmd, dt: float) -> void:
	var what := can_use(c) if cmd.use else ""
	c.busy = what != ""
	c.task = what
	c.task_t = 0.0
	if what == "":
		use_progress.erase(c)
		return
	var before: float = use_progress.get(c, 0.0)
	var total: float = {"plant": MatchState.PLANT_TIME, "defuse": MatchState.DEFUSE_TIME, "revive": REVIVE_TIME}[what]
	use_progress[c] = before + dt / total
	c.task_t = minf(1.0, use_progress[c])
	if what == "revive":
		if int(before * 4.0) != int(use_progress[c] * 4.0) or before == 0.0:
			sound.emit(c, "draw")
	elif int(before * 8.0) != int(use_progress[c] * 8.0):
		sound.emit(c, "keypad")
	if use_progress[c] >= 1.0:
		_finish_use(c, what)


func _finish_use(c: Combatant, what: String) -> void:
	use_progress.erase(c)
	c.busy = false
	if what == "plant":
		bomb_yaw = c.yaw
		c.plants += int(state.plant(c.team, _plant_spot(c), arena.site_at(c.global_position)))
	elif what == "revive":
		var o := fallen_near(c)
		_spawn(o, Transform3D(Basis(Vector3.UP, o.yaw), o.global_position + Vector3.UP * 0.05), 2.0)
		o.hp = REVIVE_HP
		c.defuses += 1
	else:
		c.defuses += int(state.defuse(c.team))


## On the ground in front of the soldier, or closer if something is in the way.
func _plant_spot(c: Combatant) -> Vector3:
	var p := Vector3(c.global_position.x, 0.0, c.global_position.z)
	var fwd := Combatant.dir_from(c.yaw, 0.0)
	var from := p + Vector3.UP * 0.1
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 0.9, Combatant.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var room := 0.9 if hit.is_empty() else from.distance_to(hit.position)
	return p + fwd * clampf(room - 0.2, 0.0, PLANT_REACH)


func _on_shot(c: Combatant, from: Vector3, to: Vector3, normal: Vector3, surface: String) -> void:
	shot.emit(c, from, to, normal, surface)
	if c.beast:
		for b in builds:
			if surface == b.def.surface and b.offset_from(to).length() < 0.08:
				hit_build(b, c.weapon().def.damage)
				return
	if c.weapon().def.kind == "gun":
		_noise(c, 34.0)


func _noise(c: Combatant, radius: float) -> void:
	for b in brains:
		if b.c.team != c.team and b.c.global_position.distance_to(c.global_position) < radius:
			b.hear(c.global_position)


func _on_died(v: Combatant, a: Combatant, weapon: String, zone: String) -> void:
	v.respawn_left = 4.2 if v.beast else RESPAWN_TIME
	if v.beast and a and not a.beast:
		_scavenge(a)
	use_progress.erase(v)
	if v.primary == "z_boss":
		_boss_down()
	state.on_kill(a.team if a else v.team, v.team)
	killed.emit(v, a, weapon, zone)


## Its fall is worth something to everybody still standing.
func _boss_down() -> void:
	state.bosses += 1
	parts += 2
	resupply()


func _on_grenade(c: Combatant, from: Vector3, vel: Vector3) -> void:
	_toss(c, from, vel)


func _toss(c: Combatant, from: Vector3, vel: Vector3) -> void:
	var g := Grenade.new()
	g.thrower = c
	g.velocity = vel
	add_child(g)
	g.global_position = from
	g.reset_physics_interpolation()
	g.exploded.connect(_on_grenade_exploded)
	grenades.append(g)
	grenade_spawned.emit(g)


func _on_grenade_exploded(g: Grenade) -> void:
	grenades.erase(g)
	var def := WeaponDefs.get_def("grenade")
	explosion.emit(g.global_position, false)
	_blast(g.global_position + Vector3.UP * 0.1, def.radius, def.damage, g.thrower, "grenade")
	g.queue_free()


func _blast(pos: Vector3, radius: float, damage: float, by: Combatant, id: String) -> void:
	for c in combatants:
		if not c.alive:
			continue
		var d := c.chest_pos().distance_to(pos)
		if d > radius:
			continue
		if id != "bomb":
			var q := PhysicsRayQueryParameters3D.create(pos, c.chest_pos(), Combatant.LAYER_WORLD)
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				continue
		c.take_damage(damage * (1.0 - pow(d / radius, 1.5)), by, id, "body")


func _on_state_event(kind: String, data: Dictionary) -> void:
	match kind:
		"wave":
			_spawn_t = 1.0
			_special = {8: 2, 9: 1, 10: 1}.get(data.n, 0)
			_boss_due = data.n in MatchState.BOSS_WAVES
		"wave_clear":
			parts = mini(99, parts + wave_parts(state.squad))
			resupply()
			for c in combatants:
				if not c.beast and not c.alive:
					_respawn(c)
		"round_start":
			_pick_site()
			_spawn_all()
		"bomb_exploded":
			explosion.emit(data.pos, true)
			_blast(data.pos + Vector3.UP, 15.0, 400.0, null, "bomb")
		"round_end", "match_over":
			for c in combatants:
				c.busy = false
			use_progress.clear()
	match_event.emit(kind, data)


## The navigation server fills the map in asynchronously after the scene loads.
func nav_ready() -> bool:
	if not _nav_ok and NavigationServer3D.map_get_iteration_id(arena.nav_map) > 0:
		_nav_ok = not NavigationServer3D.map_get_path(arena.nav_map, arena.patrol[0], arena.patrol[4], true).is_empty()
	return _nav_ok


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if NavigationServer3D.map_get_iteration_id(arena.nav_map) == 0:
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(arena.nav_map, from, to, true)


## Below hard, only a few bots may shoot at the player at the same moment. The others
## keep moving and aiming, so being outnumbered is dangerous but not instantly fatal.
func may_fire_at(b: BotBrain, target: Combatant) -> bool:
	if not target.is_human:
		return true
	for k: BotBrain in _pressure.keys():
		if elapsed - _pressure[k] > 0.7 or not k.c.alive:
			_pressure.erase(k)
	if not _pressure.has(b) and _pressure.size() >= _max_pressure:
		return false
	_pressure[b] = elapsed
	return true


## Where a bot should be when it is not fighting.
func bot_goal(b: BotBrain) -> Dictionary:
	if state.mode == "bomb":
		return _bomb_goal(b)
	if state.mode == "zombie":
		return _squad_goal(b)
	if b.goal == Vector3.INF:
		# lean toward the enemy half so teams actually meet
		var toward := 1.0 if state.side_of(b.c.team) == 0 else -1.0
		for i in 6:
			b.goal = arena.patrol[rng.randi() % arena.patrol.size()]
			if b.goal.x * toward > -8.0 and b.goal.distance_to(b.c.global_position) > 6.0:
				break
	return {pos = b.goal, radius = 1.2, wait = 1.2}


## Stay close to the person playing; without one, the squad keeps to the first bot standing.
func _squad_goal(b: BotBrain) -> Dictionary:
	var o := to_help(b.c)
	if o:
		return {pos = o.global_position, radius = 1.2, use = true, urgent = true}
	var lead: Combatant = null
	for c in combatants:
		if not c.beast and c.alive and (lead == null or (c.is_human and not lead.is_human)):
			lead = c
	if lead == null or lead == b.c:
		if b.goal == Vector3.INF:
			b.goal = arena.patrol[rng.randi() % arena.patrol.size()]
		return {pos = b.goal, radius = 1.5, wait = 8.0, hear = 0.0}
	if b.goal == Vector3.INF or b.goal.distance_to(lead.global_position) > 6.0:
		var a := b.role * TAU / maxi(1, state.squad) + rng.randf_range(-0.4, 0.4)
		b.goal = NavigationServer3D.map_get_closest_point(arena.nav_map, lead.global_position + Vector3(cos(a), 0, sin(a)) * rng.randf_range(2.5, 4.5))
	return {pos = b.goal, radius = 1.0, look = b.goal + (b.goal - lead.global_position) * 4.0, wait = 5.0, hear = 0.0}


func _bomb_goal(b: BotBrain) -> Dictionary:
	var c := b.c
	if state.bomb_planted:
		if c.team == state.attackers:
			return _guard(b, state.bomb_pos)
		if _designated(c, state.bomb_pos):
			return {pos = state.bomb_pos, radius = 1.2, use = true, urgent = true}
		return _guard(b, state.bomb_pos)
	if c.team == state.attackers:
		var site: Vector3 = arena.sites[attack_site]
		if _designated(c, site):
			return {pos = site, radius = 1.4, use = true, urgent = false, hear = 0.0}
		var g := _guard(b, site)
		g.hear = 9.0  # stay on the objective
		return g
	# defenders: split between sites, one floats mid
	if b.role == 4:
		return {pos = Vector3(9, 0, 0), radius = 1.5, look = Vector3(-10, 0, 0), wait = 6.0}
	return _guard(b, arena.sites["A" if b.role % 2 == 0 else "B"], true)


## The nearest living bot does the planting/defusing; the rest cover.
func _designated(c: Combatant, pos: Vector3) -> bool:
	var best: Combatant = null
	var best_d := INF
	for b in brains:
		if b.c.team == c.team and b.c.alive:
			var d := b.c.global_position.distance_to(pos) - (4.0 if use_progress.has(b.c) else 0.0)
			if d < best_d:
				best_d = d
				best = b.c
	return best == c


func _guard(b: BotBrain, center: Vector3, face_west := false) -> Dictionary:
	if b.goal == Vector3.INF or b.goal.distance_to(center) > 9.0:
		var a := rng.randf() * TAU
		var p := center + Vector3(cos(a), 0, sin(a)) * rng.randf_range(3.0, 6.0)
		b.goal = NavigationServer3D.map_get_closest_point(arena.nav_map, p)
		if b.goal.y > 0.8:
			b.goal = center
	var look := center + (Vector3(-12, 0, 0) if face_west else (b.goal - center) * 3.0)
	return {pos = b.goal, radius = 1.0, look = look, wait = rng.randf_range(4.0, 7.0), hear = 26.0}
