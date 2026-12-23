class_name SoldierModel
extends Node3D
## Skinned soldier posed in code: gait and crouch drive the legs, and both arms are
## solved to wherever the hands hold the weapon.

const TEAM_COLORS := [Color("e8641b"), Color("2a7de0")]
## Weapon origin relative to the firing shoulder.
const HOLD := {
	"rifle": Vector3(0, 0.0, -0.31), "smg": Vector3(0, 0.0, -0.27), "sniper": Vector3(0, -0.01, -0.41), "shotgun": Vector3(0, 0.0, -0.33),
	"pistol": Vector3(-0.05, 0.05, -0.47), "knife": Vector3(0.06, -0.10, -0.34), "grenade": Vector3(0.06, -0.02, -0.32),
}
const SHELL := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.024, 0.0))  ## a shell lying in the left hand

var c: Combatant
var tag: Label3D
var posing := false  ## menu display: always standing
var demo := false  ## tools: treat as grounded without physics

var _sk: Skeleton3D
var _rest := {}  ## bone name -> global rest Transform3D
var _id := {}
var _parent := {}
var _g := {}  ## bone name -> posed global Transform3D
var _gun: Node3D
var _gun_id := ""
var _hand_r: Node3D
var _hand_l: Node3D
var _fingers_r: HandRig
var _fingers_l: HandRig
var _dt := 0.0
var _gun_skin := ""
var _feed := 0.0  ## 1 while shells are being loaded one by one
var _jolt := Vector3.ZERO  ## upper body knocked by a hit (pitch, yaw, roll)
var _jolt_v := Vector3.ZERO
var _nod := Vector3.ZERO
var _nod_v := Vector3.ZERO
var _drop := {}  ## weapon falling from dead hands
var _limp := [0.0, 0.0, 0.0, 0.0]
var _sag := [0.0, 0.0]  ## infected: how far each arm hangs
var _act := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]  ## how far into each Combatant.Stunt the body is
var _give := Vector3.ZERO  ## shoulder reaching out, added in _limb
var _wrist_r: Vector3
var _wrist_l: Vector3
var _phase := 0.0
var _dead_t := -1.0
var _fall := Vector3.BACK  ## local direction the body drops towards
var _fall_time := 0.55
var _kick := 0.0
var _amp := 0.0
var _vel := Vector3.ZERO  ## smoothed, local
var _tilt := Vector2.ZERO  ## lean into acceleration (pitch, roll)
var _hip_yaw := 0.0
var _leg_yaw := 0.0  ## world direction the planted feet face when standing
var _turn_t := -1.0
var _sink := 0.0  ## knee bend after landing
var _sink_v := 0.0
var _was_air := false
var _swing_t := 9.0
var _swing_n := 0
var _throw_t := 9.0
var _shot_t := 9.0
var _gun_parts: Array = []
var _charge: Node3D
var _free_hand := false
var _pitch := 0.0
var _air := 0.0
var _ready_t := 0.0


func setup(p_c: Combatant, ally: bool) -> void:
	c = p_c
	var big := c.primary == "z_boss"
	var m := Look.surface(2 if c.beast else c.team)
	var body := GunModel.piece("boss" if big else ("zombie" if c.beast else "soldier"), m)
	add_child(body)
	if not c.beast:
		_dress(body)
	_sk = body.find_children("*", "Skeleton3D", true, false)[0]
	for i in _sk.get_bone_count():
		var n := _sk.get_bone_name(i)
		_id[n] = i
		_rest[n] = _sk.get_bone_global_rest(i)
		var p := _sk.get_bone_parent(i)
		_parent[n] = _sk.get_bone_name(p) if p >= 0 else ""
	_hand_r = GunModel.piece("hand_r", m)
	_hand_l = GunModel.piece("hand_l", m)
	add_child(_hand_l)
	_fingers_r = HandRig.new(_hand_r, false)
	_fingers_l = HandRig.new(_hand_l, true)
	_wrist_r = _hand_r.get_node("Wrist").position
	_wrist_l = _hand_l.get_node("Wrist").position
	if c.beast:
		_free_hand = true
		add_child(_hand_r)
		_guise()
		visible = c.alive
		_dead_t = -1.0 if c.alive else 99.0
	if ally:
		tag = Label3D.new()
		tag.text = "▼ " + c.display_name
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.fixed_size = true
		tag.pixel_size = 0.0011
		tag.font_size = 26
		tag.outline_size = 8
		tag.modulate = TEAM_COLORS[c.team].lightened(0.35)
		tag.position.y = 2.15
		add_child(tag)


## Same uniform, different person: gear and camouflage vary with the name.
func _dress(body: Node3D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(c.display_name) + c.team * 7
	var kit := [2, 2 | 128, 4][r.randi() % 3] as int  # pack, pack and bed roll, radio
	kit |= [1, 32, 32, 0][r.randi() % 4] as int  # night goggles or lamp
	for bit in [8, 16, 64]:
		if r.randf() < 0.5:
			kit |= bit
	if posing:
		kit = 1 | 2 | 8 | 16 | 64
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mi.set_instance_shader_parameter("kit", float(kit))
		mi.set_instance_shader_parameter("cut", r.randf_range(0.0, 3.0))


## One of the infected: what kind, and small differences between them.
func _guise() -> void:
	var kind := maxi(0, WeaponDefs.CLAWS.keys().find(c.primary))
	var m := Look.surface(2 + kind)
	var kit: int = [[1, 1 | 2, 2, 4, 0, 2 | 4], [4, 0, 0, 4], [8, 8 | 1], [0]][kind].pick_random()
	var cut := randf_range(0.0, 3.0)
	for part in find_children("*", "MeshInstance3D", true, false):
		part.set_surface_override_material(0, m)
		part.set_instance_shader_parameter("kit", float(kit))
		part.set_instance_shader_parameter("cut", cut)
	scale = Vector3.ONE * c.bulk
	_sag = [randf(), randf()]


## The body gives where it is struck. from: world direction the hit travels.
func on_hurt(from: Vector3, zone: String, amount: float) -> void:
	var d := c.global_basis.inverse() * from.normalized()
	var k := clampf(amount / 30.0, 0.5, 1.6)
	_jolt_v += Vector3(-d.z, randf_range(-0.6, 0.6) - d.x * 0.5, -d.x) * -7.0 * k
	if zone == "head":
		_nod_v += Vector3(-d.z, 0, -d.x) * -16.0 * k
	elif zone == "legs":
		_sink_v -= 1.6 * k


func on_spawn() -> void:
	_dead_t = -1.0
	visible = true
	basis = Basis.IDENTITY
	position = Vector3.ZERO
	if c.beast:
		_guise()


## push: world direction of the hit. Leg shots buckle forward, blasts throw faster.
func on_death(push := Vector3.ZERO, zone := "body", blast := false) -> void:
	_dead_t = 0.0
	_limp = [randf(), randf(), randf(), randf()]
	_drop = {}
	if _gun:
		_drop = {at = _gun.global_transform, vel = c.velocity * 0.6 + push.normalized() * 0.8 + Vector3(randf_range(-0.6, 0.6), 1.1, randf_range(-0.6, 0.6)), yaw = randf_range(-2.0, 2.0), side = signf(randf() - 0.5)}
	var d := c.global_basis.inverse() * push
	d.y = 0.0
	_fall = d.normalized() if d.length() > 0.1 else Vector3.BACK
	if zone == "legs":
		_fall = (_fall * 0.4 + Vector3.FORWARD).normalized()
	_fall = _fall.rotated(Vector3.UP, randf_range(-0.35, 0.35))
	_fall_time = 0.36 if blast else (0.44 if zone == "head" else randf_range(0.55, 0.7))


func on_throw() -> void:
	_throw_t = 0.0


func on_shot() -> void:
	if c.weapon().id == "knife" or c.beast:
		_swing_n += 1
		_swing_t = 0.0
	_kick = 1.0
	_shot_t = 0.0
	_ready_t = 1.6


func ejector() -> Transform3D:
	return GunModel.ejector(_gun, _gun_id)


func muzzle_pos() -> Vector3:
	if _gun:
		return _gun.get_node("Muzzle").global_position
	return c.eye_pos()


func _process(dt: float) -> void:
	if tag:
		tag.visible = c.alive
	if _dead_t >= 0.0:
		if not visible:
			return
		_dead_t += dt
		var k := minf(1.0, _dead_t / _fall_time)
		basis = Basis(Vector3.UP.cross(_fall), k * k * PI * 0.47).scaled(Vector3.ONE * c.bulk)
		position = c.global_basis.inverse() * Vector3.ZERO + _fall * k * 0.16
		# a short settle after hitting the ground
		var settle := maxf(0.0, _dead_t - _fall_time)
		position.y = k * k * 0.16 + sin(minf(settle * 16.0, PI)) * 0.018 - (0.0 if c.lies else maxf(0.0, _dead_t - 3.5) * 0.5)
		if _dead_t < _fall_time + 0.3:
			_pose(dt, clampf(_dead_t / (_fall_time + 0.12), 0.001, 1.0))
		_drop_gun()
		if _dead_t > 4.5 and not c.lies:
			visible = false
		return
	if not visible or not c.alive or c.weapons.is_empty():
		return
	var id := c.weapon().id
	if not c.beast and (id != _gun_id or c.skin != _gun_skin):
		_gun_skin = c.skin
		if _gun:
			_hand_r.get_parent().remove_child(_hand_r)
			_free_hand = false
			_gun.queue_free()
		_gun_id = id
		_gun = GunModel.build(id, c.team, false, c.skin)
		add_child(_gun)
		_gun_parts = _gun.find_children("*", "MeshInstance3D", true, false)
		_gun.get_node("Grip").add_child(_hand_r)
	_pose(dt, 0.0)


static func _frame(dir: Vector3, pole: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(pole).normalized()
	return Basis(x, y, x.cross(y))


## Place a bone at pos so its rest direction points along dir, bending toward pole.
func _aim(bone: String, pos: Vector3, rest_dir: Vector3, rest_pole: Vector3, dir: Vector3, pole: Vector3) -> void:
	_g[bone] = Transform3D(_frame(dir, pole) * _frame(rest_dir, rest_pole).inverse() * _rest[bone].basis, pos)


## delta is a rotation away from the rest pose, in model space.
func _turn(bone: String, delta: Basis) -> void:
	_g[bone] = Transform3D(delta * _rest[bone].basis, _attach(bone))


func _attach(bone: String) -> Vector3:
	var p: String = _parent[bone]
	return _g[p] * (_rest[p].affine_inverse() * _rest[bone].origin)


static func _bend(a: Vector3, b: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d := b - a
	var l := clampf(d.length(), 0.05, l1 + l2 - 0.002)
	var n := d.normalized()
	var x := (l1 * l1 - l2 * l2 + l * l) / (2.0 * l)
	var side := (pole - n * pole.dot(n)).normalized()
	return a + n * x + side * sqrt(maxf(0.0, l1 * l1 - x * x))


## Two-bone reach. Returns where the end really landed.
func _limb(up: String, low: String, end_rest: Vector3, target: Vector3, rest_pole: Vector3, pole: Vector3) -> Vector3:
	var a := _attach(up) + _give
	var r1: Vector3 = _rest[low].origin - _rest[up].origin
	var r2: Vector3 = end_rest - _rest[low].origin
	var mid := _bend(a, target, r1.length(), r2.length(), pole)
	var bend := mid - (a + target) * 0.5
	if bend.length() < 0.01:
		bend = pole
	_aim(up, a, r1, rest_pole, mid - a, bend)
	_aim(low, mid, r2, rest_pole, target - mid, bend)
	return mid + (target - mid).normalized() * r2.length()


func _pose(dt: float, dying: float) -> void:
	_dt = dt
	var grounded := posing or demo or c.grounded()
	var local := c.global_basis.inverse() * c.velocity if not posing else Vector3.ZERO
	local.y = 0.0
	var before := _vel
	_vel = _vel.lerp(local, 1.0 - exp(-15.0 * dt))
	var speed := _vel.length()
	var dir := _vel / speed if speed > 0.05 else Vector3.FORWARD
	_amp = lerpf(_amp, clampf(local.length() / 1.6, 0.0, 1.0), 1.0 - exp(-12.0 * dt))
	_air = lerpf(_air, 0.0 if grounded else 1.0, 1.0 - exp(-13.0 * dt))
	_kick = move_toward(_kick, 0.0, dt * 9.0)
	_pitch = lerpf(_pitch, c.pitch, 1.0 - exp(-22.0 * dt))
	_ready_t -= dt
	_swing_t += dt
	_shot_t += dt
	_throw_t += dt
	var acc := ((_vel - before) / maxf(dt, 0.001)).limit_length(22.0)
	_tilt = _tilt.lerp(Vector2(acc.z, -acc.x) * 0.011, 1.0 - exp(-9.0 * dt))
	if not grounded:
		_was_air = true
	elif _was_air:
		_was_air = false
		_sink_v = -1.5
	_sink_v += (-_sink * 260.0 - _sink_v * 22.0) * dt
	_sink = clampf(_sink + _sink_v * dt, -0.2, 0.04)

	# knees go first, then the body stretches out
	var cr := maxf(c.crouch_amount * (1.0 - dying), 0.72 * sin(PI * minf(dying * 1.15, 1.0)) + 0.10 * dying)
	if c.primary == "z_boss":
		for i in 6:
			_act[i] = move_toward(_act[i], float(i == c.stunt and dying <= 0.0), dt * (9.0 if i == Combatant.Stunt.STUN else 5.5))
		cr = maxf(cr, maxf(_act[Combatant.Stunt.WIND] * 0.42, maxf(_act[Combatant.Stunt.RUSH] * 0.18, maxf(_act[Combatant.Stunt.STUN] * 0.55, _act[Combatant.Stunt.SLAM] * 0.75 * _slam(0.82, 0.12)))))
	var s := Motion.stride(speed, cr)
	var run: float = s.run * _amp * (1.0 - cr)
	_phase = fmod(_phase + dt * speed / float(s.length), 1.0)
	var wave := TAU * _phase
	var mid: float = wave - PI * float(s.duty)  # zero when the right foot is under the body
	var now := Time.get_ticks_msec() * 0.001 + float(c.get_instance_id() % 7)
	var breathe := sin(now * 1.6) * 0.006

	# legs point where the soldier is going, up to a comfortable twist from the chest
	var want := 0.0
	if speed > 0.4:
		want = atan2(-dir.x, -dir.z)
		if absf(want) > 1.9:
			want = wrapf(want + PI, -PI, PI)  # walking backwards
		want = clampf(want, -0.95, 0.95) * 0.8
	_hip_yaw = lerpf(_hip_yaw, want, 1.0 - exp(-10.0 * dt))
	_shuffle(dt)
	var planted := wrapf(_leg_yaw - c.yaw, -PI, PI) * (1.0 - _amp)

	# pelvis
	var hip_y := lerpf(0.925, 0.52, cr) - run * 0.055 - (1.0 - run) * _amp * 0.02 + _sink * (1.0 - cr * 0.6)
	if c.busy and dying <= 0.0:
		hip_y -= 0.13
	hip_y += cos(2.0 * mid) * lerpf(0.018, -0.042, s.run) * _amp * (1.0 - cr * 0.5)
	var rest_sway := (sin(now * 0.55) + 0.5 * sin(now * 0.23 + 1.0)) * 0.014 * (1.0 - _amp) * (1.0 - cr)
	var stand_yaw := lerpf(-0.22, 0.0, _amp) + planted * 0.55 + _hip_yaw
	var twist := cos(wave) * 0.15 * _amp * absf(dir.z)
	var roll := cos(mid) * 0.055 * _amp + rest_sway * 1.8
	_jolt_v += (-_jolt * 170.0 - _jolt_v * 15.0) * dt
	_jolt += _jolt_v * dt
	_nod_v += (-_nod * 210.0 - _nod_v * 17.0) * dt
	_nod += _nod_v * dt
	var jolt := Basis.from_euler(_jolt.limit_length(0.5))
	# eyes wander when nothing is happening: glance, hold, glance back
	var idle := clampf(-_ready_t - 1.0, 0.0, 1.0) * (1.0 - _amp * 0.6) * float(dying <= 0.0 and not c.busy)
	var glance := (smoothstep(-0.25, 0.25, sin(now * 0.9)) - 0.5) * (0.5 + 0.5 * sin(now * 0.37)) * idle
	var hips := Basis(Vector3.UP, stand_yaw + twist) * Basis(Vector3.BACK, roll + _tilt.y * 0.5) * Basis(Vector3.RIGHT, -0.08 * run - 0.18 * cr + _tilt.x * 0.4)
	_g["hips"] = Transform3D(hips * _rest["hips"].basis, Vector3(cos(mid) * 0.024 * _amp + rest_sway, hip_y, 0.05 * cr))

	# upper body: counters the pelvis, leans with speed and acceleration
	var task := c.busy and dying <= 0.0
	var lean := -0.06 - 0.17 * run - 0.16 * cr - 0.30 * dying - (0.95 if task else 0.0)
	var blade := lerpf(-0.42, -0.24, run) * (0.25 if task else 1.0)
	var act := 0.0
	var loll := 0.0
	if c.beast:  # bent forward, swaying over whichever leg carries it
		var rear := _raise()
		lean += -0.16 + 0.30 * rear
		blade = sin(mid) * 0.16 * _amp + (0.10 if _sag[0] > _sag[1] else -0.10)
		roll += cos(mid) * 0.07 * _amp * (1.0 - s.run)
		loll = sin(now * 0.8 + _sag[0] * 6.0) * 0.16 + (_sag[0] - 0.5) * 0.35
		if c.primary == "z_boss":
			lean += _act[1] * (0.52 + 0.03 * sin(now * 47.0)) - _act[2] * 0.42 - _act[3] * 0.40 - _act[4] * 0.55 + _act[5] * (0.40 * _slam(0.45, 0.4) - 1.0 * _slam(0.82, 0.10))
			blade += _act[3] * 0.35
			loll = lerpf(loll, sin(now * 3.4) * 0.35, _act[4])
		if _swing_t < 0.4:
			act = sin(_swing_t / 0.4 * PI) * (-0.5 if _swing_n % 2 else 0.5)
	if _gun_id == "knife" and _swing_t < 0.5:
		act = sin(_swing_t / 0.5 * TAU) * (-0.45 if _swing_n % 2 == 1 else 0.45)
	elif c.throw_t >= 0.0:
		act = -0.55 * smoothstep(0.18, 0.34, c.throw_t)
	elif _throw_t < 0.6:
		act = lerpf(-0.55, 0.0, smoothstep(0.0, 0.08, _throw_t)) + 0.5 * sin(clampf(_throw_t / 0.6, 0, 1) * PI)
	var side := Basis(Vector3.BACK, _tilt.y - roll * 0.7)
	_turn("spine", side * Basis.from_euler(_jolt.limit_length(0.5) * 0.5) * Basis(Vector3.UP, blade * 0.7 + stand_yaw * 0.35 - twist * 0.2 + act * 0.4) * Basis(Vector3.RIGHT, lean * 0.7 + _pitch * 0.2 + _tilt.x))
	_turn("chest", side * jolt * Basis(Vector3.UP, blade - twist * 0.75 + act) * Basis(Vector3.RIGHT, lean + _pitch * 0.45 + breathe + _tilt.x - cos(2.0 * mid) * 0.02 * _amp))
	_turn("neck", Basis(Vector3.UP, -0.15) * Basis(Vector3.RIGHT, _pitch * 0.6 - 0.10 + (0.30 if c.beast else 0.0) + _act[1] * 0.45 + _act[2] * 0.35 + _act[3] * 0.35 - _act[4] * 0.6 - (0.25 if task else 0.0)))
	_turn("head", Basis(Vector3.UP, glance * 0.9) * Basis.from_euler(_nod.limit_length(0.7)) * Basis(Vector3.RIGHT, absf(glance) * -0.10 + _pitch * 0.85 - 0.05 + dying * (0.5 * _limp[0] - 0.25) - (0.45 if task else 0.0)) * Basis(Vector3.BACK, loll - (0.0 if c.beast else 0.09)))

	# legs
	for k in 2:
		var sd := 1.0 if k == 0 else -1.0
		var n := "_r" if k == 0 else "_l"
		var shuffle := 0.0
		if _turn_t >= 0.0:
			shuffle = sin(clampf(_turn_t * 2.0 - k, 0.0, 1.0) * PI) * 0.07
		var turn := Basis(Vector3.UP, planted)
		var still := Vector3(0.125 * sd, 0.09, 0.13 * sd + 0.02)
		still = turn * still.lerp(Vector3(0.13 * sd, 0.15 if k == 0 else 0.09, 0.42 if k == 0 else -0.27), cr) + Vector3.UP * shuffle
		if dying > 0.0:  # legs come to rest apart, one knee bent
			still += Vector3(0.10 * sd * _limp[1], (0.26 * _limp[2] if (k == 0) == (_limp[3] > 0.5) else 0.0), 0) * smoothstep(0.4, 1.0, dying)
		var f := Motion.foot(fmod(_phase + k * 0.5, 1.0), s)
		# heel-to-toe only makes sense along the way the boots point
		var along := clampf(-dir.z, -0.35, 1.0)
		f.z *= along
		f.y *= lerpf(0.6, 1.0, clampf(along, 0.0, 1.0))
		var lateral := Basis(Vector3.UP, _hip_yaw) * Vector3(lerpf(0.095, 0.06, run) * sd, 0, 0)
		var moving := lateral + dir * (f.x - 0.05 * run) + Vector3.UP * (0.09 + f.y)
		var walk := smoothstep(0.0, 0.75, _amp)
		var at := still.lerp(moving, walk)
		at = at.lerp(Vector3(0.11 * sd, 0.34 + 0.13 * sd, 0.10 + 0.20 * sd) + dir * 0.12 * _amp * sd, _air * 0.85)
		var knee := Basis(Vector3.UP, _hip_yaw + planted) * Vector3(0.16 * sd, 0, -1)
		var ankle := _limb("thigh" + n, "shin" + n, _rest["foot" + n].origin, at, Vector3.FORWARD, knee)
		var tip := lerpf(-0.75 * cr if k == 0 else 0.0, f.z, walk) * (1.0 - _air) - _air * 0.55
		_g["foot" + n] = Transform3D(Basis(Vector3.UP, _hip_yaw + planted + lerpf(-0.22, 0.0, walk) - lerpf(0.18, 0.08, walk) * sd) * Basis(Vector3.RIGHT, tip) * _rest["foot" + n].basis, ankle)
		# toes stay flat on the ground while the heel lifts, and pull up before it lands
		var bend := clampf(-tip, 0.0, 0.75) * (1.0 - _air) * (1.0 - dying) + clampf(tip, 0.0, 0.3) * 0.5
		var ball: Transform3D = _g["foot" + n] * (_rest["foot" + n].affine_inverse() * _rest["toe" + n])
		_g["toe" + n] = Transform3D(Basis(_g["foot" + n].basis.orthonormalized() * _rest["foot" + n].basis.inverse() * Vector3.RIGHT, bend) * ball.basis, ball.origin)

	if c.beast:
		if dying > 0.0:
			_go_limp(dying)
		else:
			_claws(wave)
	elif _gun:
		if dying > 0.0:
			_go_limp(dying)
		elif task:
			_work(dt)
		else:
			_hold_weapon(run, dying, wave, mid)
	for b in _g:
		var p: String = _parent[b]
		_sk.set_bone_pose(_id[b], _g[p].affine_inverse() * _g[b] if p != "" else _g[b])


## The blow on the ground: 0..1 rising from the given moment, falling away at the end.
func _slam(from: float, span: float) -> float:
	if c.stunt != Combatant.Stunt.SLAM:
		return 1.0 if from > 0.8 else 0.0
	return smoothstep(from - span * 0.5, from + span * 0.5, c.stunt_t) * (1.0 if from > 0.8 else 1.0 - smoothstep(0.82, 0.92, c.stunt_t))


## 0..1: arms going up before a blow.
func _raise() -> float:
	if c.throw_t >= 0.0:
		return smoothstep(0.0, float(c.weapon().def.windup) * 0.8, c.throw_t)
	return 1.0 - smoothstep(0.0, 0.10, _swing_t)


## Arms held out towards the prey, thrown up and brought down to strike.
func _claws(wave: float) -> void:
	var up := _raise()
	var hit := Motion.bump(_swing_t, 0.03, 0.12, 0.42) if c.throw_t < 0.0 else 0.0
	var now: float = Time.get_ticks_msec() * 0.001 + _sag[1] * 9.0
	var fast: float = clampf(_vel.length() / 4.5, 0.0, 1.0)
	for i in 2:
		var sd := 1.0 if i == 0 else -1.0
		var hang: float = smoothstep(0.45, 0.95, _sag[i]) * (1.0 - fast * 0.5)
		var at := Vector3(sd * 0.15, 1.42 + sin(now * 1.4 + i * 2.0) * 0.03, -0.60 + sin(wave + i * PI) * (0.03 + 0.10 * fast) * _amp)
		at = at.lerp(Vector3(sd * 0.25, 0.98, -0.16 + sin(wave + i * PI) * 0.07 * _amp), hang * 0.85)
		at = at.lerp(Vector3(sd * 0.25, 1.80, -0.20), up)
		at = at.lerp(Vector3(sd * 0.03, 1.14, -0.58), hit)
		var tip := lerpf(-0.25 - hang * 0.8, 0.9, up) - hit * 0.8
		if c.primary == "z_boss":
			var over := _slam(0.35, 0.5)
			var down := _slam(0.84, 0.10)
			for e in [
				[1, Vector3(sd * 0.62, 1.36 + 0.02 * sin(now * 40.0), -0.10), 0.3],
				[2, Vector3(sd * 0.46, 1.02, 0.22), -0.9],
				[3, Vector3(sd * 0.30, 1.16, -0.46) if i == 0 else Vector3(sd * 0.42, 1.10, 0.02), 0.1],
				[4, Vector3(sd * 0.27, 0.72, -0.24), -1.2],
				[5, Vector3(sd * 0.09, lerpf(1.25, 1.98, over), lerpf(-0.42, -0.02, over)).lerp(Vector3(sd * 0.13, 0.80, -0.62), down), lerpf(0.9, -0.7, down)],
			]:
				at = at.lerp(e[1], _act[e[0]])
				tip = lerpf(tip, e[2], _act[e[0]])
		var turn := Basis(Vector3.UP, sd * 0.12) * Basis(Vector3.RIGHT, tip)
		if i == 0:
			var hold := Transform3D(turn * Basis(Vector3.BACK, PI * 0.5), _on_chest(at))
			hold.origin += _reach_r(hold, Vector3(0.5, -0.9, 0.1))
			_hand_r.transform = Motion.ease_wrist(hold, _wrist_r, _g["loarm_r"].origin - hold * _wrist_r)
		else:
			_reach_l(Transform3D(turn * Basis(Vector3.BACK, PI), _on_chest(at)))
	var open: float = 0.35 + 0.1 * sin(now * 2.1) + 0.5 * up - 0.5 * hit
	if c.primary == "z_boss":  # hands as heavy as the arms
		open = lerpf(open, 1.0, _act[1]) - 0.6 * _act[5] - 0.4 * _act[3]
		_hand_r.transform = _hand_r.transform * Transform3D(Basis.from_scale(Vector3.ONE * 1.45), _wrist_r * -0.45)
		_hand_l.transform = _hand_l.transform * Transform3D(Basis.from_scale(Vector3.ONE * 1.45), _wrist_l * -0.45)
	_fingers_r.pose(_dt, open, -open)
	_fingers_l.pose(_dt, open)


## Standing still, the feet stay put while the body turns, then step round to catch up.
func _shuffle(dt: float) -> void:
	if _amp > 0.35 or _air > 0.3 or posing:
		_leg_yaw = c.yaw
		_turn_t = -1.0
		return
	var off := wrapf(c.yaw - _leg_yaw, -PI, PI)
	if absf(off) > 1.1:
		_leg_yaw = wrapf(c.yaw - 1.1 * signf(off), -PI, PI)
	if _turn_t < 0.0 and absf(off) > 0.6:
		_turn_t = 0.0
	if _turn_t >= 0.0:
		_turn_t += dt / 0.36
		_leg_yaw = lerp_angle(_leg_yaw, c.yaw, 1.0 - exp(-11.0 * dt))
		if _turn_t >= 1.0:
			_turn_t = -1.0


func _reach_l(hold: Transform3D) -> void:
	var want := hold * _wrist_l
	var got := _arm("_l", hold.basis, want, Vector3(-0.55, -0.9, 0.1))
	hold.origin += got - want
	_hand_l.transform = Motion.ease_wrist(hold, _wrist_l, _g["loarm_l"].origin - got)


func _reach_r(hold: Transform3D, pole := Vector3(0.75, -0.8, 0.35)) -> Vector3:
	var want := hold * _wrist_r
	return _arm("_r", hold.basis, want, pole) - want


## The collarbone gives towards a far reach, and the elbow swings to where the hand
## wants its forearm, so the wrist stays close to straight.
func _arm(n: String, hand: Basis, want: Vector3, pole: Vector3) -> Vector3:
	var sd := 1.0 if n == "_r" else -1.0
	var rest: Vector3 = _rest["uparm" + n].origin
	var a := _on_chest(rest)
	var far := want - a
	var give := far.normalized() * clampf((far.length() - 0.42) * 0.55, 0.0, 0.055)
	give += Vector3.UP * clampf(far.y * 0.10, 0.0, 0.035)
	_give = give
	a += give
	var line := (want - a).normalized()
	var fore: Vector3 = (Vector3(0.509 * sd, 0.998, -0.013) - _rest["loarm" + n].origin)
	var ideal := want + (hand * Motion.WRIST_AXIS).normalized() * fore.length() - a
	ideal -= line * ideal.dot(line)
	var p := pole.normalized()
	p -= line * p.dot(line)
	p = p.normalized() + ideal * 9.0
	var got := _limb("uparm" + n, "loarm" + n, Vector3(0.509 * sd, 0.998, -0.013), want, Vector3.BACK, p)
	_give = Vector3.ZERO
	return got


## The right hand normally hangs on the weapon grip; while working it moves on its own.
func _set_free_hand(free: bool) -> void:
	if free == _free_hand:
		return
	_free_hand = free
	_hand_r.reparent(self if free else _gun.get_node("Grip"), false)
	_hand_r.transform = Transform3D.IDENTITY


func _show_gun(on: bool) -> void:
	for m in _gun_parts:
		m.visible = on


## Arms let go, trail the falling body, then flop out beside it.
func _go_limp(k: float) -> void:
	_set_free_hand(true)
	if _charge:
		_charge.visible = false
	var loose := smoothstep(0.0, 0.45, k)
	var trail := sin(PI * smoothstep(0.1, 0.95, k))
	for i in 2:
		var sd := 1.0 if i == 0 else -1.0
		var l: float = _limp[i]
		var held: Transform3D = _hand_r.transform if i == 0 else _hand_l.transform
		var at := _on_chest(Vector3(sd * (0.36 + 0.16 * l), 1.10 + 0.52 * _limp[3 - i], 0.0)) + _fall * 0.10 - _fall * trail * 0.34 + Vector3.UP * trail * 0.10
		var out := at - _on_chest(_rest["uparm_r" if i == 0 else "uparm_l"].origin)
		var flop := Transform3D(Basis.looking_at(out, -_fall if absf(out.normalized().dot(_fall)) < 0.95 else Vector3.UP), at)
		var hold := Transform3D(held.basis.orthonormalized().slerp(flop.basis, minf(1.0, _dt * 14.0)), held.origin.lerp(at, minf(1.0, _dt * (6.0 + 16.0 * loose))))
		if i == 0:
			hold.origin += _reach_r(hold, Vector3(0.8, -0.6, 0.2))
			_hand_r.transform = Motion.ease_wrist(hold, _wrist_r, _g["loarm_r"].origin - hold * _wrist_r)
		else:
			_reach_l(hold)
	_fingers_r.pose(_dt, 0.45 * loose, -0.2)
	_fingers_l.pose(_dt, 0.45 * loose)


## The weapon leaves the hands, tumbles once and comes to rest on its side.
func _drop_gun() -> void:
	if _drop.is_empty() or _gun == null:
		return
	var floor_y := c.global_position.y + 0.035
	var a: Transform3D = _drop.at
	var v: Vector3 = _drop.vel
	var fall := (v.y + sqrt(v.y * v.y + 19.6 * maxf(a.origin.y - floor_y, 0.01))) / 9.8
	var t := minf(_dead_t, fall)
	var u := t / fall
	var flat := Basis(Vector3.UP, a.basis.get_euler().y + _drop.yaw) * Basis(Vector3.BACK, PI / 2 * _drop.side)
	var hop := absf(sin(minf((_dead_t - fall) * 13.0, PI))) * 0.05 if _dead_t > fall else 0.0
	_gun.global_transform = Transform3D(a.basis.orthonormalized().slerp(flat, smoothstep(0.0, 1.0, u)), a.origin + v * t - Vector3.UP * (4.9 * t * t - hop))
	# never right in front of the eyes of whoever just dropped it
	var cam := get_viewport().get_camera_3d()
	_gun.visible = cam == null or cam.global_position.distance_to(_gun.global_position) > 0.85


## Kneeling over the bomb: set it down, then key in the code, or work on it to disarm.
func _work(_dt: float) -> void:
	_set_free_hand(true)
	_show_gun(_gun_id in WeaponDefs.PRIMARIES)
	# rifle slung across the back
	_gun.transform = _g["chest"] * (_rest["chest"].affine_inverse() * Transform3D(Basis(Vector3.BACK, 0.5) * Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN), Vector3(0.04, 1.24, 0.29)))
	var t := c.task_t
	var ground := Vector3(0, 0.0, -Game.PLANT_REACH)
	var down := smoothstep(0.0, 0.2, t)
	var box := Transform3D(Basis(Vector3.RIGHT, 0.5 * (1.0 - down)), ground + Vector3(0, 0.46, 0.0) * (1.0 - down))
	if c.task == "plant":
		if _charge == null:
			_charge = GunModel.build("charge", c.team)
			add_child(_charge)
		_charge.visible = true
		_charge.transform = box
	else:
		box = Transform3D(Basis.IDENTITY, ground)
	_reach_l(box * Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(-0.18, 0.07, 0.03)))
	var hold: Transform3D
	if c.task == "plant":
		var typed := Motion.typing(t, _fingers_r.tip())
		hold = box * typed[0]
		_fingers_r.pose(_dt, lerpf(0.45, -0.7, typed[1]), -typed[1] * (1.0 - 0.3 * typed[2]))
	else:
		var f := fmod(t * 3.0, 1.0)
		var cut := smoothstep(0.16, 0.28, f) * (1.0 - smoothstep(0.66, 0.74, f))
		hold = box * Transform3D(Basis(Vector3.UP, 0.8) * Basis(Vector3.RIGHT, -0.5), Vector3(0.05, 0.20 - cut * 0.03, 0.07 + sin(f * 58.0) * cut * 0.02))
		_fingers_r.pose(_dt, -0.4, 0.0, 0.0, 0.8)
	hold.origin += _reach_r(hold, Vector3(0.9, -0.3, 0.4))
	_hand_r.transform = Motion.ease_wrist(hold, _wrist_r, _g["loarm_r"].origin - hold * _wrist_r)
	_fingers_l.pose(_dt, 0.55)


## Weapon seated in the shoulder, lowered while running without shooting.
func _hold_weapon(run: float, dying: float, wave: float, mid: float) -> void:
	_set_free_hand(false)
	if _charge:
		_charge.visible = false
	var id := _gun_id
	var w := c.weapon()
	_show_gun(not (id == "grenade" and w.ammo == 0))
	if id == "grenade":
		_gun.get_node("Pin").visible = c.throw_t < 0.17
	var light := id == "knife" or id == "grenade"
	var low := run * 0.42 if _ready_t <= 0.0 and not posing and not light else 0.0
	var u := 1.0 - w.reload_left / float(w.def.reload) if w.reload_left > 0.0 else 0.0
	var shells := id == "shotgun"
	var feed_u := u if shells else 0.0
	_feed = move_toward(_feed, float(feed_u > 0.0), _dt * 6.0) if shells else 0.0
	if shells:
		u = 0.0
	var reload := _feed if shells else Motion.handling(u)
	var raise := clampf(c.draw_left / float(w.def.draw), 0, 1) if not posing else 0.0
	# the weapon trails the body a little: side to side once per stride, up and down twice
	var bob := Vector3(cos(mid - 0.5) * 0.014, cos(2.0 * mid - 0.9) * lerpf(0.006, -0.018, run), 0) * _amp
	var wag := cos(wave - 0.4) * _amp * (0.02 + 0.12 * low)
	var aim := Basis(Vector3.UP, low * 0.9 + wag) * Basis(Vector3.RIGHT, _pitch - low - raise * 0.7 - dying * 0.9 + _kick * 0.05 + reload * 0.22) * Basis(Vector3.BACK, reload * 0.35 + cos(mid) * 0.04 * _amp)
	if posing and _ready_t <= 0.0:
		aim = Basis(Vector3.UP, 0.75) * Basis(Vector3.RIGHT, -0.42)
	var act := Transform3D.IDENTITY
	if id == "knife" and _swing_t < 0.56:
		act = Motion.at(Motion.SLASH[_swing_n % 2], _swing_t)
	elif id == "grenade" and c.throw_t >= 0.0:
		act = Motion.at(Motion.COCK, minf(c.throw_t, Motion.length(Motion.COCK)))
	elif id == "grenade" and _throw_t < 0.62:
		act = Motion.at(Motion.THROW, _throw_t)
	elif light and _swing_t > 0.56:
		bob += Vector3(-0.02, 0.02, cos(wave) * 0.17) * run  # free arms pump
	_gun.transform = Transform3D(aim * act.basis, _on_chest(Vector3(0.115, 1.425, -0.075)) + bob + aim * (HOLD[id] + act.origin + Vector3(0, Motion.knock(u) * 0.012, _kick * 0.035 * float(not light))))
	var grip: Node3D = _gun.get_node("Grip")
	_hand_r.transform = Transform3D.IDENTITY
	if id == "rifle" or id == "smg":
		_gun.get_node("Bolt").transform = Motion.charge(id, u)
	if shells:
		_gun.get_node("Bolt").position = Motion.pump(_shot_t)
	if id == "sniper":
		var turning := _shot_t < Motion.CYCLE and u == 0.0
		_gun.get_node("Bolt").transform = Motion.cycle(_shot_t) if turning else Transform3D.IDENTITY
		if turning:
			_hand_r.transform = grip.transform.affine_inverse() * Motion.cycle_hand(_shot_t, grip.transform)
	# a weapon held out of reach comes back to the hand; the arm never parts from it
	_gun.position += _reach_r(_gun.transform * grip.transform * _hand_r.transform)
	if light:  # knife and grenade turn with the wrist, so it can stay in its natural range
		var held := _gun.transform * grip.transform
		var eased := Motion.ease_wrist(held, _wrist_r, _g["loarm_r"].origin - held * _wrist_r)
		_gun.transform = eased * grip.transform.affine_inverse()
	var hold := Transform3D(aim, _gun.transform * _gun.get_node("Fore").position)
	if light:
		hold = Transform3D(Basis(Vector3.UP, -0.5) * Basis(Vector3.RIGHT, 0.3), _on_chest(Vector3(-0.10, 1.20, -0.34)) + Vector3(0, 0.02, -cos(wave) * 0.17) * run)
		if id == "grenade" and c.throw_t >= 0.0:
			var pin := Transform3D(Basis(Vector3.BACK, -1.2), _gun.transform * Vector3(-0.05, 0.03, 0.0))
			var point := Transform3D(Basis(Vector3.RIGHT, 0.5), _on_chest(Vector3(-0.06, 1.42, -0.52)))
			hold = hold.interpolate_with(pin, smoothstep(0.0, 0.11, c.throw_t)).interpolate_with(point, smoothstep(0.17, 0.32, c.throw_t))
		elif id == "grenade" and _throw_t < 0.35:
			hold = Transform3D(Basis(Vector3.RIGHT, 0.5), _on_chest(Vector3(-0.06, 1.42, -0.52))).interpolate_with(hold, smoothstep(0.0, 0.35, _throw_t))
	if u > 0.0:
		var pouch := Transform3D(Basis(Vector3.RIGHT, -0.5), _on_chest(Vector3(-0.07, 1.14, -0.25)))
		var inv := _gun.transform.affine_inverse()
		hold = _gun.transform * Motion.reload_hand(id, u, inv * hold, inv * pouch)
	if shells:
		var pouch := Transform3D(Basis(Vector3.RIGHT, -0.5), _on_chest(Vector3(-0.07, 1.14, -0.25)))
		var inv := _gun.transform.affine_inverse()
		hold = _gun.transform * Motion.shell_hand(_feed, feed_u, (inv * hold).translated(Motion.pump(_shot_t)), inv * pouch)
	_reach_l(hold)
	var trigger := 0.0 if light else (1.0 if _kick > 0.35 else (-0.6 if _ready_t <= 0.0 or u > 0.0 or _feed > 0.0 else 0.15))
	var turn_open := Motion.cycle_open(_shot_t) if id == "sniper" and u == 0.0 else 0.0
	var let_go := Motion.bump(_throw_t, 0.0, 0.08, 0.5) if id == "grenade" else 0.0
	_fingers_r.pose(_dt, turn_open + let_go - (0.5 if id == "knife" else 0.0), trigger, 0.0, 0.9 if light else (Motion.bump(_shot_t, 0.22, 0.36, 0.95) if id == "sniper" else 0.0))
	var ease := 0.35 + 0.1 * sin(wave) * _amp
	if id == "grenade" and c.throw_t >= 0.0:
		ease = lerpf(-0.6, 0.9, smoothstep(0.16, 0.3, c.throw_t))  # pinches the ring, then spreads for balance
	_fingers_l.pose(_dt, ease if light else _feed * 0.3 if shells else Motion.reload_open(id, u))
	if shells:
		_gun.get_node("Mag").visible = feed_u > 0.30 and feed_u < 0.78
		_gun.get_node("Mag").transform = _gun.transform.affine_inverse() * _hand_l.transform * SHELL
	elif _gun.has_node("Mag"):
		_gun.get_node("Mag").transform = Motion.mag(id, u, _gun.transform.affine_inverse() * _hand_l.transform, _gun.global_basis.orthonormalized().inverse() * Vector3.DOWN, w.def.reload)


func _on_chest(rest_point: Vector3) -> Vector3:
	return _g["chest"] * (_rest["chest"].affine_inverse() * rest_point)


## Distance between each forearm's end and the wrist of its hand (checked by the tests).
func arm_gap() -> float:
	var right := _hand_r.transform
	if not _free_hand:
		right = _gun.transform * _gun.get_node("Grip").transform * right
	var worst := 0.0
	for a in [["loarm_r", Vector3(0.509, 0.998, -0.013), right * _wrist_r], ["loarm_l", Vector3(-0.509, 0.998, -0.013), _hand_l.transform * _wrist_l]]:
		var end: Vector3 = _g[a[0]] * (_rest[a[0]].affine_inverse() * a[1])
		worst = maxf(worst, end.distance_to(a[2]))
	return worst


## Largest bend of either wrist in radians (checked by the tests).
func wrist_bend() -> Vector2:
	var right := _hand_r.transform
	if not _free_hand:
		right = _gun.transform * _gun.get_node("Grip").transform * right
	var r := (right.basis * Motion.WRIST_AXIS).angle_to(_g["loarm_r"].origin - right * _wrist_r)
	var l := (_hand_l.basis * Motion.WRIST_AXIS).angle_to(_g["loarm_l"].origin - _hand_l.transform * _wrist_l)
	return Vector2(r, l)
