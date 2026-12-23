class_name ZombieBrain
extends BotBrain
## Walks to the nearest survivor and claws at them. No tricks: the danger is in numbers.

const REACH := 1.5

var _sees := false
var _to := Vector3.INF
var _moves: BossMoves  ## only the crusher has any


func make_cmd(dt: float) -> UserCmd:
	var cmd := UserCmd.new()
	if not c.alive:
		_was_alive = false
		return cmd
	if not _was_alive:
		_was_alive = true
		_reset()
		_to = Vector3.INF
		_moves = BossMoves.new(c, game, rng) if c.primary == "z_boss" else null
	_think -= dt
	if _think <= 0.0 or (target and not target.alive):
		_think = rng.randf_range(0.25, 0.45)
		_choose()
	if _moves and _moves.think(cmd, dt, self):
		cmd.yaw = _yaw
		cmd.pitch = _pitch
		return cmd
	cmd.yaw = _yaw
	var facing := Vector2(_yaw, _pitch)
	if target == null:
		return cmd
	var d := target.global_position - c.global_position
	var up := d.y
	d.y = 0.0
	var dist := d.length()
	if _sees and dist < (REACH if _moves == null else 2.5) and absf(up) < 1.7:
		_turn_to(target.chest_pos(), dt, 8.0)
		cmd.fire = true
		if dist > (0.95 if _moves == null else 1.7):
			_walk(cmd, d)
	elif _sees and dist < 7.0 and absf(up) < 0.6:
		_turn_to(target.chest_pos(), dt, 6.0)
		_walk(cmd, d)
	else:
		_follow(cmd, _to, dt, false)
		if up > 0.5 and dist < 2.6:  # they climbed something: climb after them
			_turn_to(target.chest_pos(), dt, 6.0)
			_walk(cmd, d)
			cmd.jump = rng.randf() < 0.05
	if not (_sees and dist < REACH and absf(up) < 1.7):
		_break_through(cmd, dt, facing)
	cmd.yaw = _yaw
	cmd.pitch = _pitch
	return cmd


## Whatever the squad has put in the way gets clawed down.
func _break_through(cmd: UserCmd, dt: float, facing: Vector2) -> void:
	if game.builds.is_empty():
		return
	var way := Basis(Vector3.UP, _yaw) * Vector3(cmd.move.x, 0, -cmd.move.y)
	var b: Build = game.build_ahead(c, way.normalized(), 0.75) if way.length() > 0.1 else null
	if b == null:
		return
	var at := c.global_position + b.offset_from(c.global_position)
	_yaw = facing.x  # forget the turn towards the survivor behind it
	_pitch = facing.y
	_turn_to(Vector3(at.x, b.global_position.y + 0.4, at.z) + (b.global_position - at).normalized() * 0.1, dt, 8.0)
	cmd.fire = true
	cmd.jump = false
	cmd.move = Vector2.ZERO
	_stuck = 0.0


func _walk(cmd: UserCmd, d: Vector3) -> void:
	var local := Basis(Vector3.UP, _yaw).inverse() * d.normalized()
	cmd.move = (Vector2(local.x, -local.z) + _avoid()).limit_length(1.0)


func _choose() -> void:
	var best := INF
	var was := target
	target = null
	for e: Combatant in game.combatants:
		if e.team == c.team or not e.alive:
			continue
		var d := e.global_position.distance_to(c.global_position) * (0.7 if e == was else 1.0)
		if d < best:
			best = d
			target = e
	if target:
		_sees = best < 12.0 and can_see(target)
		if _to.distance_to(target.global_position) > 0.8:
			_to = target.global_position
