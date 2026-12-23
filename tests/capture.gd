extends SceneTree
## Renders real frames for visual review.
## godot --path . --script tests/capture.gd -- <menu|tdm|bomb|map|licenses|sniper> OUT_DIR [dock|station] [PRIMARY]

func _initialize() -> void:
	_run()


func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var what := a[0]
	var out := a[1]
	Settings.persist = false
	Settings.map = a[2] if a.size() > 2 else "dock"
	var main: Main = load("res://scenes/main.tscn").instantiate()
	main.spectate = true
	root.add_child(main)
	await create_timer(0.5).timeout
	if what == "menu" or what == "licenses":
		if what == "licenses":
			main.menu._show_license(true)
			await create_timer(0.3).timeout
			await _snap(out + "/licenses.png")
		else:
			await create_timer(0.7).timeout
			for t in ["play", "guns", "settings", "keys", "record"]:
				main.menu.show_tab(t)
				await create_timer(0.2).timeout
				await _snap(out + "/menu_%s.png" % t)
		quit()
		return
	Settings.mode = "bomb" if what == "bomb" else "tdm"
	Settings.team_size = 5
	Settings.difficulty = 1
	if a.size() > 3:
		Settings.primary = a[3]
	main.start_match(42)
	if what == "bomb" or what == "tdm":
		await create_timer(1.0).timeout
		await _snap(out + "/loading_%s.png" % what)
	while main._loading or main.game == null:
		await process_frame
	if what == "tdm":
		await create_timer(0.9).timeout
		await _snap(out + "/countdown.png")
	if what == "map":
		await create_timer(1.0).timeout
		main.view.set_process(false)
		main.hud.visible = false
		main.view._hands.visible = false
		for v in [["top", Vector3(0, 48, 0.1), Vector3.ZERO], ["mid", Vector3(-21, 1.7, 1.5), Vector3(0, 1.2, 0)], ["siteA", Vector3(3, 3.6, -19), Vector3(13, 0, -14)], ["siteB", Vector3(9, 1.7, 12), Vector3(19, 0.6, 15)], ["inside", Vector3(-16, 1.7, -9), Vector3(-9, 1.2, -5)]]:
			main.view.cam.look_at_from_position(v[1], v[2], Vector3.UP if v[0] != "top" else Vector3.FORWARD)
			await create_timer(0.3).timeout
			await _snap(out + "/map_%s.png" % v[0])
		quit()
		return
	if what == "sniper":
		for c in main.game.combatants:
			c.primary = "sniper"
		main.game.start()
	var frames := 0
	var shots := 0
	var t0 := Time.get_ticks_msec()
	var next := 5000
	while shots < 4:
		await process_frame
		frames += 1
		var ms := Time.get_ticks_msec() - t0
		var tgt := main.view.target
		var firing: bool = tgt != null and tgt.alive and tgt.weapons.size() and (tgt.scoped if what == "sniper" else tgt.weapon().since_shot < 0.05)
		if ms > next and (firing or ms > next + 5000):
			await _snap(out + "/%s_%d.png" % [what, shots])
			shots += 1
			next = ms + 2500
	Input.action_press("score")
	await create_timer(0.2).timeout
	await _snap(out + "/%s_scores.png" % what)
	print("%s avg fps %.0f" % [what, frames * 1000.0 / (Time.get_ticks_msec() - t0)])
	quit()
