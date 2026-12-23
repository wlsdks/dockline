extends SceneTree
## Close-ups of the first-person hands, sixteen moments per action, HUD hidden.
## godot --path . --script tests/hands_close.gd -- OUT_DIR WHAT   (rifle|smg|shotgun|pump|sniper|pistol|cycle|knife|grenade|plant|defuse|gait)

var main
var me: Combatant


func _initialize() -> void:
	_run()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var what := OS.get_cmdline_user_args()[1]
	root.size = Vector2i(1280, 720)
	Settings.persist = false
	Settings.mode = "tdm"
	main = load("res://scenes/main.tscn").instantiate()
	main.min_load = false
	root.add_child(main)
	await process_frame
	main.input.only_device = 77  # leave the real mouse and focus out of it
	await main.start_match(9)
	for i in 30:
		await process_frame
	me = main.game.human
	main.game.set_physics_process(false)
	main.hud.visible = false
	var v: PlayerView = main.view
	me.primary = "shotgun" if what == "pump" else "sniper" if what == "cycle" else (what if what in WeaponDefs.PRIMARIES else "rifle")
	me.spawn(Vector3(-20.5, 0.05, -2.0), -PI / 2 + 0.5, 0)
	main.input.on_spawn(me)
	me.current = {"pistol": 1, "knife": 2, "grenade": 3}.get(what, 0)
	me.draw_left = 0.0
	for i in 20:
		await process_frame
	var w := me.weapon()
	var sheet := Image.create(1920, 1320, false, Image.FORMAT_RGB8)
	for i in 16:
		var k := i / 15.0
		for j in 14:  # long enough for the fingers to settle
			match what:
				"pump": v._shot_t = lerpf(0.0, 0.62, k)
				"shotgun":
					w.ammo = 1
					w.reload_left = (1.0 - fmod(maxf(i - 1, 0) / 10.0, 1.0) * 0.99) * w.def.reload if i > 0 and i < 14 else 0.0
				"cycle": v._shot_t = lerpf(0.0, 0.98, k)
				"knife":
					v._swing_n = i / 8
					v._swing_t = (i % 8) * 0.065
				"grenade":
					if i < 9: me.throw_t = i * 0.045
					else:
						me.throw_t = -1.0
						v._throw_t = (i - 9) * 0.06
				"plant", "defuse":
					me.busy = true
					me.task = what
					me.task_t = lerpf(0.01, 0.99, k)
					v._work_k = 1.0
				"gait":
					me.velocity = me.global_basis * Vector3(0, 0, -6.0)
					v._bob = k * TAU
				_: w.reload_left = (1.0 - k) * w.def.reload if i > 0 and i < 15 else 0.0
			await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		var wide := what in ["knife", "grenade", "plant", "defuse"]
		im = im.get_region(Rect2i(320, 60, 960, 660) if wide else Rect2i(520, 280, 640, 440))
		im.resize(480, 330, Image.INTERPOLATE_LANCZOS)
		im.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(im, Rect2i(0, 0, 480, 330), Vector2i(i % 4 * 480, i / 4 * 330))
	sheet.save_png("%s/close_%s.png" % [out, what])
	main.queue_free()
	await process_frame
	quit()
