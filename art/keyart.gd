extends SceneTree
## Stages the loading-screen pictures with this game's own map and soldiers.
## godot --path . --script art/keyart.gd -- [dock|station]

func _initialize() -> void:
	_run()


func _put(w: Node, team: int, id: String, pos: Vector3, yaw: float, setup: Callable) -> void:
	var c := Combatant.new()
	c.team = team
	c.primary = id
	w.add_child(c)
	c.spawn(pos + w.global_position, deg_to_rad(yaw), 0)
	c.draw_left = 0
	var m := SoldierModel.new()
	c.add_child(m)
	m.setup(c, false)
	m.demo = true
	m._process(0.001)
	m.set_process(false)
	setup.call(c, m)
	for k in 40:
		m._pose(1.0 / 60, 0)
	setup.call(c, m)
	m._pose(0.0001, 0)


func _run() -> void:
	await process_frame
	var vp := SubViewport.new()
	vp.size = Vector2i(1920, 1080)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var args := OS.get_cmdline_user_args()
	var arena := Arena.make(args[0] if args else "dock")
	var snow := arena.id == "station"
	vp.add_child(arena)
	for l in arena.find_children("*", "Label3D", true, false):  # no system font may end up in a shipped picture
		l.visible = false
	var cam := Camera3D.new()
	cam.fov = 40
	vp.add_child(cam)
	cam.make_current()
	var at := CameraAttributesPractical.new()
	at.dof_blur_far_enabled = true
	at.dof_blur_far_distance = 12.0
	at.dof_blur_far_transition = 14.0
	at.dof_blur_amount = 0.05
	cam.attributes = at
	var key := OmniLight3D.new()
	key.light_color = Color("dfeaff") if snow else Color("ffcf98")
	key.light_energy = 2.4
	key.omni_range = 7.0
	vp.add_child(key)
	# team deathmatch: a squad pushing down the middle lane
	var squad := Node3D.new()
	vp.add_child(squad)
	if snow:  # between the trains, where the light falls
		squad.position = Vector3(8.0, 0, -2.6)
	var run := func(speed: float, phase: float, ready: float) -> Callable:
		return func(c: Combatant, m: SoldierModel) -> void:
			c.velocity = c.global_basis * Vector3(0, 0, -speed)
			m._phase = phase
			m._ready_t = ready
	_put(squad, 0, "rifle", Vector3(-19.0, 0, 2.6), -100, run.call(5.6, 0.14, 0.0))
	_put(squad, 0, "smg", Vector3(-21.6, 0, 2.7), -96, run.call(3.0, 0.62, 9.0))
	_put(squad, 0, "sniper", Vector3(-20.4, 0, 1.35), -96, run.call(5.6, 0.60, 0.0))
	key.position = squad.position + Vector3(-16.2, 2.4, 0.6)
	cam.look_at_from_position(squad.position + Vector3(-14.9, 0.95, 3.7), squad.position + Vector3(-19.3, 1.18, 3.75))
	await _save(vp, arena.info.art + "tdm")
	squad.free()
	# demolition: one plants, one covers
	squad = Node3D.new()
	vp.add_child(squad)
	squad.position = arena.sites.A - Vector3(12, 0, -15.5)
	_put(squad, 0, "rifle", Vector3(12.0, 0, -15.6), 65, func(c, _m):
		c.crouch_amount = 1.0
		c.busy = true
		c.task = "plant"
		c.task_t = 0.46)
	_put(squad, 0, "smg", Vector3(13.4, 0, -16.6), -65, func(_c, m): m._ready_t = 9.0)
	key.position = squad.position + Vector3(10.2, 2.0, -14.0)
	cam.look_at_from_position(squad.position + Vector3(8.6, 0.85, -14.2), squad.position + Vector3(12.1, 0.92, -16.6))
	await _save(vp, arena.info.art + "bomb")
	squad.free()
	# zombie mode: two survivors, and what is coming for them
	arena.night()
	squad = Node3D.new()
	vp.add_child(squad)
	if snow:
		squad.position = Vector3(8.0, 0, -2.6)
	_put(squad, 0, "shotgun", Vector3(-17.2, 0, 1.95), 80, func(_c, m): m._ready_t = 9.0)
	_put(squad, 0, "rifle", Vector3(-18.0, 0, 0.9), 96, func(_c, m): m._ready_t = 9.0)
	var walk := func(speed: float, phase: float, up: float, sag: Array) -> Callable:
		return func(c: Combatant, m: SoldierModel) -> void:
			c.velocity = c.global_basis * Vector3(0, 0, -speed)
			c.throw_t = up
			m._phase = phase
			m._sag = sag
	_put(squad, 1, "z_runner", Vector3(-20.2, 0, 3.5), -84, walk.call(4.6, 0.12, -1.0, [0.1, 0.2]))
	_put(squad, 1, "z_boss", Vector3(-23.4, 0, 2.15) if not snow else Vector3(-24.2, 0, 3.0), -86, func(c: Combatant, m: SoldierModel) -> void:
		c.stunt = Combatant.Stunt.ROAR
		c.stunt_t = 0.8
		m._sag = [0.2, 0.3])
	_put(squad, 1, "z_walker", Vector3(-21.0, 0, 1.6), -80, walk.call(1.4, 0.55, -1.0, [0.2, 0.8]))
	_put(squad, 1, "z_walker", Vector3(-23.6, 0, 3.9), -76, walk.call(1.4, 0.1, -1.0, [0.9, 0.2]))
	_put(squad, 1, "z_walker", Vector3(-25.0, 0, 1.4 if snow else 0.2), -88, walk.call(1.4, 0.8, -1.0, [0.3, 0.1]))
	key.light_color = Color("fff0d2")
	key.light_energy = 1.6
	key.position = squad.position + Vector3(-18.2, 2.3, 4.2)
	var lamp := SpotLight3D.new()
	lamp.light_color = Color("fff0d2")
	lamp.light_energy = 3.5 if snow else 14.0
	lamp.spot_range = 20.0
	lamp.spot_angle = 34.0
	lamp.shadow_enabled = true
	vp.add_child(lamp)
	lamp.look_at_from_position(squad.position + Vector3(-17.0, 1.5, 2.7), squad.position + Vector3(-22.0, 1.1, 2.4))
	at.dof_blur_far_distance = 14.0
	cam.look_at_from_position(squad.position + Vector3(-14.7, 1.35, 3.9), squad.position + Vector3(-20.2, 1.10, 4.0))
	await _save(vp, arena.info.art + "zombie")
	quit()


func _save(vp: SubViewport, n: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_webp("res://assets/ui/%s.webp" % n, true, 0.92)
