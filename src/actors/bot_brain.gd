class_name BotBrain
extends RefCounted
## Produces UserCmd from what the soldier could plausibly see and hear.
## Bots obey the same speed, ammo, recoil and spread as the player.

const SKILLS := [
	{react = 0.85, turn = 3.6, error = 6.4, settle = 0.8, head = 0.04, recoil = 0.2, burst = 3, wall = 0.0, dodge = 0.45, name = "쉬움"},
	{react = 0.5, turn = 5.6, error = 3.6, settle = 1.9, head = 0.12, recoil = 0.5, burst = 5, wall = 0.2, dodge = 0.65, name = "보통"},
	{react = 0.27, turn = 9.0, error = 2.0, settle = 3.0, head = 0.32, recoil = 0.8, burst = 9, wall = 0.4, dodge = 0.85, name = "어려움"},
]
const FOV_COS := 0.42
const VIEW_DIST := 70.0
const LANE := 0.95  ## half width kept free in front of the player, metres

var c: Combatant
var game: Node
var skill: Dictionary
var rng := RandomNumberGenerator.new()
var target: Combatant
var goal := Vector3.INF
var role := 0

var _yaw := 0.0
var _pitch := 0.0
var _visible := false
var _seen_for := 0.0
var _lost_for := 99.0
var _last_known := Vector3.ZERO
var _think := 0.0
var _path := PackedVector3Array()
var _path_i := 0
var _repath := 0.0
var _path_goal := Vector3.INF
var _strafe := 1.0
var _strafe_t := 0.0
var _burst_left := 0
var _burst_pause := 0.0
var _err := Vector2.ZERO
var _err_target := Vector2.ZERO
var _err_t := 0.0
var _aim_head := false
var _stuck := 0.0
var _unstick := 0.0
var _unstick_dir := Vector2.ZERO
var _wait := 0.0
var _heard := Vector3.INF
var _heard_t := 0.0
var _nade_t := 5.0
var _nading := false
var _was_alive := false
var _lane_side := 0.0
var _saw := {}  ## attack of the crusher -> noticed in time or not
var _spray := false  ## decided to keep shooting through the cover the target ducked behind


func _init(p_c: Combatant, p_game: Node, level: int, p_seed: int) -> void:
	c = p_c
	game = p_game
	skill = SKILLS[clampi(level, 0, 2)]
	rng.seed = p_seed
	_think = rng.randf() * 0.1  # spread the bots' vision checks over different ticks


func hear(pos: Vector3) -> void:
	if not _visible and c.alive:
		_heard = pos
		_heard_t = 3.0


func _reset() -> void:
	target = null
	_visible = false
	_lost_for = 99.0
	_yaw = c.yaw
	_pitch = 0.0
	_path = PackedVector3Array()
	goal = Vector3.INF
	_heard = Vector3.INF
	_path_goal = Vector3.INF
	_nading = false
	_nade_t = rng.randf_range(4.0, 14.0)
	_wait = 0.0


func make_cmd(dt: float) -> UserCmd:
	var cmd := UserCmd.new()
	if not c.alive:
		_was_alive = false
		return cmd
	if not _was_alive:
		_was_alive = true
		_reset()
	_think -= dt
	if _think <= 0.0:
		_think = 0.1
		_perceive()
	_nade_t -= dt
	_heard_t -= dt
	if _heard_t <= 0.0:
		_heard = Vector3.INF
	if target and not target.alive:
		target = null
		_visible = false
		_lost_for = 99.0
	if _visible:
		_seen_for += dt
		_lost_for = 0.0
		_last_known = target.global_position
	else:
		_seen_for = maxf(0.0, _seen_for - dt * 2.0)
		_lost_for += dt
	_handle_weapons(cmd)
	var first := target != null and _objective_first()
	if _visible and not first:
		_fight(cmd, dt)
	elif not first and _spray and target and _lost_for < 0.9 and _reaches(_last_known + Vector3.UP):
		_shoot_through(cmd, dt)
	else:
		_travel(cmd, dt)
	_clear_lane(cmd)
	if game.state.mode == "zombie":
		_dodge(cmd)
		_hop(cmd)
	cmd.yaw = _yaw
	cmd.pitch = _pitch
	return cmd


func _objective_first() -> bool:
	## Finish an almost-complete plant/defuse instead of turning to fight.
	if c.busy and float(game.use_progress.get(c, 0.0)) > 0.6:
		return true
	# once kneeling beside a team-mate, only something about to strike is a reason to stop
	return game.to_help(c) != null and target.global_position.distance_to(c.global_position) > (3.5 if c.busy else 6.0)


func _perceive() -> void:
	var best: Combatant = null
	var best_score := INF
	var fwd := Combatant.dir_from(_yaw, _pitch)
	for e: Combatant in game.combatants:
		if e.team == c.team or not e.alive:
			continue
		var to := e.chest_pos() - c.eye_pos()
		var d := to.length()
		if d > VIEW_DIST:
			continue
		var in_view := fwd.dot(to / maxf(d, 0.01)) > FOV_COS
		var provoked := e == c.last_attacker and c.time - c.last_hurt_time < 1.2
		if not in_view and not provoked and d > (7.0 if e.beast else 2.0):
			continue
		if not can_see(e):
			continue
		var score := d * (0.6 if e == target else 1.0) * (0.5 if provoked else 1.0)
		if score < best_score:
			best_score = score
			best = e
	if best:
		if best != target:
			target = best
			_seen_for = 0.0
			_aim_head = rng.randf() < skill.head
			_err_target = _random_err()
			_err = _err_target * 1.5
		_visible = true
	else:
		if _visible:
			_spray = _seen_for > float(skill.react) and rng.randf() < float(skill.wall)
		_visible = false
		if c.last_attacker and c.last_attacker.alive and c.time - c.last_hurt_time < 0.3:
			hear(c.last_attacker.global_position)


func can_see(e: Combatant) -> bool:
	var space := c.get_world_3d().direct_space_state
	for p in [e.chest_pos(), e.eye_pos()]:
		var q := PhysicsRayQueryParameters3D.create(c.eye_pos(), p, Combatant.LAYER_WORLD)
		if space.intersect_ray(q).is_empty():
			return true
	return false


## Would a bullet still carry useful damage to this point?
func _reaches(point: Vector3) -> bool:
	var w := c.weapon()
	if w.def.kind != "gun":
		return false
	var from := c.eye_pos()
	var none: Array[RID] = []
	var r := Ballistics.trace(c.get_world_3d().direct_space_state, from, from.direction_to(point), from.distance_to(point), w.def.pierce, none, Combatant.LAYER_WORLD)
	return r.surface == "" and Ballistics.damage_left(r.spent, w.def.pierce) > 0.3


func _shoot_through(cmd: UserCmd, dt: float) -> void:
	var off := _turn_to(_last_known + Vector3.UP, dt, skill.turn, _err)
	if off < 0.12 and c.weapon().can_fire() and game.may_fire_at(self, target):
		cmd.fire = c.weapon().def.auto or not c._prev_fire


func _random_err() -> Vector2:
	return Vector2(rng.randfn(0.0, 1.0), rng.randfn(0.0, 0.6)) * float(skill.error)


func _handle_weapons(cmd: UserCmd) -> void:
	if _nading:
		return
	var w := c.weapon()
	if c.current == 0:
		if w.ammo == 0 and _visible and c.weapons[1].ammo > 0 and c.global_position.distance_to(target.global_position) < 22.0:
			cmd.slot = 1
		elif not _visible and _lost_for > 1.0 and w.ammo < w.def.mag * 0.5:
			cmd.reload = true
		elif w.ammo == 0:
			cmd.reload = true
			if w.reserve == 0:
				cmd.slot = 1
	elif c.current == 1:
		if w.ammo == 0 and w.reserve == 0:
			cmd.slot = 2 if c.weapons[0].reserve + c.weapons[0].ammo == 0 else 0
		elif not _visible and c.weapons[0].reserve + c.weapons[0].ammo > 0:
			cmd.slot = 0
		elif w.ammo == 0:
			cmd.reload = true
	elif c.current == 3:
		cmd.slot = 0


func _turn_to(point: Vector3, dt: float, rate: float, err := Vector2.ZERO) -> float:
	var d := point - c.eye_pos()
	var ty := atan2(-d.x, -d.z) + deg_to_rad(err.x)
	var tp := atan2(d.y, Vector2(d.x, d.z).length()) + deg_to_rad(err.y)
	var dy := wrapf(ty - _yaw, -PI, PI)
	var dp := tp - _pitch
	var k := 1.0 - exp(-rate * 1.6 * dt)
	var cap := rate * dt
	_yaw = wrapf(_yaw + clampf(dy * k, -cap, cap), -PI, PI)
	_pitch = clampf(_pitch + clampf(dp * k, -cap, cap), -1.4, 1.4)
	return Vector2(dy, dp).length()


func _fight(cmd: UserCmd, dt: float) -> void:
	var dist := c.global_position.distance_to(target.global_position)
	_err_t -= dt
	if _err_t <= 0.0:
		_err_t = rng.randf_range(0.25, 0.55)
		_err_target = _random_err() / (1.0 + _seen_for * float(skill.settle))
	_err = _err.lerp(_err_target, 1.0 - exp(-6.0 * dt))
	var point := target.eye_pos() if _aim_head else target.chest_pos() + Vector3.DOWN * 0.15
	var comp := Vector2(-c.punch.x, -c.punch.y) * float(skill.recoil)
	var off := _turn_to(point, dt, skill.turn, _err * clampf(dist / 14.0, 0.5, 1.2) + comp)
	var sniper := c.weapon().def.has("scope_fov")
	if sniper and dist > 7.0 and not c.scoped and c.weapon().can_fire():
		cmd.aim = not c._prev_aim
	# movement: strafe, close in or back off
	_strafe_t -= dt
	if _strafe_t <= 0.0:
		_strafe_t = rng.randf_range(0.35, 1.0)
		_strafe = [-1.0, 1.0, 0.0][rng.randi() % 3]
		if dist < 11.0 and skill.head > 0.1 and _seen_for > float(skill.react) and rng.randf() < 0.1:
			cmd.jump = true  # occasional jump shot
	var fwd := 0.0
	if target.beast and dist < (7.0 if target.stunt != Combatant.Stunt.STUN else 3.0):
		fwd = -1.0  # keep out of reach of the claws
	elif dist < 4.0 and c.current != 2:
		fwd = -0.6
	elif c.current == 2:
		fwd = 1.0
	elif c.weapon().id == "smg" and dist > 12.0:
		fwd = 0.8
	elif c.weapon().id == "shotgun" and dist > 5.0:
		fwd = 1.0
	cmd.move = Vector2(_strafe, fwd)
	if sniper or (dist > 24.0 and c.weapon().id != "shotgun"):
		cmd.move *= 0.3 if c.scoped else 0.6
		if _seen_for > 3.5 and not sniper:
			cmd.move = Vector2(_strafe * 0.5, 0.9)  # break long-range stalemates
		elif _seen_for > 6.0:
			cmd.move = Vector2(1.0 if role % 2 == 0 else -1.0, 0.3)
		elif dist > 24.0 and _seen_for > 0.4:
			cmd.move = Vector2.ZERO
			cmd.crouch = true
	# trigger discipline
	_burst_pause -= dt
	if _seen_for < float(skill.react) or _burst_pause > 0.0:
		return
	if sniper and dist > 7.0 and not c.scoped:
		return
	if c.current == 2:
		cmd.fire = dist < 2.0
		return
	var tol := deg_to_rad(float(skill.error)) + atan2(0.35, dist)
	if off < tol and game.may_fire_at(self, target):
		if _burst_left <= 0:
			_burst_left = int(skill.burst) + rng.randi_range(-1, 3) if dist > 9.0 else 14
		if c.weapon().def.auto:
			cmd.fire = true
			if c.weapon().can_fire():
				_burst_left -= 1
		else:
			cmd.fire = c.weapon().can_fire() and not c._prev_fire
			if cmd.fire:
				_burst_left -= 1
				_burst_pause = 0.12
		if _burst_left <= 0:
			_burst_pause = rng.randf_range(0.18, 0.42)


func _travel(cmd: UserCmd, dt: float) -> void:
	var plan: Dictionary = game.bot_goal(self)
	var dest: Vector3 = plan.pos
	var hunting := false
	if not plan.get("urgent", false):
		if target and _lost_for < 4.0:
			dest = _last_known
			hunting = true
		elif _heard != Vector3.INF and c.global_position.distance_to(_heard) < float(plan.get("hear", 34.0)):
			dest = _heard
			hunting = true
	if game.to_help(c) == null and _try_grenade(cmd, dt):
		return
	var here := c.global_position
	var arrived := Vector2(here.x - dest.x, here.z - dest.z).length() < float(plan.get("radius", 1.2)) and absf(here.y - dest.y) < 1.5
	if arrived:
		if hunting:
			_lost_for = 99.0
			_heard = Vector3.INF
		elif plan.get("use", false):
			cmd.use = true
			cmd.crouch = true
			_turn_to(here + Combatant.dir_from(_yaw, 0.0) * 2.0 + Vector3.UP * 0.4, dt, 3.0)
			return
		_wait += dt
		var look: Vector3 = plan.get("look", Vector3.INF)
		if look == Vector3.INF:
			look = here + Combatant.dir_from(_yaw + 0.8, 0.0) * 5.0
		else:
			look += Vector3(sin(c.time * 0.7 + role) * 4.0, 0, cos(c.time * 0.5 + role) * 4.0)
		look.y = c.eye_pos().y
		_turn_to(look, dt, 2.0)
		if _wait > float(plan.get("wait", 1.0)):
			_wait = 0.0
			goal = Vector3.INF
		return
	_follow(cmd, dest, dt, hunting)


func _follow(cmd: UserCmd, dest: Vector3, dt: float, hunting: bool) -> void:
	_repath -= dt
	if _path.is_empty() or _repath <= 0.0 or _path_goal.distance_to(dest) > 1.0:
		_repath = rng.randf_range(1.0, 1.6)
		_path_goal = dest
		_path = game.find_path(c.global_position, dest)
		_path_i = 1 if _path.size() > 1 else 0
	if _path.is_empty():
		goal = Vector3.INF
		return
	var here := c.global_position
	while _path_i < _path.size() - 1 and Vector2(_path[_path_i].x - here.x, _path[_path_i].z - here.z).length() < 0.6:
		_path_i += 1
	var wp := _path[_path_i]
	var d := Vector3(wp.x - here.x, 0, wp.z - here.z)
	if d.length() < 0.35 and _path_i == _path.size() - 1:
		goal = Vector3.INF
		_lost_for = 99.0
		_heard = Vector3.INF
		return
	var look := wp + d.normalized() * 3.0
	if _path_i < _path.size() - 1 and d.length() < 3.0:
		look = _path[_path_i + 1]
	if hunting and here.distance_to(dest) < 14.0:
		look = dest
	look.y = here.y + 1.45
	if Vector2(look.x - here.x, look.z - here.z).length() > 0.5:
		_turn_to(look, dt, 5.0)
	var local := Basis(Vector3.UP, _yaw).inverse() * d.normalized()
	cmd.move = (Vector2(local.x, -local.z) + _avoid()).limit_length(1.0)
	if hunting and here.distance_to(dest) < 9.0:
		cmd.walk = true
	# stuck recovery
	if not c.frozen and Vector2(c.velocity.x, c.velocity.z).length() < 0.6:
		_stuck += dt
	else:
		_stuck = maxf(0.0, _stuck - dt * 2.0)
	if _stuck > 0.6:
		_stuck = 0.0
		_unstick = 0.45
		_unstick_dir = Vector2.from_angle(rng.randf() * TAU)
		_repath = 0.0
		cmd.jump = true
	if _unstick > 0.0:
		_unstick -= dt
		cmd.move = _unstick_dir


## Jump over the shock wave, step out of the way of a charge. Not every bot is quick enough.
func _dodge(cmd: UserCmd) -> void:
	for k: Dictionary in game.rings:
		var d := c.global_position - (k.pos as Vector3)
		d.y = 0.0
		var ahead := d.length() - float(k.r)
		if ahead > 0.3 and ahead < 2.2 and _notices(k.pos):
			cmd.use = false
			cmd.crouch = false
			cmd.jump = true
	var b: Combatant = game.boss()
	if b == null or not (b.stunt == Combatant.Stunt.RUSH or b.stunt == Combatant.Stunt.WIND and b.stunt_t > 0.45):
		return
	var fwd := Combatant.dir_from(b.yaw, 0.0)
	var right := fwd.cross(Vector3.UP)
	var to := c.global_position - b.global_position
	var off := to.dot(right)
	if to.dot(fwd) < 0.0 or to.dot(fwd) > 15.0 or absf(off) > 1.7 or not _notices(b.life * 100 + int(b.hp)):
		return
	var out := Basis(Vector3.UP, _yaw).inverse() * (right * (1.0 if off >= 0.0 else -1.0))
	cmd.use = false
	cmd.crouch = false
	cmd.move = Vector2(out.x, -out.z)


## Over a barricade in the way, as people do.
func _hop(cmd: UserCmd) -> void:
	if game.builds.is_empty() or cmd.move.length() < 0.2 or cmd.use:
		return
	var way := Basis(Vector3.UP, _yaw) * Vector3(cmd.move.x, 0, -cmd.move.y)
	if game.build_ahead(c, way.normalized(), 0.8):
		cmd.jump = true
		cmd.crouch = false
		cmd.walk = false


func _notices(what: Variant) -> bool:
	if not _saw.has(what):
		if _saw.size() > 20:
			_saw.clear()
		_saw[what] = rng.randf() < float(skill.dodge)
	return _saw[what]


## Never stand in front of the player's gun: step out to the nearer side.
func _clear_lane(cmd: UserCmd) -> void:
	var h: Combatant = game.human
	if h == null or h == c or h.team != c.team or not h.alive or c.frozen or c.busy or cmd.use:
		return
	var aim := Combatant.dir_from(h.yaw, 0.0)
	var d := c.global_position - h.global_position
	if absf(d.y) > 1.2:
		return
	d.y = 0.0
	var ahead := d.dot(aim)
	var right := aim.cross(Vector3.UP)
	var off := d.dot(right)
	if ahead < 0.3 or ahead > 8.0 or absf(off) > LANE:
		_lane_side = 0.0
		return
	if _lane_side == 0.0:
		_lane_side = 1.0 if off >= 0.0 else -1.0
		# a wall right beside us: leave by the other side
		var q := PhysicsRayQueryParameters3D.create(c.chest_pos(), c.chest_pos() + right * _lane_side * 1.2, Combatant.LAYER_WORLD)
		if not c.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			_lane_side *= -1.0
	var local := Basis(Vector3.UP, _yaw).inverse() * (right * _lane_side)
	cmd.move = (cmd.move * 0.5 + Vector2(local.x, -local.z)).limit_length(1.0)
	cmd.crouch = false
	cmd.walk = false


## Steer around nearby soldiers, consistently to one side, so doorways do not jam.
func _avoid() -> Vector2:
	var push := Vector3.ZERO
	for o: Combatant in game.combatants:
		if o == c or not o.alive:
			continue
		var d := c.global_position - o.global_position
		d.y = 0.0
		var l := d.length()
		if l < 1.3 and l > 0.01:
			var n := d / l
			push += (n + n.cross(Vector3.UP) * 0.8) * (1.3 - l)
	var local := Basis(Vector3.UP, _yaw).inverse() * push
	return Vector2(local.x, -local.z) * 0.9


func _try_grenade(cmd: UserCmd, dt: float) -> bool:
	if c.weapons[3].ammo == 0 or c.frozen:
		_nading = false
		return false
	if not _nading:
		if _nade_t > 0.0 or not target or _lost_for < 0.3 or _lost_for > 3.5:
			return false
		var d := c.global_position.distance_to(_last_known)
		if d < 8.0 or d > 20.0:
			return false
		_nade_t = rng.randf_range(12.0, 25.0)
		if rng.randf() > 0.8:
			return false
		_nading = true
	if _lost_for > 5.0:
		_nading = false
		return false
	if c.current != 3:
		cmd.slot = 3
		return true
	var dist := c.global_position.distance_to(_last_known)
	var s := clampf(dist * 0.8 * Grenade.GRAVITY / pow(Grenade.THROW_SPEED, 2), 0.0, 0.95)
	var up := tan(0.5 * asin(s)) * dist
	var off := _turn_to(Vector3(_last_known.x, c.eye_pos().y + up, _last_known.z), dt, 8.0)
	if c.throw_t >= 0.0:
		cmd.fire = c.throw_t < Combatant.THROW_WINDUP or off > 0.06
	elif off < 0.2 and c.draw_left <= 0.0:
		cmd.fire = not c._prev_fire
	return true
