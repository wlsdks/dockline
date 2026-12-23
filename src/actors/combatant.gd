class_name Combatant
extends CharacterBody3D
## A soldier. Driven only by UserCmd through step(); reports through signals.

signal shot(c: Combatant, from: Vector3, to: Vector3, normal: Vector3, surface: String)
signal pellet(c: Combatant, to: Vector3, normal: Vector3, surface: String)  ## the rest of a shell
signal pierced(c: Combatant, pos: Vector3, normal: Vector3, surface: String)
signal hurt(victim: Combatant, attacker: Combatant, amount: float, zone: String)
signal died(victim: Combatant, attacker: Combatant, weapon: String, zone: String)
signal grenade_thrown(c: Combatant, from: Vector3, vel: Vector3)
signal sound(c: Combatant, kind: String)

const LAYER_WORLD := 1
const LAYER_BODY := 2
const LAYER_HITBOX := 4
const RUN_SPEED := 5.8
const WALK_SPEED := 2.9
const CROUCH_SPEED := 2.4
const JUMP_SPEED := 5.3
const GRAVITY := 15.0
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const RADIUS := 0.35
const RUSH_SPEED := 9.2  ## the crusher's charge
const STUN_FACTOR := 2.0  ## damage it takes while dazed

enum Stunt { NONE, ROAR, WIND, RUSH, STUN, SLAM }
const THROW_WINDUP := 0.34  ## pin out and arm back before a grenade can leave the hand

var display_name := ""
var team := 0
var is_human := false
var hp := 100.0
var alive := false
var protect_left := 0.0
var respawn_left := 0.0
var skin := "skin_plain"
var title := ""
var seat := 0  ## network play: who sits here, 0 = bot
var life := 0  ## counts spawns, so late packets about an earlier life can be told apart
var puppet := false  ## moved by the network instead of step()
var puppet_floor := true
var judge := true  ## false on guests: only the host decides damage
var rewind := Callable()  ## host only: puts enemies where a guest saw them, then back
var shots_fired := 0
var shots_hit := 0
var damage_done := 0.0
var plants := 0
var defuses := 0  ## zombie mode: team-mates picked up
var lies := false  ## zombie mode: a fallen survivor stays where they fell until helped up
var weapon_kills := {}
var kills := 0
var deaths := 0
var assists := 0
var headshots := 0
var streak := 0
var best_streak := 0
var damage_from := {}  ## Combatant -> damage dealt to us this life
var yaw := 0.0
var pitch := 0.0
var punch := Vector2.ZERO  ## recoil offset, degrees (yaw, pitch)
var crouch_amount := 0.0
var scoped := false
var primary := "rifle"
var weapons: Array[WeaponState] = []
var current := 0
var draw_left := 0.0
var frozen := false
var busy := false  ## planting or defusing
var task := ""  ## "plant", "defuse" or "revive" while busy
var task_t := 0.0  ## 0..1
var throw_t := -1.0  ## seconds since the grenade was primed, -1 = not primed
var last_attacker: Combatant
var last_hurt_time := -100.0
var hurt_through_wall := false  ## the latest hit had gone through cover
var time := 0.0
var building := 0  ## index into Build.KINDS while choosing a spot; weapons are down
var build_held := false
var beast := false  ## one of the infected: claws instead of weapons
var tough := 1.0  ## divides damage taken, so health always runs from 0 to 100
var bulk := 1.0  ## size of the body, and of what bullets can hit
var stunt := Stunt.NONE  ## what the crusher is in the middle of
var stunt_t := 0.0
var air_at := -9.0  ## last time both feet were off the ground
var rng := RandomNumberGenerator.new()

var _capsule := CapsuleShape3D.new()
var _collider := CollisionShape3D.new()
var _hit := {}
var _hit_rids: Array[RID] = []
var _prev_fire := false
var _prev_aim := false
var _step_dist := 0.0
var _was_on_floor := true
var _land_left := 0.0


func _init() -> void:
	collision_layer = LAYER_BODY
	collision_mask = LAYER_WORLD | LAYER_BODY  # soldiers never overlap
	floor_snap_length = 0.35
	_capsule.radius = RADIUS
	_capsule.height = STAND_HEIGHT
	_collider.shape = _capsule
	_collider.position.y = STAND_HEIGHT / 2.0
	add_child(_collider)
	_add_hitbox("head", SphereShape3D.new())
	_add_hitbox("body", BoxShape3D.new())
	_add_hitbox("legs", BoxShape3D.new())
	_hit.head.shape.radius = 0.17
	_hit.body.shape.size = Vector3(0.58, 0.68, 0.4)
	_update_height()


func _add_hitbox(zone: String, shape: Shape3D) -> void:
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = 0
	a.monitoring = false
	a.set_meta("zone", zone)
	a.set_meta("who", self)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	a.add_child(cs)
	add_child(a)
	_hit[zone] = {area = a, shape = shape}
	_hit_rids.append(a.get_rid())


## Standing on something, whoever is moving this soldier.
func grounded() -> bool:
	return puppet_floor if puppet else is_on_floor()


## Places the hitboxes for ray tests in this very tick, without moving the soldier.
func place_hitboxes(pos: Vector3, p_yaw: float, crouch: float) -> void:
	var b := Basis(Vector3.UP, p_yaw)
	var h := lerpf(STAND_HEIGHT, CROUCH_HEIGHT, crouch)
	for e in [["head", Vector3(0, h - 0.16, -0.04)], ["body", Vector3(0, h - 0.66, 0)], ["legs", Vector3(0, maxf(0.2, h - 1.0) / 2.0, 0)]]:
		PhysicsServer3D.area_set_transform(_hit[e[0]].area.get_rid(), Transform3D(b, pos + b * e[1] * bulk))


func weapon() -> WeaponState:
	return weapons[current]


func eye_height() -> float:
	return lerpf(1.62, 1.05, crouch_amount)


func eye_pos() -> Vector3:
	return global_position + Vector3.UP * eye_height()


func chest_pos() -> Vector3:
	return global_position + Vector3.UP * lerpf(1.15, 0.75, crouch_amount)


static func dir_from(p_yaw: float, p_pitch: float) -> Vector3:
	return Vector3(-sin(p_yaw) * cos(p_pitch), sin(p_pitch), -cos(p_yaw) * cos(p_pitch))


func look_dir() -> Vector3:
	return dir_from(yaw + deg_to_rad(punch.x), pitch + deg_to_rad(punch.y))


func spawn(pos: Vector3, p_yaw: float, protection: float) -> void:
	global_position = pos
	yaw = p_yaw
	pitch = 0.0
	rotation.y = yaw
	velocity = Vector3.ZERO
	hp = 100.0
	alive = true
	life = (life + 1) % 256
	punch = Vector2.ZERO
	crouch_amount = 0.0
	scoped = false
	busy = false
	throw_t = -1.0
	building = 0
	stunt = Stunt.NONE
	stunt_t = 0.0
	air_at = -9.0
	protect_left = protection
	last_attacker = null
	damage_from.clear()
	last_hurt_time = -100.0
	weapons.clear()
	beast = WeaponDefs.CLAWS.has(primary)
	bulk = WeaponDefs.CLAWS[primary].size if beast else 1.0
	for id in WeaponDefs.loadout(primary):
		weapons.append(WeaponState.new(id))
	current = 0
	draw_left = weapon().def.draw
	_set_solid(true)
	_update_height()
	reset_physics_interpolation()


func _set_solid(on: bool) -> void:
	collision_layer = LAYER_BODY if on else 0
	for z in _hit:
		_hit[z].area.collision_layer = LAYER_HITBOX if on else 0


func _update_height() -> void:
	var h := lerpf(STAND_HEIGHT, CROUCH_HEIGHT, crouch_amount)
	_capsule.height = h
	_collider.position.y = h / 2.0
	_hit.head.shape.radius = 0.17 * bulk
	_hit.body.shape.size = Vector3(0.58, 0.68, 0.4) * bulk
	_hit.head.area.position = Vector3(0, h - 0.16, -0.04) * bulk
	_hit.body.area.position = Vector3(0, h - 0.66, 0) * bulk
	var legs := h - 1.0
	_hit.legs.shape.size = Vector3(0.46, maxf(0.2, legs), 0.36) * bulk
	_hit.legs.area.position = Vector3(0, maxf(0.2, legs) / 2.0, 0) * bulk


func step(cmd: UserCmd, dt: float) -> void:
	time += dt
	if not alive:
		return
	protect_left = maxf(0.0, protect_left - dt)
	yaw = wrapf(cmd.yaw, -PI, PI)
	pitch = clampf(cmd.pitch, -1.5, 1.5)
	punch.y -= clampf(cmd.absorb, 0.0, maxf(0.0, punch.y))
	rotation.y = yaw
	_move(cmd, dt)
	if cmd.seq >= 0:
		rng.seed = cmd.seq * 7919 + life
	_weapons(cmd, dt)
	_prev_fire = cmd.fire
	_prev_aim = cmd.aim


func _move(cmd: UserCmd, dt: float) -> void:
	var want_crouch := cmd.crouch or busy
	if not want_crouch and crouch_amount > 0.0 and not _has_headroom():
		want_crouch = true
	var prev := crouch_amount
	crouch_amount = move_toward(crouch_amount, 1.0 if want_crouch else 0.0, dt * 7.0)
	if crouch_amount != prev:
		_update_height()
	var wish := Vector3.ZERO
	if not frozen and not busy:
		var m := cmd.move.limit_length(1.0)
		wish = Basis(Vector3.UP, yaw) * Vector3(m.x, 0, -m.y)
	var speed := RUN_SPEED * float(weapon().def.speed)
	if crouch_amount > 0.5:
		speed = CROUCH_SPEED
	elif cmd.walk or scoped:
		speed = WALK_SPEED
	if throw_t >= 0.0 and weapon().def.has("windup"):
		speed *= 0.4
	_land_left -= dt
	if _land_left > 0.0 and is_on_floor():
		speed *= 0.72  # landing costs momentum, so hopping is not free speed
	if time - last_hurt_time < 0.2 and primary != "z_boss":
		speed *= 0.8
	if stunt != Stunt.NONE:
		speed = RUSH_SPEED if stunt == Stunt.RUSH else 0.0
	var flat := Vector3(velocity.x, 0, velocity.z)
	var accel := 12.0
	if is_on_floor():
		# stopping and reversing are crisper than starting
		accel = 78.0 if wish.dot(flat) <= 0.0 else 55.0
	if is_on_floor() or wish != Vector3.ZERO:
		flat = flat.move_toward(wish * speed, accel * dt)
	velocity.x = flat.x
	velocity.z = flat.z
	if is_on_floor():
		if cmd.jump and not frozen and not busy:
			velocity.y = JUMP_SPEED
			sound.emit(self, "jump")
	else:
		velocity.y -= GRAVITY * dt
	var fall := velocity.y
	move_and_slide()
	if is_on_floor():
		if not _was_on_floor and fall < -4.0:
			_land_left = 0.22
			sound.emit(self, "land")
		_step_dist += Vector2(velocity.x, velocity.z).length() * dt
		if _step_dist > 2.3:
			_step_dist = 0.0
			if Vector2(velocity.x, velocity.z).length() > 3.6:
				sound.emit(self, "step")
	_was_on_floor = is_on_floor()
	if not _was_on_floor:
		air_at = time


func _has_headroom() -> bool:
	var from := global_position + Vector3.UP * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, global_position + Vector3.UP * (STAND_HEIGHT + 0.05), LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _weapons(cmd: UserCmd, dt: float) -> void:
	draw_left = maxf(0.0, draw_left - dt)
	var w := weapon()
	var before := w.reload_left
	w.tick(dt)
	if before > 0.0:
		if w.def.has("shells"):
			if before > w.def.reload * 0.24 and w.reload_left <= w.def.reload * 0.24:
				sound.emit(self, "shell")
		else:
			_reload_sounds(before / float(w.def.reload), w.reload_left / float(w.def.reload))
	for e in w.def.get("works", []):  # the action worked by hand after a shot
		if w.since_shot >= e[0] and w.since_shot - dt < e[0]:
			sound.emit(self, e[1])
	punch = punch.move_toward(Vector2.ZERO, dt * (4.0 + punch.length() * 5.0) * (1.0 if w.since_shot > 0.12 else 0.25))
	if cmd.slot >= 0 and cmd.slot < weapons.size() and cmd.slot != current:
		_switch(cmd.slot)
		return
	if busy:
		throw_t = -1.0
		scoped = false
		return
	if cmd.aim and not _prev_aim and w.def.has("scope_fov") and w.reload_left <= 0.0 and draw_left <= 0.0:
		scoped = not scoped
		sound.emit(self, "scope")
	if cmd.reload and w.start_reload():
		scoped = false
	if frozen or draw_left > 0.0:
		return
	if w.def.kind == "grenade":
		_prime(cmd, w, dt)
		return
	if w.def.has("windup"):
		_claw(cmd, w, dt)
		return
	if cmd.fire and (w.def.auto or not _prev_fire):
		if w.fire():
			protect_left = 0.0
			_fire(w)
		elif w.def.kind == "gun" and w.ammo == 0 and w.reload_left <= 0.0:
			if w.start_reload():
				scoped = false
			elif not _prev_fire:
				sound.emit(self, "empty")


## Press to pull the pin and draw the arm back, release to throw.
func _prime(cmd: UserCmd, w: WeaponState, dt: float) -> void:
	if throw_t < 0.0:
		if cmd.fire and not _prev_fire and w.can_fire():
			throw_t = 0.0
			sound.emit(self, "pin")
	else:
		throw_t += dt
		if throw_t >= THROW_WINDUP and not cmd.fire and w.fire():
			throw_t = -1.0
			protect_left = 0.0
			_fire(w)
	if w.ammo == 0 and w.cooldown <= 0.3:
		_switch(0)


## Arms go up first, so whoever is about to be hit can still step back.
func _claw(cmd: UserCmd, w: WeaponState, dt: float) -> void:
	if throw_t < 0.0:
		if cmd.fire and w.can_fire():
			throw_t = 0.0
			sound.emit(self, "snarl")
		return
	throw_t += dt
	if throw_t >= w.def.windup:
		throw_t = -1.0
		w.fire()
		_fire(w)


## Heard when the hands do it: magazine out, magazine in, action closed.
func _reload_sounds(from: float, to: float) -> void:
	for e in [["mag_out", 0.10], ["mag_in", 0.56], ["bolt", 0.76]]:
		if from > 1.0 - e[1] and to <= 1.0 - e[1]:
			sound.emit(self, e[0])


func _switch(i: int) -> void:
	if weapons[i].id == "grenade" and weapons[i].ammo == 0:
		return
	weapon().cancel_reload()
	throw_t = -1.0
	current = i
	scoped = false
	draw_left = weapon().def.draw
	sound.emit(self, "draw")


func current_spread() -> float:
	var ratio := Vector2(velocity.x, velocity.z).length() / RUN_SPEED
	return weapon().spread_deg(ratio, not is_on_floor(), crouch_amount > 0.5, scoped)


func _fire(w: WeaponState) -> void:
	var from := eye_pos()
	if w.def.kind == "grenade":
		var d := look_dir()
		grenade_thrown.emit(self, from + d * 0.3, d * Grenade.THROW_SPEED + Vector3.UP * 1.5)
		sound.emit(self, "throw")
		return
	var s := deg_to_rad(current_spread())
	var power: float = w.def.get("pierce", 0.0)
	var space := get_world_3d().direct_space_state
	var skip := _friendly_rids()
	var aim := look_dir()
	if rewind.is_valid():
		rewind.call(true)
	var hurt_by := {}  # victim -> {dmg, zone, wall}: pellets of one shell land as one hit
	for k in int(w.def.get("pellets", 1)):
		var dir := aim
		if s > 0.0:
			var b := Basis.looking_at(aim, Vector3.UP)
			var a := rng.randf() * TAU
			var q := tan(s) * sqrt(rng.randf())
			dir = (aim + b.x * cos(a) * q + b.y * sin(a) * q).normalized()
		var r := Ballistics.trace(space, from, dir, w.def.range, power, skip, LAYER_WORLD | LAYER_HITBOX)
		for h in r.holes:
			pierced.emit(self, h.pos, h.normal, h.surface)
		if k == 0:
			shot.emit(self, from, r.end, r.normal, r.surface)
		else:
			pellet.emit(self, r.end, r.normal, r.surface)
		for h in r.hits:
			var dmg := WeaponDefs.damage_at(w.def, h.zone, from.distance_to(h.pos)) * Ballistics.damage_left(h.spent, power)
			if not hurt_by.has(h.who):
				hurt_by[h.who] = {dmg = 0.0, zone = h.zone, best = 0.0, wall = true}
			var e: Dictionary = hurt_by[h.who]
			e.dmg += dmg
			e.wall = e.wall and h.wall
			if dmg > e.best:
				e.best = dmg
				e.zone = h.zone
	if rewind.is_valid():
		rewind.call(false)
	if w.def.kind == "gun":
		shots_fired += 1
		shots_hit += int(not hurt_by.is_empty())
		punch += w.recoil_kick()
		scoped = false
	for who in hurt_by:
		who.take_damage(hurt_by[who].dmg, self, w.id, hurt_by[who].zone, hurt_by[who].wall)


func _friendly_rids() -> Array[RID]:
	var out: Array[RID] = []
	for n in get_tree().get_nodes_in_group("combatants"):
		if n.team == team:
			out.append_array(n._hit_rids)
	return out


func take_damage(amount: float, attacker: Combatant, weapon_id: String, zone: String, through_wall := false) -> void:
	if not judge or not alive or protect_left > 0.0 or amount <= 0.0:
		return
	if attacker and attacker != self and attacker.team == team:
		return
	amount /= tough
	if stunt == Stunt.STUN:
		amount *= STUN_FACTOR
	if attacker and attacker != self:
		attacker.damage_done += minf(amount, hp)
		damage_from[attacker] = float(damage_from.get(attacker, 0.0)) + minf(amount, hp)
	hp -= amount
	last_attacker = attacker
	last_hurt_time = time
	hurt_through_wall = through_wall
	hurt.emit(self, attacker, amount, zone)
	if hp <= 0.0:
		fall()
		deaths += 1
		streak = 0
		if attacker and attacker != self:
			attacker.kills += 1
			attacker.weapon_kills[weapon_id] = attacker.weapon_kills.get(weapon_id, 0) + 1
			attacker.streak += 1
			attacker.best_streak = maxi(attacker.best_streak, attacker.streak)
			if zone == "head":
				attacker.headshots += 1
		for a in damage_from:
			if a != attacker and damage_from[a] >= 40.0:
				a.assists += 1
		died.emit(self, attacker, weapon_id, zone)


## Out of the fight until the next spawn.
func fall() -> void:
	hp = 0.0
	alive = false
	scoped = false
	busy = false
	throw_t = -1.0
	building = 0
	stunt = Stunt.NONE
	_set_solid(false)
