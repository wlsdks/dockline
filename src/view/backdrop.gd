class_name Backdrop
extends Node3D
## Live menu scene: the map, with a soldier holding the selected weapon.

var _dummy := Combatant.new()
var _cam := Camera3D.new()
var _t := 0.0
var arena: Arena
var cast := {}  ## result screen: the soldier to show {name, team, primary, skin}
var try_on := ""  ## shop: paint being looked at


func _init(map := Settings.map) -> void:
	arena = Arena.make(map)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(arena)
	add_child(_dummy)
	_dummy.primary = cast.get("primary", Settings.primary)
	_dummy.skin = cast.get("skin", Shop.worn.skin)
	_dummy.team = cast.get("team", 0)
	_dummy.display_name = cast.get("name", "")
	_dummy.spawn(Vector3(-19.2, 0.0, 3.4), deg_to_rad(205), 0)
	var m := SoldierModel.new()
	_dummy.add_child(m)
	m.setup(_dummy, false)
	m.posing = true
	var rim := OmniLight3D.new()
	rim.position = Vector3(-18.0, 2.4, 5.4)
	rim.light_color = Color("ffd2a0")
	rim.light_energy = 2.0
	rim.omni_range = 5.0
	add_child(rim)
	_cam.fov = 42.0
	add_child(_cam)
	_cam.make_current()
	_process(0)


func refresh() -> void:
	if not cast.is_empty():
		return
	_dummy.skin = try_on if try_on else Shop.worn.skin
	if _dummy.primary != Settings.primary:
		_dummy.primary = Settings.primary
		_dummy.spawn(_dummy.global_position, _dummy.yaw, 0)


func _process(dt: float) -> void:
	_t += dt
	_dummy.pitch = -0.22 + sin(_t * 0.9) * 0.02
	var p := Vector3(-18.3 + sin(_t * 0.16) * 0.25, 1.4, 6.5)
	_cam.look_at_from_position(p, Vector3(-20.5 if cast.is_empty() else -21.7, 1.2, 2.2))
