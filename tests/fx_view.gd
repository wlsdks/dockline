extends SceneTree
## Effect contact sheet: impacts and explosions at several ages, on the real map.
## godot --path . --script tests/fx_view.gd -- OUT_DIR

func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9db6cc")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9fb4d0")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-33, -38, 0)
	sun.light_color = Color("ffc58c")
	sun.light_energy = 0.7
	root.add_child(sun)
	for w in [[Vector3(60, 0.2, 60), Vector3(0, -0.1, 0), "asphalt"], [Vector3(60, 8, 0.4), Vector3(0, 4, -5), "concrete"]]:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.mesh.size = w[0]
		mi.position = w[1]
		mi.material_override = Tex.ground(w[2], Color.WHITE)
		root.add_child(mi)
	var fx := Fx.new()
	root.add_child(fx)
	var cam := Camera3D.new()
	cam.fov = 60
	root.add_child(cam)
	cam.make_current()
	fx.set_process(false)
	var sheet := Image.create(1920, 1080, false, Image.FORMAT_RGB8)
	var at := Vector3.ZERO
	var n := 0
	for scene in ["impacts", "grenade", "bomb"]:
		for age in [0.02, 0.10, 0.30, 0.90]:
			seed(7)
			fx.clear()
			var o := at
			match scene:
				"impacts":
					cam.look_at_from_position(o + Vector3(0, 0.55, 1.1), o + Vector3(0, 0.1, 0))
					fx.impact(o + Vector3(-0.8, 0.0, 0), Vector3.UP, "concrete")
					fx.impact(o + Vector3(-0.3, 0.0, 0), Vector3.UP, "steel")
					fx.impact(o + Vector3(0.2, 0.0, 0), Vector3.UP, "wood")
					fx.muzzle(o + Vector3(0.7, 0.3, 0), Vector3(-0.3, 0, -1).normalized(), true)
					fx.casing(Transform3D(Basis.IDENTITY, o + Vector3(-0.2, 0.6, 0.4)), Vector3.ZERO, 0.0, "rifle")
				"grenade":
					cam.look_at_from_position(o + Vector3(0, 1.7, 5), o + Vector3(0, 0.9, 0))
					fx.explosion(o, false)
				"bomb":
					cam.look_at_from_position(o + Vector3(0, 1.7, 10), o + Vector3(0, 2.0, 0))
					fx.explosion(o, true)
			fx._process(0.0)
			fx._process(age)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.resize(480, 360, Image.INTERPOLATE_LANCZOS)
			im.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2i(0, 0, 480, 360), Vector2i(n % 4 * 480, n / 4 * 360))
			n += 1
	sheet.save_png(OS.get_cmdline_user_args()[0] + "/fx.png")
	quit()
