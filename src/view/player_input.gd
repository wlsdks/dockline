class_name PlayerInput
extends Node
## Turns keyboard and mouse into a UserCmd each tick.

const BINDS := {
	"fwd": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "jump": KEY_SPACE,
	"crouch": KEY_C, "walk": KEY_SHIFT, "reload": KEY_R, "use": KEY_E, "score": KEY_TAB,
}

var yaw := 0.0
var pitch := 0.0
var enabled := false
var view_scale := 1.0  ## lowered while scoped
var next_primary := "rifle"
var who: Combatant
var only_device := -1  ## tests: ignore the real mouse and keyboard

var can_build := false  ## zombie mode
var build := 0  ## index into Build.KINDS

var _fire := false
var _fire_latch := false
var _aim_latch := false
var _jump_latch := false
var _slot := -1
var _absorb := 0.0  ## degrees, for the next tick
var _absorb_view := 0.0  ## degrees, for the next frame
var _last_slot := 0


static func register_actions() -> void:
	for a in BINDS:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
			var e := InputEventKey.new()
			e.physical_keycode = BINDS[a]
			e.device = -1  # any keyboard
			InputMap.action_add_event(a, e)
	var ctrl := InputEventKey.new()
	ctrl.physical_keycode = KEY_CTRL
	ctrl.device = -1
	InputMap.action_add_event("crouch", ctrl)


func on_spawn(c: Combatant) -> void:
	who = c
	yaw = c.yaw
	pitch = 0.0
	_slot = -1
	build = 0
	_fire_latch = false
	_aim_latch = false
	_last_slot = 1


func release_all() -> void:
	build = 0
	_fire = false
	_fire_latch = false
	_aim_latch = false
	_jump_latch = false


func _unhandled_input(e: InputEvent) -> void:
	if not enabled or (only_device >= 0 and e.device != only_device):
		return
	if e is InputEventMouseMotion:
		var s := 0.0022 * Settings.sensitivity * view_scale
		yaw = wrapf(yaw - e.screen_relative.x * s, -PI, PI)
		var down: float = e.screen_relative.y * s
		# Pulling down first cancels recoil instead of lowering the aim point, so the
		# view does not sink below the target when the burst ends.
		if down > 0.0 and who and who.alive:
			var take := minf(down, deg_to_rad(maxf(0.0, who.punch.y - _absorb)))
			_absorb += rad_to_deg(take)
			_absorb_view += rad_to_deg(take)
			down -= take
		pitch = clampf(pitch - down, -1.5, 1.5)
	elif e is InputEventMouseButton:
		var b: int = e.button_index
		# macOS reports Ctrl+click as a right click; while crouching with Ctrl it means "fire"
		if b == MOUSE_BUTTON_RIGHT and OS.get_name() == "macOS" and Input.is_physical_key_pressed(KEY_CTRL):
			b = MOUSE_BUTTON_LEFT
		if b == MOUSE_BUTTON_LEFT:
			_fire = e.pressed
			if e.pressed:
				_fire_latch = true
		elif b == MOUSE_BUTTON_RIGHT:
			if e.pressed and build:
				_put_away()
			elif e.pressed:
				_aim_latch = true
			else:
				_fire = _fire and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		elif e.pressed and who and who.alive and b in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_cycle(1 if b == MOUSE_BUTTON_WHEEL_DOWN else -1)
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		if k >= KEY_1 and k <= KEY_4:
			_select(k - KEY_1)
		elif k == KEY_Q:
			_select(_last_slot)
		elif k == KEY_B and can_build and who and who.alive:
			if build == Build.KINDS.size() - 1:
				_put_away()
			else:
				build += 1
				_fire = false
				_fire_latch = false
		elif k == KEY_SPACE:
			_jump_latch = true


## Back to the weapon; a trigger still held down must be pressed again.
func _put_away() -> void:
	build = 0
	_fire = false
	_fire_latch = false


func _select(i: int) -> void:
	if build:
		_put_away()
	if who and who.alive and i != who.current:
		_last_slot = who.current
		_slot = i


func _cycle(d: int) -> void:
	if build:  # the wheel goes through what can be built
		build = wrapi(build + d, 1, Build.KINDS.size())
		return
	var i := who.current
	for n in 4:
		i = posmod(i + d, 4)
		if who.weapons[i].id != "grenade" or who.weapons[i].ammo > 0:
			break
	_select(i)


func take_absorbed() -> float:
	var a := _absorb_view
	_absorb_view = 0.0
	return a


func make_cmd(_dt: float) -> UserCmd:
	var c := UserCmd.new()
	c.yaw = yaw
	c.pitch = pitch
	c.absorb = _absorb
	_absorb = 0.0
	if who and not who.alive:
		who.primary = next_primary
	if enabled:
		c.move = Input.get_vector("left", "right", "back", "fwd")
		c.jump = Input.is_action_pressed("jump") or _jump_latch
		c.crouch = Input.is_action_pressed("crouch")
		c.walk = Input.is_action_pressed("walk")
		c.reload = Input.is_action_pressed("reload")
		c.use = Input.is_action_pressed("use")
		c.fire = _fire or _fire_latch
		c.aim = _aim_latch
		c.slot = _slot
		c.build = build
	_fire_latch = false
	_aim_latch = false
	_jump_latch = false
	_slot = -1
	return c
