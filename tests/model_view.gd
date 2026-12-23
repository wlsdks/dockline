extends SceneTree
## Studio shots of the generated models. godot --path . --script tests/model_view.gd -- OUT_DIR [horde|boss]

func _initialize() -> void:
	_run()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1600, 900)
	var w := Node3D.new()
	root.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("565d64")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a9bbd0")
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	for l in [[Vector3(-35, -35, 0), 1.7, "ffe2c0"], [Vector3(-20, 140, 0), 0.8, "a8c8ff"]]:
		var s := DirectionalLight3D.new()
		s.rotation_degrees = l[0]
		s.light_energy = l[1]
		s.light_color = Color(l[2])
		s.shadow_enabled = l[1] > 1
		w.add_child(s)
	var cam := Camera3D.new()
	cam.fov = 30
	w.add_child(cam)
	if "horde" in OS.get_cmdline_user_args():
		await _horde(w, cam, out)
		quit()
		return
	if "boss" in OS.get_cmdline_user_args():
		await _boss(w, cam, out)
		quit()
		return
	var guns := Node3D.new()
	w.add_child(guns)
	var at := {"rifle": Vector3(-0.42, 0.36, 0), "smg": Vector3(0.5, 0.36, 0), "shotgun": Vector3(-0.42, -0.42, 0), "sniper": Vector3(-0.3, 0.02, 0), "pistol": Vector3(0.62, 0.04, 0), "knife": Vector3(0.55, -0.32, 0), "grenade": Vector3(0.75, -0.3, 0), "charge": Vector3(0.25, -0.40, 0)}
	for id in at:
		var g := GunModel.build(id)
		g.position = at[id]
		g.rotation.y = -PI / 2 + 0.35
		guns.add_child(g)
	cam.look_at_from_position(Vector3(0.05, 0.1, 2.0), Vector3(0.05, 0.02, 0))
	await _shot(out, "m_guns")
	cam.look_at_from_position(Vector3(-0.38, 0.52, 0.85), Vector3(-0.42, 0.36, 0))
	await _shot(out, "m_rifle")
	guns.queue_free()
	var x := -2.3
	for e in [[0, "rifle", 0.0, 0.0], [0, "rifle", 2.6, 0.0], [1, "sniper", 0.0, 0.0], [1, "smg", 0.6, 1.0], [0, "pistol", -0.5, 0.0], [1, "rifle", -1.5, 0.0]]:
		var d := Combatant.new()
		d.team = e[0]
		w.add_child(d)
		d.spawn(Vector3(x, 0, 0), PI + e[2], 0)
		if e[1] == "pistol":
			d.current = 1
		else:
			d.weapons[0] = WeaponState.new(e[1])
		d.draw_left = 0
		d.crouch_amount = e[3]
		if x > 2.0:
			d.velocity = d.global_basis * Vector3(0, 0, -5.5)
		var m := SoldierModel.new()
		d.add_child(m)
		m.setup(d, false)
		m.posing = x < 2.0
		m._ready_t = 99.0 if m.posing else 0.0
		x += 0.92
	cam.look_at_from_position(Vector3(0, 1.3, 5.2), Vector3(0, 0.92, 0))
	await _shot(out, "m_soldiers")
	cam.look_at_from_position(Vector3(-2.0, 1.55, 1.7), Vector3(-2.3, 1.4, 0))
	await _shot(out, "m_bust")
	quit()


## The infected: walking, running, arms up, striking, falling; then faces and arms.
func _horde(w: Node3D, cam: Camera3D, out: String) -> void:
	var x := -2.4
	#           kind       turn  speed  windup  since the blow  dying
	for e in [["z_walker", 0.5, 1.3, -1.0, 9.0, 0.0], ["z_walker", -1.4, 1.3, -1.0, 9.0, 0.0], ["z_runner", 0.6, 4.8, -1.0, 9.0, 0.0], ["z_walker", 0.9, 0.3, 0.36, 9.0, 0.0], ["z_walker", 0.9, 0.3, -1.0, 0.12, 0.0], ["z_brute", 0.3, 1.0, -1.0, 9.0, 0.0]]:
		var d := Combatant.new()
		d.team = 1
		d.primary = e[0]
		w.add_child(d)
		d.spawn(Vector3(x, 0, 0), PI + e[1], 0)
		d.velocity = d.global_basis * Vector3(0, 0, -e[2])
		var m := SoldierModel.new()
		d.add_child(m)
		m.setup(d, false)
		m.demo = true
		m.set_process(false)
		m._sag = [0.2, 0.9] if x < -2.0 else [0.2, 0.2]
		m._phase = 0.12
		for i in 40:
			d.throw_t = e[3]
			m._pose(1.0 / 60, 0.0)
			m._phase = 0.12
			m._swing_t = e[4]
		x += 1.0
	cam.look_at_from_position(Vector3(0.1, 1.3, 6.6), Vector3(0.1, 0.98, 0))
	await _shot(out, "z_row")
	cam.look_at_from_position(Vector3(-2.0, 1.55, 1.6), Vector3(-2.38, 1.42, 0))
	await _shot(out, "z_face")
	cam.look_at_from_position(Vector3(-0.1, 1.35, 1.9), Vector3(-0.4, 1.3, 0))
	await _shot(out, "z_run")
	cam.look_at_from_position(Vector3(2.2, 1.7, 2.1), Vector3(2.6, 1.5, 0))
	await _shot(out, "z_big")


## The crusher in each of its moves, then front, back and face up close.
func _boss(w: Node3D, cam: Camera3D, out: String) -> void:
	var x := -6.0
	for e in [[0, 0.0, 1.6, 0.4], [1, 0.8, 0.0, 0.3], [2, 0.9, 0.0, 0.9], [3, 0.4, 8.0, 0.9], [4, 1.0, 0.0, 0.4], [5, 0.7, 0.0, 0.7], [5, 1.0, 0.0, 0.7], [0, 0.0, 0.0, PI + 0.4]]:
		var d := Combatant.new()
		d.team = 1
		d.primary = "z_boss"
		w.add_child(d)
		d.spawn(Vector3(x, 0, 0), PI + e[3], 0)
		d.velocity = d.global_basis * Vector3(0, 0, -e[2])
		var m := SoldierModel.new()
		d.add_child(m)
		m.setup(d, false)
		m.demo = true
		m.set_process(false)
		m._sag = [0.2, 0.2]
		d.stunt = e[0]
		d.stunt_t = e[1]
		for i in 50:
			m._phase = 0.12
			m._pose(1.0 / 60, 0.0)
		x += 1.75
	cam.look_at_from_position(Vector3(-2.6, 1.9, 9.6), Vector3(-2.6, 1.35, 0))
	await _shot(out, "b_row1")
	cam.look_at_from_position(Vector3(3.6, 1.9, 9.6), Vector3(3.6, 1.35, 0))
	await _shot(out, "b_row2")
	cam.look_at_from_position(Vector3(-5.2, 2.4, 3.2), Vector3(-6.0, 2.05, 0))
	await _shot(out, "b_face")
	cam.look_at_from_position(Vector3(6.6, 2.3, 4.4), Vector3(6.25, 1.7, 0))
	await _shot(out, "b_back")


func _shot(out: String, n: String) -> void:
	for i in 14:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
