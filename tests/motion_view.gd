extends SceneTree
## Animation contact sheets. godot --path . --script tests/motion_view.gd -- OUT_DIR

func _initialize() -> void:
	_run()


func _soldier(w: Node3D, pos: Vector3, yaw: float, id: String) -> SoldierModel:
	var c := Combatant.new()
	w.add_child(c)
	if id in WeaponDefs.PRIMARIES:
		c.primary = id
	c.spawn(pos, yaw, 0)
	c.current = {"pistol": 1, "knife": 2, "grenade": 3}.get(id, 0)
	c.draw_left = 0
	var m := SoldierModel.new()
	c.add_child(m)
	m.setup(c, false)
	m.demo = true
	m._process(0.001)
	m.set_process(false)
	return m


func _run() -> void:
	await process_frame
	var out := OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1600, 900)
	var w := Node3D.new()
	root.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("6a7178")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c0ccd8")
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 50, 0)
	sun.light_energy = 1.5
	w.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	w.add_child(cam)
	# locomotion: rows of eight phases, seen from the side
	var rows := [["run", Vector3(0, 0, -5.8), "rifle", 0.0], ["walk", Vector3(0, 0, -2.9), "rifle", 0.0], ["back", Vector3(0, 0, 4.5), "rifle", 0.0], ["strafe", Vector3(5.0, 0, 0), "rifle", 0.0], ["crouch", Vector3(0, 0, -2.4), "rifle", 1.0], ["knife", Vector3(0, 0, -6.8), "knife", 0.0]]
	for r in rows.size():
		for i in 8:
			var m := _soldier(w, Vector3(0, -(r % 3) * 2.05, -i * 1.35 + (20 if r > 2 else 0)), 0, rows[r][2])
			m.c.velocity = rows[r][1]
			m.c.crouch_amount = rows[r][3]
			var s := Motion.stride(m.c.velocity.length(), rows[r][3])
			for k in 60:
				m._pose(1.0 / 60, 0)
			m._phase = i / 8.0
			m._pose(0.0001, 0)
	cam.size = 6.3
	for page in 2:
		cam.look_at_from_position(Vector3(8, -1.1, -4.7 + page * 20), Vector3(0, -1.1, -4.7 + page * 20))
		await _shot(out, "gait%d" % page)
	# actions, three-quarter view
	for i in 7:
		var a := _soldier(w, Vector3(40 + i * 1.5, 0, 0), 0, "knife")
		a.on_shot()
		var g := _soldier(w, Vector3(40 + i * 1.5, -2.3, 0), 0, "grenade")
		var p := _soldier(w, Vector3(40 + i * 1.5, -4.3, 0), 0, "rifle")
		p.c.crouch_amount = 1.0
		p.c.busy = true
		p.c.task = "plant" if i < 5 else "defuse"
		p.c.task_t = [0.0, 0.12, 0.24, 0.42, 0.95, 0.3, 0.62][i]
		for k in 30:
			p._pose(1.0 / 60, 0)
		a._swing_t = [0.0, 0.05, 0.10, 0.15, 0.22, 0.30, 0.45][i]
		a._pose(0.0001, 0)
		if i < 4:
			g.c.throw_t = [0.0, 0.12, 0.22, 0.40][i]
		else:
			g._throw_t = [0.07, 0.16, 0.30][i - 4]
			g.c.weapon().ammo = 0
		g._pose(0.0001, 0)
	cam.size = 6.6
	cam.look_at_from_position(Vector3(44.5, 0.4, -9), Vector3(44.5, -1.35, 0))
	await _shot(out, "actions")
	cam.size = 2.4
	cam.look_at_from_position(Vector3(44.5 + 6, -2.6, -3), Vector3(44.5, -3.7, 0))
	await _shot(out, "plant3")
	# handling, close up
	for i in 8:
		var m := _soldier(w, Vector3(80 + i * 1.0, 0, 0), -0.7, "rifle" if i < 5 else ["sniper", "knife", "grenade"][i - 5])
		for k in 30:
			m._pose(1.0 / 60, 0)
		if i < 5:
			m.c.weapon().reload_left = (1.0 - [0.14, 0.23, 0.42, 0.69, 0.84][i]) * m.c.weapon().def.reload
		m._shot_t = 0.58 if i == 5 else 9.0
		if i == 7:
			m.c.throw_t = 0.4
		m._pose(0.0001, 0)
	cam.size = 4.4
	for page in 2:
		cam.look_at_from_position(Vector3(83.5, 1.5, -6) if page == 0 else Vector3(83.5, 2.2, 6), Vector3(83.5, 1.15, 0))
		await _shot(out, "handling%d" % page)
	# falling: four kinds, eight moments
	for r in 4:
		for i in 8:
			var m := _soldier(w, Vector3(120 + i * 2.1, 0, r * -4.0), 0.6, "rifle" if r % 2 == 0 else "smg")
			for k in 20:
				m._pose(1.0 / 60, 0)
			seed(r * 5 + 3)
			m.c.alive = false
			m.on_death([Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK][r], ["head", "body", "body", "legs"][r], false)
			for k in int([0.06, 0.16, 0.26, 0.38, 0.5, 0.64, 0.8, 1.3][i] * 60):
				m._process(1.0 / 60)
	cam.size = 10.5
	cam.look_at_from_position(Vector3(127.3, 9, 9), Vector3(127.3, 0.2, -5.6))
	await _shot(out, "falls")
	quit()


func _shot(out: String, n: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
