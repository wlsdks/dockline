class_name BossMoves
extends RefCounted
## What the crusher does besides clawing. Every attack is announced by the body first and
## has an answer: step out of the charge, jump over the shock wave, and shoot while it is
## dazed from running into a wall.

const ROAR_TIME := 1.7
const WIND_TIME := 1.05
const RUSH_TIME := 1.5
const RUSH_DAMAGE := 38.0
const STUN_TIME := 3.4
const SLAM_AT := 0.9  ## fists reach the ground
const SLAM_TIME := 1.6
const HELPERS := 4

var c: Combatant
var game: Game
var rng: RandomNumberGenerator
var angry := false
var _rush_wait := 3.0
var _slam_wait := 5.0
var _again := false  ## angry: a second charge right after the first
var _struck := {}
var _aim := 0.0


func _init(p_c: Combatant, p_game: Game, p_rng: RandomNumberGenerator) -> void:
	c = p_c
	game = p_game
	rng = p_rng
	_begin(Combatant.Stunt.ROAR)


func _begin(what: int) -> void:
	c.stunt = what
	c.stunt_t = 0.0
	c.throw_t = -1.0
	_struck.clear()


func _end() -> void:
	c.stunt = Combatant.Stunt.NONE
	c.stunt_t = 0.0


## True while a move is under way and decides everything in cmd.
func think(cmd: UserCmd, dt: float, brain: ZombieBrain) -> bool:
	_rush_wait -= dt
	_slam_wait -= dt
	c.stunt_t += dt
	var t := c.stunt_t
	var quick := 0.8 if angry else 1.0
	match c.stunt:
		Combatant.Stunt.NONE:
			return _choose(brain)
		Combatant.Stunt.ROAR:
			if t >= ROAR_TIME:
				_end()
		Combatant.Stunt.WIND:
			if brain.target and t < WIND_TIME * quick * 0.7:  # then the line is fixed
				brain._turn_to(brain.target.chest_pos(), dt, 7.0)
			_aim = brain._yaw
			if t >= WIND_TIME * quick:
				_begin(Combatant.Stunt.RUSH)
		Combatant.Stunt.RUSH:
			brain._yaw = _aim
			cmd.move = Vector2(0, 1)
			_trample()
			var speed := Vector2(c.velocity.x, c.velocity.z).length()
			if t > 0.25 and speed < Combatant.RUSH_SPEED * 0.55:
				if _at_wall():
					_again = false
					_rush_wait = 6.0 * quick
					_begin(Combatant.Stunt.STUN)
				else:
					_finish_rush(quick)
			elif t >= RUSH_TIME:
				_finish_rush(quick)
		Combatant.Stunt.STUN:
			if t >= STUN_TIME:
				_end()
		Combatant.Stunt.SLAM:
			if brain.target and t < SLAM_AT * 0.75:
				brain._turn_to(brain.target.chest_pos(), dt, 7.0)
			if t >= SLAM_AT and t - dt < SLAM_AT:
				game.slam(c)
			if t >= SLAM_TIME:
				_slam_wait = 7.5 * quick
				_end()
	return c.stunt != Combatant.Stunt.NONE


func _choose(brain: ZombieBrain) -> bool:
	if not angry and c.hp <= 50.0:
		angry = true
		_rush_wait = 0.5
		_begin(Combatant.Stunt.ROAR)
		game.call_help(HELPERS)
		return true
	if c.throw_t >= 0.0 or brain.target == null or not brain._sees or not c.grounded():
		return false
	var d := brain.target.global_position - c.global_position
	if absf(d.y) > 1.2:
		return false
	d.y = 0.0
	if d.length() < 5.5 and _slam_wait <= 0.0:
		_begin(Combatant.Stunt.SLAM)
		return true
	if (_rush_wait <= 0.0 or _again) and d.length() > 4.0 and d.length() < 17.0 and _clear(d):
		_again = angry and not _again
		_begin(Combatant.Stunt.WIND)
		return true
	return false


func _finish_rush(quick: float) -> void:
	_rush_wait = 6.0 * quick
	_end()


## Wide enough a path for the shoulders, all the way to the target.
func _clear(d: Vector3) -> bool:
	var space := c.get_world_3d().direct_space_state
	var through: Array[RID] = []  # barricades do not stop it
	for b in game.builds:
		through.append(b.get_rid())
	var side := d.normalized().cross(Vector3.UP) * 0.42
	for off in [side, -side]:
		for h in [0.45, 1.5]:
			var from: Vector3 = c.global_position + off + Vector3.UP * h
			var q := PhysicsRayQueryParameters3D.create(from, from + d, Combatant.LAYER_WORLD, through)
			if not space.intersect_ray(q).is_empty():
				return false
	return true


func _at_wall() -> bool:
	var ahead := Combatant.dir_from(_aim, 0.0)
	var space := c.get_world_3d().direct_space_state
	for h in [0.4, 1.0, 1.6]:
		var from: Vector3 = c.global_position + Vector3.UP * h
		var q := PhysicsRayQueryParameters3D.create(from, from + ahead * 1.1, Combatant.LAYER_WORLD)
		if not space.intersect_ray(q).is_empty():
			return true
	return false


## Whoever stands in the way is thrown aside; survivors are hurt once per charge.
func _trample() -> void:
	var ahead := Combatant.dir_from(_aim, 0.0)
	var right := ahead.cross(Vector3.UP)
	for b in game.builds.duplicate():
		var to: Vector3 = b.offset_from(c.global_position)
		if to.length() < 1.0 and to.dot(ahead) > -0.2:
			game.hit_build(b, 9999.0)
	for o in game.combatants:
		if o == c or not o.alive or _struck.has(o):
			continue
		var d := o.global_position - c.global_position
		if absf(d.y) > 1.3:
			continue
		d.y = 0.0
		if d.length() > 1.7 or d.dot(ahead) < -0.3 or absf(d.dot(right)) > 1.15:
			continue
		_struck[o] = true
		var out := right * (1.0 if d.dot(right) >= 0.0 else -1.0)
		game.shove(o, out * 6.5 + ahead * 3.0 + Vector3.UP * 3.2)
		if not o.beast:
			o.take_damage(RUSH_DAMAGE * game.boss_power(), c, "z_boss", "body")
