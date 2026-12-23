extends SceneTree
## Map and death-pose shots. godot --path . --script tests/map_view.gd -- OUT_DIR [dock|station]

func _initialize() -> void:
	_run()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1280, 720)
	var args := OS.get_cmdline_user_args()
	var arena := Arena.make(args[1] if args.size() > 1 else "dock")
	root.add_child(arena)
	var cam := Camera3D.new()
	cam.fov = 75
	root.add_child(cam)
	cam.make_current()
	var views := {
		mid = [Vector3(-21, 1.6, 2.5), Vector3(0, 1.4, -1)],
		site = [Vector3(5, 1.6, -13.5), Vector3(16, 1.0, -16)],
		house = [Vector3(-15.8, 1.6, -5.2), Vector3(-7, 1.2, -8.5)],
		yard = [Vector3(-23.8, 1.6, -9), Vector3(-29, 1.2, -4)],
		crate = [Vector3(-10.5, 1.6, 4.0), Vector3(-14, 0.6, 1.0)],
		sky = [Vector3(-12, 1.6, 14), Vector3(10, 7, -20)],
		top = [Vector3(-34, 26, 34), Vector3(2, 0, -4)],
	}
	if arena.id == "station":
		views = {
			mid = [Vector3(-21, 1.6, 2.5), Vector3(0, 1.4, -1)],
			site = [Vector3(3, 1.6, -19), Vector3(15, 0.8, -14.5)],
			house = [Vector3(-0.2, 1.6, -14.2), Vector3(-7, 1.2, -19)],
			front = [Vector3(-13.5, 1.6, -9), Vector3(-3, 1.8, -13.5)],
			yard = [Vector3(-24.5, 1.6, -12), Vector3(-31, 1.6, 3)],
			platform = [Vector3(12, 2.6, -10.5), Vector3(0, 1.4, -6.5)],
			west = [Vector3(-10.5, 1.6, -14), Vector3(-22, 1.6, -13)],
			top = [Vector3(-34, 26, 34), Vector3(2, 0, -4)],
		}
	for v in views:
		cam.look_at_from_position(views[v][0], views[v][1])
		await _shot(out, v)
	# four deaths, pushed from different sides
	var i := 0
	for e in [[Vector3.BACK, "head"], [Vector3.FORWARD, "body"], [Vector3.RIGHT, "body"], [Vector3.BACK, "legs"]]:
		var c := Combatant.new()
		c.team = i % 2
		root.add_child(c)
		c.spawn(Vector3(-30.7 + i * 1.8, 0, 1.0), 0, 0)
		var m := SoldierModel.new()
		c.add_child(m)
		m.setup(c, false)
		await process_frame
		await process_frame
		c.alive = false
		m.on_death(e[0], e[1])
		i += 1
	cam.look_at_from_position(Vector3(-28, 3.4, 3.6), Vector3(-28, 0.2, 0.8))
	await create_timer(1.3).timeout
	await _shot(out, "deaths")
	quit()


func _shot(out: String, n: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
