class_name PlayerView
extends Node3D
## First-person camera and hands. Follows the human, or a teammate when dead.

const FOREARM := 0.28
const UPPER := 0.30
const STRAIGHT := 0.45  ## most the forearm may turn away from the hand, radians

var game: Game
var input: PlayerInput
var cam := Camera3D.new()
var target: Combatant
var models := {}

var _hands := Node3D.new()
var _gun: Node3D
var _gun_id := ""
var _gun_team := -1
var _gun_skin := ""
var _bob := 0.0
var _kick := 0.0
var _sway := Vector2.ZERO
var _last := Vector2.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _punch := Vector2.ZERO
var _swing_t := 9.0
var _swing_n := 0
var _throw_t := 9.0
var _stow := 0.0  ## 1 while the hands are choosing where to build
var _feed := 0.0  ## 1 while shells are being loaded one by one
var _gun_parts: Array = []
var _pin_hand: Node3D
var _work: Node3D  ## bomb, tools and hands while planting or defusing
var _work_kind := ""
var _snip: MeshInstance3D
var _work_k := 0.0
var _shake := 0.0
var _arms: Array = []  ## [hand, forearm, side, wrist marker, upper arm]
var _work_arms: Array = []
var _hand: Node3D
var _hand_l: Node3D
var _fingers := {}  ## hand node -> HandRig
var _fore: Transform3D
var _shot_t := 9.0
var _dip := 0.0
var _dip_v := 0.0
var _fall := 0.0
var _lean := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.near = 0.04
	cam.far = 400.0
	add_child(cam)
	if game.state.mode == "zombie":  # a lamp on the helmet
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(0.12, 0.14, 0)
		lamp.rotation.x = -0.03
		lamp.light_color = Color("fff0d2")
		lamp.light_energy = 2.6
		lamp.spot_range = 32.0
		lamp.spot_angle = 27.0
		lamp.spot_angle_attenuation = 0.8
		lamp.spot_attenuation = 0.45
		cam.add_child(lamp)
		var spill := OmniLight3D.new()  # what falls back on the hands and the weapon
		spill.position = Vector3(-0.15, 0.25, 0.1)
		spill.light_color = lamp.light_color
		spill.light_energy = 0.5
		spill.omni_range = 2.2
		cam.add_child(spill)
	cam.add_child(_hands)
	cam.make_current()


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func on_shot() -> void:
	_kick = 1.0
	_shot_t = 0.0
	_swing_t = 0.0
	_swing_n += 1


func on_throw() -> void:
	_throw_t = 0.0


func ejector() -> Transform3D:
	return GunModel.ejector(_gun, _gun_id)


func muzzle_pos() -> Vector3:
	if _gun:
		return _gun.get_node("Muzzle").global_position
	return cam.global_position


func _pick_target() -> Combatant:
	var h := game.human
	if h and (h.alive or h.respawn_left > 1.2 or game.state.mode == "tdm"):
		return h
	if target and target != h and target.alive:
		return target
	for c in game.combatants:
		if c.alive and (h == null or c.team == h.team):
			return c
	return h if h else game.combatants[0]


func _process(dt: float) -> void:
	if game == null or game.combatants.is_empty():
		return
	var t := _pick_target()
	if game.human and not game.human.alive and game.state.mode != "tdm":
		game.human.respawn_left -= dt  # only times the switch to spectating
	if t != target:
		target = t
		_yaw = t.yaw
		_pitch = t.pitch
	for c in models:
		if c == target and c.alive:
			models[c].visible = false
		elif c.alive:
			models[c].visible = true
	if t == game.human and t.alive:
		_yaw = input.yaw
		_pitch = input.pitch
	elif t.alive:
		_yaw = lerp_angle(_yaw, t.yaw, 1.0 - exp(-18.0 * dt))
		_pitch = lerpf(_pitch, t.pitch, 1.0 - exp(-18.0 * dt))
	elif t.last_attacker and t.last_attacker != t:
		var d := t.last_attacker.chest_pos() - cam.global_position
		_yaw = lerp_angle(_yaw, atan2(-d.x, -d.z), 1.0 - exp(-5.0 * dt))
		_pitch = lerpf(_pitch, atan2(d.y, Vector2(d.x, d.z).length()), 1.0 - exp(-5.0 * dt))
	var pulled := input.take_absorbed()
	if t == game.human:
		_punch.y -= pulled  # the hand is felt at once, not at the next tick
	_punch = _punch.lerp(t.punch, 1.0 - exp(-30.0 * dt))
	_shake = move_toward(_shake, 0.0, dt * 1.6)
	var eye := t.eye_height() if t.alive else 1.0
	var jolt := Vector3(randf() - 0.5, randf() - 0.5, 0) * _shake * 0.12
	cam.global_position = t.get_global_transform_interpolated().origin + Vector3.UP * eye + jolt
	# eyes drop to the work while planting or defusing
	var stoop := smoothstep(0.0, 1.0, _work_k) * float({"plant": 0.25, "revive": 0.55}.get(_work_kind, 0.78))
	cam.rotation = Vector3(clampf(_pitch - stoop + deg_to_rad(_punch.y), -1.55, 1.55), _yaw + deg_to_rad(_punch.x), 0)
	var want := Settings.fov
	if t.scoped:
		want = t.weapon().def.scope_fov
	cam.fov = lerpf(cam.fov, want, 1.0 - exp(-28.0 * dt))
	input.view_scale = cam.fov / Settings.fov
	_update_hands(t, dt)
	_pose_arms(_arms)
	_pose_arms(_work_arms)


func _update_hands(t: Combatant, dt: float) -> void:
	_hands.visible = t.alive and not t.scoped and _work_k < 0.75
	if not t.alive or t.weapons.is_empty():
		return
	var w := t.weapon()
	if w.id != _gun_id or t.team != _gun_team or t.skin != _gun_skin:
		_gun_skin = t.skin
		_gun_id = w.id
		_gun_team = t.team
		_drop_arms(_arms)
		_shot_t = 9.0
		for ch in _hands.get_children():
			ch.queue_free()
		_gun = GunModel.build(w.id, target.team, true, t.skin)
		_hands.add_child(_gun)
		_gun_parts = _gun.find_children("*", "MeshInstance3D", true, false)
		_pin_hand = null
		_add_arms(w.id)
	var speed := Vector2(t.velocity.x, t.velocity.z).length() if t.grounded() else 0.0
	_bob += speed * dt * 1.55
	var look := Vector2(_yaw, _pitch)
	var dl := Vector2(wrapf(look.x - _last.x, -PI, PI), look.y - _last.y)
	_last = look
	_sway = _sway.lerp((dl * 0.6).limit_length(0.05), 1.0 - exp(-12.0 * dt))
	_kick = move_toward(_kick, 0.0, dt * 8.0)
	_swing_t += dt
	_throw_t += dt
	_shot_t += dt
	# weight: the weapon sinks on landing, floats while falling, leans into a strafe
	if t.grounded():
		if _fall < -2.0:
			_dip_v = _fall * 0.16
		_fall = 0.0
	else:
		_fall = t.velocity.y
	_dip_v += (-_dip * 210.0 - _dip_v * 19.0) * minf(dt, 0.03)
	_dip = clampf(_dip + _dip_v * minf(dt, 0.03), -0.09, 0.03)
	var across := (t.global_basis.inverse() * t.velocity).x
	_lean = lerpf(_lean, clampf(across / 6.0, -1, 1), 1.0 - exp(-9.0 * dt))
	var now := Time.get_ticks_msec() * 0.001
	var k := clampf(speed / 6.0, 0, 1)
	var base := Vector3(0.155, -0.185, -0.40)
	if w.id == "pistol" or w.id == "grenade" or w.id == "knife":
		base = Vector3(0.16, -0.16, -0.42)
	if w.id == "knife":
		base = Vector3(0.165, -0.185, -0.45)
	var pos := base + Vector3(sin(_bob) * 0.011 * k + _sway.x, -absf(cos(_bob)) * 0.012 * k - _sway.y, _kick * 0.075)
	pos += Vector3(sin(now * 0.8) * 0.0015, sin(now * 1.6) * 0.0025 + _dip - clampf(_fall, -6, 6) * 0.003, 0)
	var rot := Vector3(_kick * 0.06 + _sway.y - _dip * 0.8, 0.02 + _sway.x * 0.8, -_lean * 0.05)
	var raise := clampf(t.draw_left / float(w.def.draw), 0, 1)
	var u := 0.0
	var shells := w.id == "shotgun"
	var feed_u := 1.0 - w.reload_left / float(w.def.reload) if shells and w.reload_left > 0.0 else 0.0
	_feed = move_toward(_feed, float(feed_u > 0.0), dt * 5.5) if shells else 0.0
	if shells:
		var f := Motion.shell_gun(smoothstep(0.0, 1.0, _feed), feed_u)
		var back := Motion.pump(_shot_t).z / Motion.PUMP
		pos += f[0] + Vector3(-0.020, 0.022, 0.018) * back
		rot += f[1] + Vector3(0.13, 0.05, -0.30) * back
	elif w.reload_left > 0.0:
		u = 1.0 - w.reload_left / float(w.def.reload)
		var g := Motion.reload_gun(w.id, u)
		pos += g[0]
		rot += g[1]
		cam.rotation.z += Motion.knock(u) * 0.006
		cam.rotation.x += Motion.knock(u) * 0.004
	_update_work(t, dt)
	_stow = move_toward(_stow, float(t.building > 0), dt * 6.0)
	raise = maxf(raise, maxf(_work_k, smoothstep(0.0, 1.0, _stow) * 0.7))
	var act := Transform3D.IDENTITY
	if w.id == "knife":
		rot += Vector3(0.42, 0.10, 0.0)  # fist up, forearm rising from below
		_kick = 0.0
		if _swing_t < 0.52:
			act = Motion.at(Motion.FP_SLASH[_swing_n % 2], _swing_t)
	elif w.id == "grenade":
		if t.throw_t >= 0.0:
			act = Motion.at(Motion.FP_COCK, minf(t.throw_t, 0.34))
			if t.throw_t > 0.34:
				act.origin += Vector3(sin(t.throw_t * 5.0), cos(t.throw_t * 7.0), 0) * 0.003  # held back, straining
		elif _throw_t < 0.42:
			act = Motion.at(Motion.FP_THROW, _throw_t)
		elif w.ammo == 0:
			raise = 1.0
		_pin_hand.visible = t.throw_t >= 0.0 and t.throw_t < 0.38
		if _pin_hand.visible:
			# fingertips meet the ring wherever the grenade is, then tear it away to the left
			var pin := Motion.at(Motion.FP_PIN, t.throw_t)
			var turn := pin.basis * Motion.side_on(0.55, -1.25)
			var ring: Vector3 = Motion.at(Motion.FP_COCK, minf(t.throw_t, 0.17)) * PIN
			_pin_hand.transform = Transform3D(turn, ring + pin.origin - turn * (_fingers[_pin_hand] as HandRig).tip())
			if t.throw_t > 0.16:  # the ring leaves with the fingers
				var from := Motion.at(Motion.FP_COCK, 0.17)
				_gun.get_node("Pin").transform = act.affine_inverse() * Transform3D(from.basis, from.origin + pin.origin)
		else:
			_gun.get_node("Pin").transform = Transform3D.IDENTITY
		_gun.get_node("Pin").visible = t.throw_t < 0.38
		for m in _gun_parts:
			m.visible = w.ammo > 0 and (t.throw_t >= 0.0 or _throw_t > 0.42)
	if _hand_l:
		var away := Transform3D(Basis(Vector3.RIGHT, -0.4), Vector3(-0.16, -0.46, 0.10))
		if shells:
			_gun.get_node("Bolt").position = Motion.pump(_shot_t)
			_hand_l.transform = Motion.shell_hand(_feed, feed_u, _fore.translated(Motion.pump(_shot_t)), away)
			_gun.get_node("Mag").visible = feed_u > 0.30 and feed_u < 0.78
			_gun.get_node("Mag").transform = _hand_l.transform * SoldierModel.SHELL
		else:
			_hand_l.transform = Motion.reload_hand(w.id, u, _fore, away) if u > 0.0 else _fore
			_gun.get_node("Mag").transform = Motion.mag(w.id, u, _hand_l.transform, _gun.global_basis.orthonormalized().inverse() * Vector3.DOWN, w.def.reload)
	if w.id == "rifle" or w.id == "smg":
		_gun.get_node("Bolt").transform = Motion.charge(w.id, u)
	if w.id == "sniper":
		var grip: Transform3D = _gun.get_node("Grip").transform
		var turning := _shot_t < Motion.CYCLE and u == 0.0
		_gun.get_node("Bolt").transform = Motion.cycle(_shot_t) if turning else Transform3D.IDENTITY
		_hand.transform = grip.affine_inverse() * Motion.cycle_hand(_shot_t, grip) if turning else Transform3D.IDENTITY
		if turning:
			var busy := sin(clampf((_shot_t - 0.15) / 0.8, 0, 1) * PI)
			rot += Vector3(0.05, 0.05, 0.22) * busy
			pos += Vector3(-0.03, 0.02, 0.0) * busy
	_gun.transform = act
	# every finger has something to do
	var aimed := w.id in WeaponDefs.PRIMARIES or w.id == "pistol"
	var squeeze := (1.0 if _kick > 0.35 else (-0.6 if u > 0.0 or _feed > 0.0 or t.draw_left > 0.0 else 0.15)) if aimed else 0.0
	var open := Motion.cycle_open(_shot_t) if w.id == "sniper" and u == 0.0 else 0.0
	var wrap := 0.0
	var thumb := 0.0
	if w.id == "grenade":
		open = Motion.bump(_throw_t, 0.02, 0.09, 0.5)
		wrap = 0.8
	elif w.id == "knife":
		# tight on the cut, looser as the arm comes back
		open = -0.5 + 0.4 * Motion.bump(_swing_t, 0.2, 0.34, 0.5)
		wrap = 0.9
	elif w.id == "sniper":
		wrap = Motion.bump(_shot_t, 0.22, 0.36, 0.95)
	elif w.id == "pistol":
		thumb = 0.9 * Motion.bump(u, 0.70, 0.755, 0.80)  # drops the slide
	_fingers[_hand].pose(dt, open, squeeze, thumb, wrap)
	if _hand_l:
		_fingers[_hand_l].pose(dt, _feed * 0.3 if shells else Motion.reload_open(w.id, u))
	if w.id == "grenade":
		_fingers[_pin_hand].pose(dt, lerpf(0.4, -0.65, smoothstep(0.03, 0.10, t.throw_t)))
	pos.y -= raise * 0.24
	rot.x -= raise * 0.6
	_hands.position = pos
	_hands.rotation = rot
	_hands.scale = Vector3.ONE * 0.86


func _add_arms(id: String) -> void:
	var m := Look.surface(target.team, true)
	_hand = GunModel.piece("hand_r", m)
	_gun.get_node("Grip").add_child(_hand)
	_arm(_arms, _hand, 1.0, m)
	_hand_l = null
	if id in WeaponDefs.PRIMARIES or id == "pistol":
		_hand_l = GunModel.piece("hand_l", m)
		_gun.add_child(_hand_l)
		_fore = _gun.get_node("Fore").transform
		if id == "pistol":  # wraps the firing hand from the left
			_fore = Transform3D(Motion.side_on(0.95, -1.30), Vector3(-0.033, -0.056, 0.020))
		_arm(_arms, _hand_l, -1.0, m)
	if id == "grenade":
		_pin_hand = GunModel.piece("hand_l", m)
		_hands.add_child(_pin_hand)
		_arm(_arms, _pin_hand, -1.0, m)
		_pin_hand.visible = false


## Bomb in the hands: keyed in up close, then pressed to the ground. Defusing cuts wires.
func _update_work(t: Combatant, dt: float) -> void:
	if t.busy and _work_kind != t.task:
		_work_kind = t.task
		if _work:
			_work.queue_free()
		_drop_arms(_work_arms)
		_work = Node3D.new()
		cam.add_child(_work)
		var m := Look.surface(t.team, true)
		var plant := _work_kind == "plant"
		var help := _work_kind == "revive"  # bare hands
		if not help:
			_work.add_child(GunModel.build("charge", t.team, true))
		var l := GunModel.piece("hand_l", m)
		l.name = "L"
		_work.add_child(l)
		l.transform = Transform3D(Basis(Vector3.BACK, -PI / 2 + 0.1), Vector3(-0.170, 0.06, 0.0)) if plant else Transform3D.IDENTITY
		_arm(_work_arms, l, -1.0, m)
		if not plant and not help:  # loose end of the wire just cut
			_snip = MeshInstance3D.new()
			var bit := CylinderMesh.new()
			bit.top_radius = 0.0026
			bit.bottom_radius = 0.0026
			bit.height = 0.07
			bit.radial_segments = 8
			bit.rings = 1
			_snip.mesh = bit
			_snip.material_override = m_wire()
			_snip.rotation = Vector3(0.5, 0.0, 0.7)
			l.add_child(_snip)
		var rh := Node3D.new()
		rh.name = "R"
		_work.add_child(rh)
		if not plant and not help:
			rh.add_child(GunModel.build("knife", t.team, true))
		var hand := GunModel.piece("hand_r", m)
		rh.add_child(hand)
		_arm(_work_arms, hand, 1.0, m)
	_work_k = move_toward(_work_k, 1.0 if t.busy else 0.0, dt * 6.0)
	if _work == null:
		return
	_work.visible = _work_k > 0.0 and t.alive
	if not _work.visible:
		_work_kind = ""
		return
	var p := t.task_t if t.busy else 1.0
	var enter := smoothstep(0.0, 1.0, _work_k)
	var rh: Node3D = _work.get_node("R")
	var lh: Node3D = _work.get_node("L")
	var left: HandRig = _fingers[_work_arms[0][0]]
	var right: HandRig = _fingers[_work_arms[1][0]]
	if _work_kind == "plant":
		# type the code with one finger, take the case in both hands, set it down
		var place := smoothstep(0.80, 0.95, p)
		var typed := Motion.typing(p, right.tip())
		_work.position = Vector3(0.0, -0.25 - (1.0 - enter) * 0.4 - place * 0.19 - typed[2] * 0.003, -0.50 - place * 0.16)
		_work.rotation = Vector3(0.62 - place * 0.55, 0.03 * sin(p * 9.0), 0)
		var let := smoothstep(0.93, 1.0, p)
		left.pose(dt, 0.35 + 0.5 * let)
		right.pose(dt, lerpf(0.45, -0.7, typed[1]) + 0.4 * let, -typed[1] * (1.0 - 0.30 * typed[2]))
		rh.transform = typed[0]
	elif _work_kind == "revive":
		# one hand steadies the shoulder, the other works; at the end both take hold and pull
		var press := maxf(0.0, sin(p * TAU * 4.0)) * (1.0 - smoothstep(0.8, 0.9, p))
		var pull := smoothstep(0.86, 1.0, p)
		_work.position = Vector3(0.0, -0.27 - (1.0 - enter) * 0.4 + pull * 0.05, -0.50 + pull * 0.08)
		_work.rotation = Vector3(-0.25, 0, 0)
		lh.transform = Transform3D(Basis(Vector3.UP, -0.35) * Basis(Vector3.BACK, PI), Vector3(-0.13, 0.0, -0.02))
		rh.transform = Transform3D(Basis(Vector3.UP, 0.40) * Basis(Vector3.BACK, PI / 2), Vector3(0.09, 0.03 - press * 0.045, 0.02))
		left.pose(dt, 0.7 - 0.9 * pull)
		right.pose(dt, 0.75 - 0.25 * press - 0.9 * pull, -0.75 + 0.7 * pull)
	else:
		# three wires: hook one, saw through it, pull the end clear
		var beat := minf(p, 0.999) * 3.0
		var n := int(beat)
		var f := beat - n
		var hook := smoothstep(0.0, 0.18, f) * (1.0 - smoothstep(0.86, 1.0, f))
		var cut := smoothstep(0.16, 0.28, f) * (1.0 - smoothstep(0.66, 0.74, f))
		var pull := Motion.bump(f, 0.66, 0.78, 0.98)
		var saw := sin(f * 58.0) * cut
		var wire: Vector3 = (WIRES[n] as Vector3).lerp(WIRES[mini(n + 1, 2)], smoothstep(0.84, 1.0, f))
		_work.position = Vector3(0.0, -0.30 - (1.0 - enter) * 0.4, -0.54)
		_work.rotation = Vector3(0.36, 0, 0)
		left.pose(dt, lerpf(0.55, -0.45, hook))
		right.pose(dt, -0.5, 0.0, 0.0, 0.9)
		var grab := Basis(Vector3.UP, -0.70) * Motion.side_on(0.35 + pull * 0.35, -1.15)
		var held := wire + Vector3(-0.012 - pull * 0.045, 0.010 + 0.022 * (1.0 - hook) + pull * 0.075, pull * 0.03)
		lh.transform = Transform3D(grab, held - grab * left.tip())
		_snip.visible = pull > 0.02
		_snip.position = left.tip()
		var blade: Node3D = rh.get_child(0)
		var edge: Vector3 = blade.transform * blade.get_node("Grip").position.lerp(blade.get_node("Muzzle").position, 0.72)
		var slice := Basis(Vector3.UP, 0.45 + saw * 0.04) * Basis(Vector3.BACK, 1.60)  # palm down, blade across the wire
		rh.transform = Transform3D(slice, wire + Vector3(0.012 + saw * 0.012, 0.006 + 0.045 * (1.0 - cut), 0.004 + saw * 0.018) - slice * edge)


const PIN := Vector3(-0.026, 0.066, 0.0)  ## ring on the grenade
const WIRES := [Vector3(-0.055, 0.135, 0.058), Vector3(-0.038, 0.135, 0.062), Vector3(0.078, 0.135, 0.060)]


static func m_wire() -> Material:
	var m := Tex.flat(Color("d99a1c"), 0.5).duplicate() as StandardMaterial3D
	m.use_z_clip_scale = true
	m.z_clip_scale = 0.12
	return m


## The bomb seen by whoever is taking it apart is drawn in their hands instead.
func defusing() -> bool:
	return _work_kind == "defuse" and _work_k > 0.5


## Arms are laid from the wrist to a shoulder behind the eye every frame, however the
## hand turns, so their far end can never come into view.
func _arm(list: Array, hand: Node3D, side: float, m: Material) -> void:
	var s := GunModel.piece("sleeve", m)
	cam.add_child(s)
	var up := GunModel.piece("upper_arm", m)
	cam.add_child(up)
	_fingers[hand] = HandRig.new(hand, side < 0.0)
	list.append([hand, s, side, hand.get_node("Wrist"), up])


func _pose_arms(list: Array) -> void:
	var inv := cam.global_transform.affine_inverse()
	for a in list:
		var s: Node3D = a[1]
		s.visible = a[0].is_visible_in_tree()
		a[4].visible = s.visible
		if not s.visible:
			continue
		var wrist: Vector3 = inv * a[3].global_position
		# the forearm leaves the hand nearly straight; within that the elbow hangs down and out
		var sd: float = a[2]
		var axis: Vector3 = (inv.basis * a[0].global_basis * Motion.WRIST_AXIS).normalized()
		var hang := Vector3(0.42 * sd, -0.78, 0.46).normalized()
		var dir := (hang + axis * 0.75).normalized()
		dir = (dir + Vector3(0, -0.25, 0) * clampf(wrist.y + 0.30, 0.0, 0.4)).normalized()
		var bent := axis.angle_to(dir)
		if bent > STRAIGHT:
			dir = axis.slerp(dir, STRAIGHT / bent)
		var elbow := wrist + dir * FOREARM * 0.94
		var shoulder := Vector3(0.24 * sd, -0.34, 0.22)
		s.transform = Transform3D(Basis.looking_at(dir) * Basis.from_scale(Vector3(0.92, 0.92, 0.94)), wrist)
		var d := shoulder - elbow
		a[4].transform = Transform3D(Basis.looking_at(d) * Basis.from_scale(Vector3(0.92, 0.92, maxf(0.5, d.length() / UPPER))), elbow)


func _drop_arms(list: Array) -> void:
	for a in list:
		a[1].queue_free()
		a[4].queue_free()
		_fingers.erase(a[0])
	list.clear()


## Largest wrist bend among the visible hands, in radians.
func wrist_bend() -> float:
	var worst := 0.0
	for a in _arms + _work_arms:
		if a[1].is_visible_in_tree():
			worst = maxf(worst, (a[0].global_basis * Motion.WRIST_AXIS).angle_to(-a[1].global_basis.z))
	return worst


## True if the far end of any visible arm is inside the picture (checked by the tests).
func arm_end_visible() -> bool:
	for a in _arms + _work_arms:
		var s: Node3D = a[4]
		if s.is_visible_in_tree():
			for k in 8:
				if cam.is_position_in_frustum(s.global_transform * (Vector3(0, 0, -UPPER) + Vector3(cos(k * TAU / 8), sin(k * TAU / 8), 0) * 0.075)):
					return true
	return false
